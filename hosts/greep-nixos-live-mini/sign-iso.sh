#!/usr/bin/env bash
# Signe l'ISO Secure Boot de greep-nixos-live-mini.
#
# L'ISO produite par Nix contient shim, MokManager, GRUB et une UKI non
# signés. Ce script signe GRUB et l'UKI avec la clé « installer », puis met à
# jour l'image El Torito et l'ISO.
#
# La clé privée reste hors du Nix store et du dépôt.
set -euo pipefail

SELF="$(readlink -f "$0")"
HOST_DIR="$(cd "$(dirname "$SELF")" && pwd)"
REPO_ROOT="$(cd "$HOST_DIR/../.." && pwd)"
HOST="greep-nixos-live-mini"

need_cmd() {
  command -v "$1" >/dev/null 2>&1
}

# Se replacer dans un environnement contenant les outils de signature.
if ! need_cmd sbsign || ! need_cmd sbverify || ! need_cmd xorriso ||
   ! need_cmd mcopy || ! need_cmd openssl; then
  exec nix --extra-experimental-features 'nix-command flakes' \
    shell nixpkgs#sbsigntool nixpkgs#mtools nixpkgs#xorriso nixpkgs#openssl \
    -c "$SELF" "$@"
fi

KEY="${INSTALLER_KEY:-$HOME/.config/greep-installer/installer.key}"
CERT="${INSTALLER_CERT:-$HOST_DIR/installer.crt}"
OUT_DIR="${OUT_DIR:-$REPO_ROOT/signed-iso}"

if [[ ! -f "$KEY" ]]; then
  echo "Clé privée introuvable : $KEY" >&2
  echo "Lance d'abord $HOST_DIR/gen-installer-keys.sh, ou définis INSTALLER_KEY." >&2
  exit 1
fi

if [[ ! -f "$CERT" ]]; then
  echo "Certificat introuvable : $CERT" >&2
  echo "Définis INSTALLER_CERT ou restaure le certificat public du dépôt." >&2
  exit 1
fi

key_pub="$(openssl pkey -in "$KEY" -pubout 2>/dev/null | openssl sha256)"
cert_pub="$(openssl x509 -in "$CERT" -pubkey -noout | openssl sha256)"
if [[ "$key_pub" != "$cert_pub" ]]; then
  echo "La clé $KEY ne correspond pas au certificat $CERT." >&2
  exit 1
fi

if [[ $# -gt 0 ]]; then
  ISO="$1"
else
  echo "Construction de l'ISO non signée..."
  nix --extra-experimental-features 'nix-command flakes' \
    build "$REPO_ROOT#nixosConfigurations.${HOST}.config.system.build.isoImage" \
    --out-link "$REPO_ROOT/result-iso" -L
  ISO="$(find -L "$REPO_ROOT/result-iso/iso" -maxdepth 1 -name '*.iso' -print -quit)"
fi

if [[ -z "${ISO:-}" || ! -f "$ISO" ]]; then
  echo "ISO introuvable. Passe son chemin en argument ou vérifie le build Nix." >&2
  exit 1
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/greep-iso-sign.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

echo "Extraction de l'arbre ISO..."
xorriso -osirrox on -indev "$ISO" -extract / "$TMP/tree" >/dev/null
chmod -R u+w "$TMP/tree"
rm -f "$TMP/tree/boot.catalog" "$TMP/tree/boot.cat"

echo "Signature de GRUB..."
sbsign --key "$KEY" --cert "$CERT" \
  --output "$TMP/grubx64.signed.efi" "$TMP/tree/EFI/BOOT/grubx64.efi"
sbverify --cert "$CERT" "$TMP/grubx64.signed.efi"

echo "Signature de l'UKI..."
sbsign --key "$KEY" --cert "$CERT" \
  --output "$TMP/nixos.signed.efi" "$TMP/tree/EFI/Linux/nixos.efi"
sbverify --cert "$CERT" "$TMP/nixos.signed.efi"

echo "Mise à jour de l'image El Torito..."
cp "$TMP/tree/boot/efi.img" "$TMP/efi.signed.img"
chmod u+w "$TMP/efi.signed.img"
mcopy -o -i "$TMP/efi.signed.img" "$TMP/grubx64.signed.efi" ::/EFI/BOOT/grubx64.efi

echo "Vérification des binaires dans l'image El Torito..."
mcopy -i "$TMP/efi.signed.img" ::/EFI/BOOT/grubx64.efi "$TMP/check-grubx64.efi"
sbverify --cert "$CERT" "$TMP/check-grubx64.efi"

mkdir -p "$OUT_DIR"
base="$(basename "$ISO" .iso)"
OUT="$OUT_DIR/${base}-signed.iso"
rm -f "$OUT"

echo "Reconstruction de l'ISO signée..."
# Remplacer les fichiers signés dans l'arbre.
cp "$TMP/grubx64.signed.efi" "$TMP/tree/EFI/BOOT/grubx64.efi"
cp "$TMP/nixos.signed.efi" "$TMP/tree/EFI/Linux/nixos.efi"
cp "$TMP/efi.signed.img" "$TMP/tree/boot/efi.img"

# Le volume ID est utilisé par l'étape 1 de NixOS pour trouver l'ISO.
VOLID="$(xorriso -indev "$ISO" -pvd_info 2>/dev/null |
  sed -n 's/^Volume Id[[:space:]]*: //p' | head -n1)"
if [[ -z "$VOLID" ]]; then
  echo "Impossible de lire le volume ID de $ISO." >&2
  exit 1
fi

# Reprendre le code MBR d'isohybrid de l'ISO source (432 octets).
dd if="$ISO" of="$TMP/isohdpfx.bin" bs=1 count=432 status=none

# Reconstruire l'ISO complète avec MBR + GPT (partition ISO + partition EFI).
# On ne fait pas un simple « xorriso -outdev », car cela ferait perdre la
# partition GPT de données ISO9660 nécessaire à GRUB pour retrouver l'UKI.
xorriso -as mkisofs \
  -iso-level 3 \
  -volid "$VOLID" \
  -appid nixos \
  -publisher nixos \
  -full-iso9660-filenames \
  -joliet \
  -isohybrid-mbr "$TMP/isohdpfx.bin" \
  -eltorito-alt-boot \
  -e boot/efi.img \
  -no-emul-boot \
  -isohybrid-gpt-basdat \
  -r \
  -o "$OUT" \
  "$TMP/tree"

echo "Vérification finale..."
xorriso -osirrox on -indev "$OUT" -extract /boot/efi.img "$TMP/final-efi.img" >/dev/null
xorriso -osirrox on -indev "$OUT" -extract /EFI/Linux/nixos.efi "$TMP/final-nixos.efi" >/dev/null
mcopy -i "$TMP/final-efi.img" ::/EFI/BOOT/grubx64.efi "$TMP/final-grubx64.efi"
sbverify --cert "$CERT" "$TMP/final-grubx64.efi"
sbverify --cert "$CERT" "$TMP/final-nixos.efi"

echo ""
echo "ISO signée : $OUT"
sha256sum "$OUT"
echo ""
echo "Premier démarrage : shim lancera MokManager."
echo "Choisir 'Enroll key from disk', puis EFI/BOOT/installer.cer."
echo "Après confirmation que le système installé démarre, retirer la clé MOK :"
echo "  sudo mokutil --delete /var/lib/greep-installer/installer.cer"
