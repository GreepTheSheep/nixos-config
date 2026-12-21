# Greep's NixOS Configuration

![NixOS on Plasma Desktop](./nixos_greep_cfg_1.png)

![NixOS Server on jax-server-vm](./nixos_greep_cfg_server.png)

## Installation

Use the `full_install.sh` script using `bash` in root or sudo

## Installation on a VPS

Use `vps_install.sh` from a machine with Nix, Git and SSH. The script drives
`nixos-anywhere` over SSH to install a host that already exists in the flake.
Commit and push your changes first: the script installs the selected Git branch,
not the local working tree.

Requirements:

- the target must be a reachable x86_64 Linux VPS with `kexec` support
- root access, or a user with passwordless sudo
- the host must have a `disko.nix` and must not use LUKS or Secure Boot
  (V1 limitation)

The script performs a two-step installation: `kexec` + `disko`, then recovery of
the real `hardware-configuration.nix`, then `nixos-install` + reboot. It also
copies the previous SSH host keys, `/root/.secrets/keys.txt` and root
`authorized_keys` before wiping the disk, so a fresh sops setup is not required.

## Live ISO

See [this page](hosts/greep-nixos-live/README.md) for more informations about live environment.

## Live ISO minimale (installation)

See [this page](hosts/greep-nixos-live-mini/README.md). ISO NixOS minimale avec
`full_install.sh` embarqué dans `/home/greep`, destinée aux installations.
L'ISO peut être signée pour Secure Boot (shim Microsoft + MOK) ; voir le README
du host pour la génération des clés, la signature et l'enrollment MOK.

## Running on Windows Subsystem for Linux (WSL)

See [this page](hosts/jax-wsl/README.md) for more informations about WSL environment.

## Sops Secrets (age)

Secrets are encrypted with [sops-nix](https://github.com/Mic92/sops-nix) using **age** keys derived from each host's SSH key.

To add a new host:

1. Get the host's age public key: `nix-shell -p ssh-to-age --run 'cat /etc/ssh/ssh_host_ed25519_key.pub | ssh-to-age'`
2. Add the key to `.sops.yaml` under `keys` and `creation_rules`.
3. Get the host's age private key: `sudo nix-shell -p ssh-to-age --run 'cat /etc/ssh/ssh_host_ed25519_key | ssh-to-age --private-key'`
4. Add the private key to a secure location like `/root/.secrets/keys.txt`
5. Re-encrypt secrets: `sudo SOPS_AGE_KEY_FILE=/root/.secrets/keys.txt nix-shell -p sops --run 'sops updatekeys secrets/secrets.yaml'`
6. Edit secrets: `sudo SOPS_AGE_KEY_FILE=/root/.secrets/keys.txt nix-shell -p sops --run 'EDITOR=nano sops secrets/secrets.yaml'`


## Wallpaper credits:

* [Cyn](wallpaper/cyn.png) by [Liam Vickers](https://www.liamvickers.com/) ([X Post](https://x.com/LiamVAnimation/status/1838368080789147662)), upscaled to 4K 16:9 and [Wallpaper Engine version](https://steamcommunity.com/sharedfiles/filedetails/?id=3386113945) by [@VitaPhone](https://steamcommunity.com/id/VitaPhone)
* [N & Uzi](wallpaper/nuzi.jpg) by [@SaltyPepper](https://allmylinks.com/SaltyPepper) ([X Post](https://x.com/SaItyPepper/status/1819875736322183469))
* [Greep's background](wallpaper/greep_background_3840x1080.png) by [Greep](https://greep.fr)