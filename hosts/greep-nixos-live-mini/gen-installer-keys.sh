#!/usr/bin/env bash
# Génère la paire de clés utilisée pour signer l'ISO Secure Boot de
# greep-nixos-live-mini.
#
# La clé privée est créée hors du dépôt (par défaut
# ~/.config/greep-installer/installer.key), avec les permissions 0600.
# Seuls le certificat PEM et sa version DER sont écrits dans le dépôt.
set -euo pipefail

SELF="$(readlink -f "$0")"
HOST_DIR="$(cd "$(dirname "$SELF")" && pwd)"
REPO_ROOT="$(cd "$HOST_DIR/../.." && pwd)"

if ! command -v openssl >/dev/null 2>&1; then
  exec nix --extra-experimental-features 'nix-command flakes' \
    shell nixpkgs#openssl -c "$SELF" "$@"
fi

KEY_DIR="${INSTALLER_KEY_DIR:-$HOME/.config/greep-installer}"
KEY="$KEY_DIR/installer.key"
CRT="$HOST_DIR/installer.crt"
CER="$HOST_DIR/installer.cer"

if [[ -e "$KEY" || -e "$CRT" || -e "$CER" ]]; then
  echo "Refus d'écraser une clé ou un certificat existant :" >&2
  echo "  $KEY" >&2
  echo "  $CRT" >&2
  echo "  $CER" >&2
  echo "" >&2
  echo "Supprime-les manuellement si tu veux vraiment les régénérer," >&2
  echo "ou choisis un autre dossier avec INSTALLER_KEY_DIR." >&2
  exit 1
fi

mkdir -p "$KEY_DIR"
chmod 0700 "$KEY_DIR"

# Certificat feuille (CA:FALSE), usage signature de code. C'est le format
# attendu par sbsign et par l'enrollment MOK de shim/MokManager.
openssl req -new -x509 -newkey rsa:4096 -nodes -days 3650 \
  -keyout "$KEY" \
  -out "$CRT" \
  -subj "/CN=Greep NixOS Installer/" \
  -addext "basicConstraints=critical,CA:FALSE" \
  -addext "keyUsage=digitalSignature" \
  -addext "extendedKeyUsage=codeSigning"

chmod 0600 "$KEY"
chmod 0644 "$CRT"
openssl x509 -in "$CRT" -outform DER -out "$CER"
chmod 0644 "$CER"

echo "Clé privée    : $KEY"
echo "Certificat PEM: $CRT"
echo "Certificat DER: $CER"
echo ""
echo "Sauvegarde $KEY hors ligne. Sans elle, il faudra régénérer un"
echo "certificat et refaire l'enrollment MOK sur les machines concernées."
echo ""
echo "Rappel: ne jamais committer $KEY dans $REPO_ROOT."
