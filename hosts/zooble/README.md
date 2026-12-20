**The "Zooble" host is the Steam Deck**

Status: installation en cours (passe 1 : système de base, sans Jovian).

Configuration:
- Steam Deck LCD 512GB (NVMe `/dev/nvme0n1`)
- Nixpkgs **unstable** (seul host du flake dans ce cas, requis par Jovian)
- Limine (EFI), LUKS + TPM2, btrfs (`@`, `@home`) — SteamOS est effacé
- Plasma 6 en Desktop Mode, Steam Game Mode via Jovian (passe 2)

## Installation

Utiliser `full_install.sh` depuis l'ISO live (`greep-nixos-live`), choisir
l'hôte `zooble`, le disque `/dev/nvme0n1`, activer LUKS et l'enrôlement TPM2.

Menu de boot du Deck : **Volume Bas + Power** (puis « Boot from file » si
l'entrée EFI Limine n'apparaît pas).

`hardware-configuration.nix` est généré sur la machine par le script et doit
être commité dans ce dossier après l'installation.

## Passe 2 : Jovian

Une fois le Deck installé et joignable en SSH :

1. Décommenter `./jovian.nix` dans `default.nix`.
2. Ajouter la clé age du Deck (dérivée de sa clé SSH host) dans `.sops.yaml`,
   puis `sops updatekeys secrets/secrets.yaml`.
3. Construire sur jax puis pousser le closure :

```sh
nix build .#nixosConfigurations.zooble.config.system.build.toplevel
nix copy --to ssh://greep@zooble ./result
ssh greep@zooble 'git -C ~/nixos-config pull --ff-only && sudo nixos-rebuild switch --flake ~/nixos-config#zooble'
```

Le noyau Valve, Mesa et PipeWire de Jovian ne sont pas en cache binaire :
c'est jax qui compile, le Deck ne fait que recevoir les chemins du store.

## EmuDeck (optionnel, désactivé par défaut)

EmuDeck n'est pas dans nixpkgs et son installateur ne supporte pas NixOS.
Il est en revanche conçu pour un système immuable (SteamOS) : il installe ses
émulateurs en `flatpak --user` et ses AppImages dans `~/Applications`.

Pour l'activer, décommenter `./emudeck.nix` dans `hosts/zooble/jovian.nix` :
ce module fournit `flatpak`, le remote flathub (via home-manager), et les outils
utilisés par les scripts EmuDeck (`zenity`, `rsync`, `whiptail`, `python3`,
`7z`). Le support AppImage est déjà activé (`nixos.userEnvironment.appimage`).

Installation, en Desktop Mode :

```sh
mkdir -p ~/Applications
cd ~/Applications
curl -L -o EmuDeck.AppImage \
  "$(curl -s https://api.github.com/repos/dragoonDorise/EmuDeck/releases/latest \
     | grep -E 'browser_download_url.*\.AppImage' | grep -v arm64 | cut -d '"' -f4 | head -1)"
chmod +x EmuDeck.AppImage
./EmuDeck.AppImage
```

Choisir la microSD (`/run/media/greep/...`) comme stockage ROM/BIOS pour ne pas
remplir les 512 Go. Les raccourcis Steam sont créés par Steam ROM Manager,
inclus dans EmuDeck. Le plugin Decky « EmuDeck » permet de relancer
l'installateur depuis le Game Mode.

Les émulateurs installés par EmuDeck restent hors Nix (mise à jour via EmuDeck).

