**ISO d'installation minimale (live mini)**

Cette image est une ISO NixOS minimale (pas de Plasma, pas de
`nixosModules/default.nix`, pas de home-manager) destinée à installer les hosts
du flake. Elle contient `full_install.sh` dans `/home/greep/full_install.sh`.

L'ISO est **UEFI uniquement** et signée pour Secure Boot :

```text
firmware (clés Microsoft)
  -> shim signé Microsoft (EFI/BOOT/BOOTX64.EFI)
  -> GRUB signé avec la clé « installer » (EFI/BOOT/grubx64.efi)
  -> UKI signée avec la clé « installer » (EFI/Linux/nixos.efi),
     vérifiée par shim via le protocole shim_lock
```

GRUB est construit sans le module `linux` : il ne peut que chainloader des
binaires EFI, que le firmware vérifie. L'UKI contient le noyau, l'initrd et la
ligne de commande.

## 1. Générer la clé de signature

La clé privée reste **hors du dépôt** et hors du Nix store. Seuls le certificat
PEM et sa version DER sont versionnés.

```sh
./hosts/greep-nixos-live-mini/gen-installer-keys.sh
```

Par défaut :

- clé privée : `~/.config/greep-installer/installer.key` (chmod 600) ;
- certificat public : `hosts/greep-nixos-live-mini/installer.crt` / `.cer`.

Sauvegarde `installer.key` hors ligne. Sans elle, il faudra régénérer un
certificat et refaire l'enrollment MOK sur les machines concernées.

## 2. Construire et signer l'ISO

```sh
./hosts/greep-nixos-live-mini/sign-iso.sh
```

Le script :

1. construit l'ISO non signée avec Nix ;
2. signe GRUB et l'UKI avec la clé `installer` ;
3. met à jour l'image El Torito et l'ISO ;
4. vérifie les signatures avec `sbverify`.

Sortie : `signed-iso/nixos-…-signed.iso`.

Les outils (`sbsign`, `xorriso`, `mcopy`, `openssl`) sont fournis
automatiquement via `nix shell` s'ils ne sont pas déjà dans le `PATH`.

Pour construire l'ISO non signée seule :

```sh
nix build .#nixosConfigurations.greep-nixos-live-mini.config.system.build.isoImage
```

Cette ISO intermédiaire n'est **pas** utilisable avec Secure Boot : GRUB et
l'UKI n'y sont pas encore signés. Un enrollment MOK ne peut pas corriger cela :
il ne signe pas les binaires après coup.

Vérifier qu'une ISO est bien signée :

```sh
xorriso -osirrox on -indev SIGNED.iso -extract /boot/efi.img /tmp/efi.img
mcopy -i /tmp/efi.img ::/EFI/BOOT/grubx64.efi /tmp/grub.efi
sbverify --cert hosts/greep-nixos-live-mini/installer.crt /tmp/grub.efi

xorriso -osirrox on -indev SIGNED.iso -extract /EFI/Linux/nixos.efi /tmp/uki.efi
sbverify --cert hosts/greep-nixos-live-mini/installer.crt /tmp/uki.efi
```

Les deux commandes doivent afficher `Signature verification OK`.

## 3. Copier sur clé USB

```sh
lsblk
sudo dd if=./signed-iso/nixos-…-signed.iso of=/dev/sdX bs=4M status=progress && sync
```

L'ISO est aussi amorçable en CD/virtualisation via El Torito. L'enrollment MOK
est plus fiable depuis une clé USB, car MokManager doit pouvoir lire la
partition EFI.

## 4. Premier démarrage : enrollment MOK

Le shim Microsoft ne connaît pas encore la clé `installer`. Au premier boot :

1. shim lance **MokManager** ;
2. choisir **Enroll key from disk** ;
3. sélectionner `EFI/BOOT/installer.cer` sur la partition EFI de l'ISO ;
4. confirmer et redémarrer.

Shim vérifie alors GRUB. GRUB charge l'UKI via le protocole `shim_lock` :
c'est encore shim qui vérifie la signature de l'UKI avec la clé MOK.
Les démarrages suivants ne demandent plus d'interaction.

Vérifier que la clé enrôlée est bien celle qui a signé l'ISO :

```sh
openssl x509 -in hosts/greep-nixos-live-mini/installer.crt \
  -noout -fingerprint -sha256
sudo mokutil --list-enrolled
```

L'empreinte doit correspondre à celle affichée par `mokutil` pour
`CN=Greep NixOS Installer`.

## 5. Utilisation

Au boot : autologin `greep` (sudo sans mot de passe), réseau via `nmtui`.

```sh
nixosinstall
```

(ou `sudo ~/full_install.sh` ; le script est aussi dans `~/full_install.sh`).

`nixosinstall` ne lance pas la copie de l'ISO telle quelle : il récupère d'abord
la dernière version de `full_install.sh` de la branche `unstable`, dans cet
ordre :

1. `git.greep.fr` (HTTP) ;
2. `git.greep.fr` via git — l'interface web exige une connexion, mais le
   protocole git est accessible anonymement ; le fichier est extrait d'un clone
   partiel (`--filter=blob:none`) ;
3. GitHub (`raw.githubusercontent.com`) ;
4. la copie embarquée dans l'ISO.

Une source n'est retenue que si le fichier est téléchargé, non vide et
syntaxiquement valide (`bash -n`) ; sinon on passe à la suivante. La source et
l'empreinte SHA-256 du script utilisé sont affichées au lancement.

Pour forcer la copie embarquée (hors-ligne, ou pour tester l'ISO telle que
construite) :

```sh
NIXOSINSTALL_LOCAL=1 nixosinstall
```

Un swap temporaire de 8 Go est créé sur la cible pendant `nixos-install` puis
supprimé : le store de l'ISO live est un tmpfs (50 % de la RAM), ce qui évite
les OOM sur les grosses configurations.

## 6. Retirer la clé MOK après installation

L'ISO live donne root sans mot de passe. Tant que la clé `installer` reste
enrôlée dans MOK, elle peut être utilisée pour démarrer l'ISO et contourner
Secure Boot.

`full_install.sh` copie le certificat dans
`/var/lib/greep-installer/installer.cer` sur le système installé. Après avoir
vérifié que le système installé démarre :

```sh
sudo nix shell nixpkgs#mokutil -c \
  mokutil --delete /var/lib/greep-installer/installer.cer
```

(ou simplement `sudo mokutil --delete …` si `mokutil` est déjà installé,
ce qui est le cas des hôtes avec `nixos.system.secureboot.enable = true`).

Puis redémarrer et confirmer la suppression dans MokManager.

## Limites

- **UEFI uniquement** : le chemin BIOS/CSM est supprimé.
- Le rootfs squashfs n'est pas couvert par la signature. Une ISO modifiée
  physiquement peut toujours exécuter du code une fois l'UKI lancée. Ne pas
  laisser la clé MOK enrôlée après usage.
- Le shim Microsoft est soumis aux mises à jour SBAT/dbx : garder
  `shim-signed` à jour (version et hash épinglés dans `secureboot.nix`).
- OVMF/QEMU peut refuser le shim Microsoft si son certificat de signature a
  expiré et qu'OVMF ne gère pas l'horodatage Authenticode. Le test final de
  l'enrollment MOK doit être fait sur matériel réel.
- Signer l'ISO ne règle pas l'enrôlement des clés du **système installé**.
  Sur une machine Secure Boot active sans Setup Mode, `full_install.sh` ne peut
  toujours pas enrôler de nouvelles clés `sbctl` : il faut soit réutiliser les
  clés existantes, soit passer par le Setup Mode, soit prévoir un schéma
  shim/MOK pour le système installé.

## Workflow Gitea

`.gitea/workflows/installer-iso.yml` (déclenchement manuel) construit l'ISO.

- Si le secret `INSTALLER_KEY_B64` est configuré, le workflow signe l'ISO et
  publie l'artefact `greep-nixos-live-mini-signed`.
- Sinon, il publie `greep-nixos-live-mini-unsigned`, qui n'est pas utilisable
  avec Secure Boot.

Pour configurer le secret, encoder la clé privée en base64 :

```sh
base64 -w0 ~/.config/greep-installer/installer.key
```

puis coller le résultat dans le secret Gitea `INSTALLER_KEY_B64`. Ne jamais
committer cette valeur.
