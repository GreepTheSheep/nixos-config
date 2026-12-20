**ISO d'installation minimale (live mini)**

Cette image est une ISO NixOS minimale (pas de Plasma, pas de
`nixosModules/default.nix`, pas de home-manager) destinée à installer les hosts
du flake. Elle contient `full_install.sh` dans `/home/greep/full_install.sh`.

## Build

```sh
sudo nix build .#nixosConfigurations.greep-nixos-live-mini.config.system.build.isoImage
```

Puis copie sur clé USB :

```sh
lsblk
sudo dd if=./result/iso/nixos*.iso of=/dev/sdX bs=4M status=progress && sync
```

## Utilisation

Au boot : autologin `greep` (sudo sans mot de passe), réseau via `nmtui`.

```sh
nixosinstall
```

(ou `sudo ~/full_install.sh` ; le script est aussi dans `~/full_install.sh`).

Un swap temporaire de 8 Go est créé sur la cible pendant `nixos-install` puis
supprimé : le store de l'ISO live est un tmpfs (50 % de la RAM), ce qui évite
les OOM sur les grosses configurations.

## Workflow Gitea

`.gitea/workflows/installer-iso.yml` (déclenchement manuel) construit l'ISO et
la publie en artefact.
