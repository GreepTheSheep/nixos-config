#!/bin/bash

set -euo pipefail  # Arrêter en cas d'erreur

# ============================================================================
# Installation NixOS sur un VPS via nixos-anywhere
#
# Ce script s'exécute depuis la machine locale (pas sur le VPS).
# Il pilote une installation distante :
#   - connexion SSH à l'ancien système
#   - kexec dans l'installateur NixOS
#   - partitionnement disko
#   - récupération du hardware-configuration.nix réel
#   - installation NixOS et redémarrage
#
# V1 : hôtes existants uniquement, sans LUKS, en réutilisant les clés
# SSH et les secrets sops de l'ancien système.
# ============================================================================

on_error() {
    set +e
    echo ""
    echo "/!\\ Erreur ligne $1 : $2" >&2
    cleanup_git_auth

    if [[ "${DISK_WIPED:-false}" = true ]]; then
        echo "" >&2
        echo "Fichiers conservés pour reprendre l'installation :" >&2
        echo "  - Configuration : ${LOCAL_TMP_CONFIG}" >&2
        echo "  - Flake wrapper : ${LOCAL_TMP_INSTALL}" >&2
        echo "  - Clé SSH       : ${INSTALL_KEY}" >&2
        echo "  - Extra files   : ${LOCAL_TMP_EXTRA}" >&2
        echo "" >&2
        echo "/!\\ Ces fichiers contiennent des clés privées. Supprime-les après la reprise." >&2
        echo "" >&2
        if [[ "${TARGET_INSTALLED:-false}" = true ]]; then
            echo "NixOS est déjà installé sur la cible. Tu peux te connecter avec :" >&2
            echo "  ssh -i ${INSTALL_KEY} root@${TARGET_HOST}" >&2
        else
            echo "Commande de reprise possible :" >&2
            echo "  nix run github:nix-community/nixos-anywhere -- \\" >&2
            echo "    --flake ${LOCAL_TMP_CONFIG}#${FLAKE_CONFIG} \\" >&2
            echo "    --target-host root@${TARGET_HOST} \\" >&2
            echo "    -i ${INSTALL_KEY} \\" >&2
            echo "    --ssh-port ${TARGET_INSTALLER_PORT} \\" >&2
            echo "    --phases install,reboot \\" >&2
            echo "    --extra-files ${LOCAL_TMP_EXTRA}" >&2
        fi
    else
        cleanup_sensitive_files force
        cleanup_work_dirs force
    fi
}

abort() {
    set +e
    echo ""
    echo "Installation interrompue par l'utilisateur"
    cleanup_git_auth
    if [[ "${DISK_WIPED:-false}" = true ]]; then
        echo "Fichiers conservés pour reprise : ${LOCAL_TMP_CONFIG}, ${INSTALL_KEY}, ${LOCAL_TMP_EXTRA}"
        if [[ "${TARGET_INSTALLED:-false}" = true ]]; then
            echo "NixOS est déjà installé : ssh -i ${INSTALL_KEY} root@${TARGET_HOST}"
        fi
    else
        cleanup_sensitive_files force
        cleanup_work_dirs force
    fi
    exit 1
}

# ============================================================================
# Variables globales
# ============================================================================

GIT_REPO_URL="git.greep.fr/greep/nixos-config"
GIT_BRANCH=""
FLAKE_CONFIG=""
GIT_CRED_FILE=""
PREV_GIT_CREDENTIAL_HELPER=""

TARGET_INPUT=""
TARGET_USER="root"
TARGET_HOST=""
TARGET_PORT="22"
TARGET_INSTALLER_PORT="22"
TARGET_SSH_KEY=""
TARGET_IS_ROOT=false
REMOTE_SUDO=""

DISK=""
BOOT_MODE=""
DISK_WIPED=false
TARGET_INSTALLED=false
CONFIG_LINKED=false
INSTALL_SUCCESS=false
NEW_ROOT_UUID=""

OLD_HOST_KEY_FOUND=false
OLD_AUTH_KEYS_FOUND=false
OLD_SOPS_KEY_FOUND=false

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_REPO_DIR=""

LOCAL_TMP_CONFIG="/tmp/nixos-vps-config"
LOCAL_TMP_INSTALL="/tmp/nixos-vps-install"
LOCAL_TMP_EXTRA="/tmp/nixos-vps-extra"
INSTALL_KEY="/tmp/nixos-vps-install-key"

NIXOS_ANYWHERE="github:nix-community/nixos-anywhere"
declare -a NIX=(nix --extra-experimental-features "nix-command flakes")

trap 'on_error "$LINENO" "$BASH_COMMAND"' ERR
trap abort INT TERM

# ============================================================================
# Nettoyage / affichage
# ============================================================================

cleanup_git_auth() {
    if [[ -n "${GIT_CRED_FILE:-}" ]]; then
        rm -f "$GIT_CRED_FILE"
        GIT_CRED_FILE=""
    fi

    if [[ -n "${PREV_GIT_CREDENTIAL_HELPER:-}" ]]; then
        git config --global credential.helper "$PREV_GIT_CREDENTIAL_HELPER" 2>/dev/null || true
    else
        git config --global --unset credential.helper 2>/dev/null || true
    fi
}

cleanup_sensitive_files() {
    local force="${1:-false}"

    # Après un effacement, on garde les fichiers pour permettre une reprise.
    if [[ "$DISK_WIPED" = true && "$INSTALL_SUCCESS" != true && "$force" != true ]]; then
        return
    fi

    local file
    for file in "$INSTALL_KEY" "${INSTALL_KEY}.pub" "$GIT_CRED_FILE"; do
        if [[ -e "$file" ]]; then
            shred -u "$file" 2>/dev/null || rm -f "$file"
        fi
    done

    if [[ -d "$LOCAL_TMP_EXTRA" ]]; then
        find "$LOCAL_TMP_EXTRA" -type f -exec shred -u {} + 2>/dev/null || true
        rm -rf "$LOCAL_TMP_EXTRA"
    fi
}

cleanup_work_dirs() {
    local force="${1:-false}"

    if [[ "$DISK_WIPED" = true && "$INSTALL_SUCCESS" != true && "$force" != true ]]; then
        return
    fi

    rm -rf "$LOCAL_TMP_CONFIG" "$LOCAL_TMP_INSTALL"
}

cleanup_all() {
    cleanup_git_auth
    cleanup_sensitive_files
    cleanup_work_dirs
    rm -f /tmp/nixos-vps-bootstrap-* /tmp/nix-vps-*.err 2>/dev/null || true
}

clear_screen() {
    clear
    print_banner
}

print_banner() {
    cat << 'EOF'
    ██╗   ██╗██████╗ ███████╗
    ██║   ██║██╔══██╗██╔════╝
    ██║   ██║██████╔╝███████╗
    ╚██╗ ██╔╝██╔═══╝ ╚════██║
     ╚████╔╝ ██║     ███████║
      ╚═══╝  ╚═╝     ╚══════╝
EOF
    echo "Installation NixOS sur VPS via nixos-anywhere, par Greep"
    echo ""
}

# ============================================================================
# Vérifications locales
# ============================================================================

require_local_tools() {
    clear_screen

    echo "Etape 0 : Vérifications de la machine locale"
    echo ""

    local -a missing=()
    local cmd
    for cmd in nix git ssh ssh-keygen scp shred; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing+=("$cmd")
        fi
    done

    if [[ ${#missing[@]} -gt 0 ]]; then
        echo "/!\\ Commandes manquantes : ${missing[*]}"
        echo "    Installe-les avant de continuer."
        exit 1
    fi

    if ! "${NIX[@]}" flake --help >/dev/null 2>&1; then
        echo "/!\\ Les flakes Nix ne sont pas disponibles."
        echo "    Active 'nix-command' et 'flakes' dans ta configuration Nix."
        exit 1
    fi

    # S'assurer que nixos-anywhere et ses appels internes à nix fonctionnent
    # même si les flakes ne sont pas activés globalement.
    if [[ "${NIX_CONFIG:-}" != *"experimental-features"* ]]; then
        if [[ -n "${NIX_CONFIG:-}" ]]; then
            export NIX_CONFIG="${NIX_CONFIG}"$'\n'"experimental-features = nix-command flakes"
        else
            export NIX_CONFIG="experimental-features = nix-command flakes"
        fi
    fi

    # Détecter le dépôt local pour y recopier la config générée à la fin.
    if [[ -f "${SCRIPT_DIR}/flake.nix" ]]; then
        LOCAL_REPO_DIR="$SCRIPT_DIR"
    elif [[ -f "$(pwd)/flake.nix" ]]; then
        LOCAL_REPO_DIR="$(pwd)"
    fi

    # Sauvegarder la configuration git existante avant de la modifier.
    PREV_GIT_CREDENTIAL_HELPER=$(git config --global --get credential.helper 2>/dev/null || true)

    echo "Machine locale prête."
    sleep 1
}

# ============================================================================
# Identifiants et branche Git
# ============================================================================

setup_git_auth() {
    PREV_GIT_CREDENTIAL_HELPER=$(git config --global --get credential.helper 2>/dev/null || true)

    GIT_CRED_FILE=$(mktemp /tmp/.git-creds-XXXXXX)
    chmod 600 "$GIT_CRED_FILE"

    # Stocker les credentials dans un fichier temporaire (non visible dans ps)
    printf 'https://%s:%s@%s\n' "$gitusername" "$gitpassword" "${GIT_REPO_URL%%/*}" > "$GIT_CRED_FILE"
    git config --global credential.helper "store --file ${GIT_CRED_FILE}"

    # Effacer le mot de passe de la mémoire
    unset gitpassword
}

get_git_credentials() {
    clear_screen

    echo "Etape 1 : Identifiants Git"
    echo ""

    echo "Le dépôt Git utilisé est : https://${GIT_REPO_URL}"
    read -r -p "Entrer votre identifiant git : " gitusername
    read -r -s -p "Entrer votre mot de passe git : " gitpassword
    echo ""
    setup_git_auth
}

select_git_branch() {
    clear_screen

    echo "Etape 1b : Sélection de la branche Git"
    echo ""

    local remote_refs
    if ! remote_refs=$(git ls-remote --symref "https://${GIT_REPO_URL}" 2>&1); then
        echo "/!\\ Impossible de contacter le dépôt Git :"
        echo ""
        echo "$remote_refs"
        exit 1
    fi

    local default_branch
    default_branch=$(printf '%s\n' "$remote_refs" \
        | awk '/^ref:/ { sub("refs/heads/", "", $2); print $2; exit }')

    local -a branches
    local branch
    while IFS= read -r branch; do
        if [[ -n "$branch" ]]; then
            branches+=("$branch")
        fi
    done < <(printf '%s\n' "$remote_refs" \
        | awk '$1 != "ref:" && $2 ~ /^refs\/heads\// { sub("refs/heads/", "", $2); print $2 }' \
        | sort -u)

    if [[ ${#branches[@]} -eq 0 ]]; then
        echo "/!\\ Aucune branche distante trouvée."
        exit 1
    fi

    echo "Branches disponibles :"
    echo ""
    local i
    for i in "${!branches[@]}"; do
        if [[ "${branches[$i]}" = "$default_branch" ]]; then
            echo "  [$((i + 1))] ${branches[$i]} (branche par défaut)"
        else
            echo "  [$((i + 1))] ${branches[$i]}"
        fi
    done
    echo ""

    local choice selected
    while true; do
        if [[ -n "$default_branch" ]]; then
            read -r -p "Branche à installer [Entrée = ${default_branch}] : " choice
        else
            read -r -p "Branche à installer : " choice
        fi

        if [[ -z "$choice" ]]; then
            if [[ -n "$default_branch" ]]; then
                GIT_BRANCH="$default_branch"
                break
            fi
            echo "/!\\ Veuillez entrer un numéro ou un nom de branche."
            continue
        fi

        if [[ "$choice" =~ ^[0-9]+$ ]] \
            && [[ "$choice" -ge 1 ]] \
            && [[ "$choice" -le "${#branches[@]}" ]]; then
            GIT_BRANCH="${branches[$((choice - 1))]}"
            break
        fi

        selected=""
        for branch in "${branches[@]}"; do
            if [[ "$branch" = "$choice" ]]; then
                selected="$branch"
                break
            fi
        done

        if [[ -n "$selected" ]]; then
            GIT_BRANCH="$selected"
            break
        fi

        echo "/!\\ Veuillez entrer un numéro valide ou un nom de branche."
        echo ""
    done

    echo ""
    echo "Branche sélectionnée : $GIT_BRANCH"
    sleep 2
}

fetch_config_tmp() {
    clear_screen

    echo "Etape 2 : Récupération de la configuration NixOS"
    echo ""

    echo "Clonage du dépôt dans ${LOCAL_TMP_CONFIG}..."
    rm -rf "$LOCAL_TMP_CONFIG"

    local clone_opts=()
    if [[ -n "$GIT_BRANCH" ]]; then
        clone_opts=(--branch "$GIT_BRANCH")
    fi

    if ! git clone -q "${clone_opts[@]}" "https://${GIT_REPO_URL}" "$LOCAL_TMP_CONFIG"; then
        echo "/!\\ Échec du clonage du dépôt."
        exit 1
    fi

    # On supprime .git pour que Nix prenne en compte les fichiers générés
    # (hardware-configuration.nix, mount.nix, etc.) sans devoir les committer.
    rm -rf "$LOCAL_TMP_CONFIG/.git"

    echo "Configuration récupérée."
    sleep 1
}

# ============================================================================
# Sélection de l'hôte
# ============================================================================

get_hosts_from_flake() {
    local raw
    if ! raw=$("${NIX[@]}" eval --raw "path:${LOCAL_TMP_CONFIG}#nixosConfigurations" \
        --apply 'xs: builtins.concatStringsSep "\n" (builtins.attrNames xs)' 2>/tmp/nix-vps-hosts.err); then
        echo ""
        echo "/!\\ Erreur lors de l'évaluation du flake :"
        echo ""
        cat /tmp/nix-vps-hosts.err
        rm -f /tmp/nix-vps-hosts.err
        return 1
    fi
    rm -f /tmp/nix-vps-hosts.err

    local host
    while IFS= read -r host; do
        [[ -z "$host" ]] && continue
        [[ "$host" = "greep-nixos-live" ]] && continue
        [[ "$host" = jax-wsl ]] && continue
        [[ "$host" = varian ]] && continue

        # V1 : seuls les hôtes avec une configuration disko.
        [[ -f "$LOCAL_TMP_CONFIG/hosts/${host}/disko.nix" ]] || continue

        # V1 : pas de LUKS.
        if grep -rqE 'boot\.initrd\.luks|/dev/mapper/cryptroot|luks\.devices' \
            --exclude='disko.nix' "$LOCAL_TMP_CONFIG/hosts/${host}" 2>/dev/null; then
            continue
        fi

        # V1 : pas de Secure Boot (sauf si le host le désactive explicitement).
        if grep -rqE 'secureboot\.enable[[:space:]]*=[[:space:]]*true' \
            "$LOCAL_TMP_CONFIG/hosts/${host}" 2>/dev/null \
            && ! grep -rqE 'secureboot\.enable[[:space:]]*=[[:space:]]*lib\.mkForce[[:space:]]*false' \
                "$LOCAL_TMP_CONFIG/hosts/${host}" 2>/dev/null; then
            continue
        fi

        # Exclusion de sécurité si des variantes d'installation apparaissent.
        [[ "$host" = *-install ]] && continue

        printf '%s\n' "$host"
    done <<< "$raw"
}

select_host() {
    clear_screen

    echo "Etape 3 : Sélection de l'hôte"
    echo ""
    echo "Chargement en cours..."

    local hosts_raw
    if ! hosts_raw=$(get_hosts_from_flake); then
        exit 1
    fi

    clear_screen
    echo "Etape 3 : Sélection de l'hôte"
    echo ""

    if [[ -z "$hosts_raw" ]]; then
        echo "/!\\ Aucun hôte installable via disko trouvé dans le flake."
        echo ""
        exit 1
    fi

    local -a host_options=()
    local line
    while IFS= read -r line; do
        [[ -n "$line" ]] && host_options+=("$line")
    done <<< "$hosts_raw"

    echo "Sélectionnez l'hôte à installer sur le VPS :"
    echo "(Les hôtes avec LUKS, Secure Boot ou sans configuration disko ne sont pas proposés.)"
    echo ""

    PS3="Votre choix : "
    select choice in "${host_options[@]}"; do
        if [[ -n "${choice:-}" ]]; then
            FLAKE_CONFIG="$choice"
            break
        fi
        echo ""
        echo "/!\\ Veuillez entrer un hôte valide"
        echo ""
    done

    echo ""
    echo "Hôte sélectionné : $FLAKE_CONFIG"

    local host_dir="${LOCAL_TMP_CONFIG}/hosts/${FLAKE_CONFIG}"
    if [[ ! -f "${host_dir}/disko.nix" ]]; then
        echo "/!\\ ${host_dir}/disko.nix introuvable."
        exit 1
    fi
    if [[ ! -f "${host_dir}/default.nix" ]]; then
        echo "/!\\ ${host_dir}/default.nix introuvable."
        exit 1
    fi

    sleep 2
}

# ============================================================================
# Connexion à la cible
# ============================================================================

ssh_bootstrap() {
    local -a opts=(
        -p "$TARGET_PORT"
        -o ConnectTimeout=10
        -o StrictHostKeyChecking=accept-new
        -o ControlMaster=auto
        -o ControlPersist=120
        -o ControlPath=/tmp/nixos-vps-bootstrap-%r@%h:%p
    )
    if [[ -n "$TARGET_SSH_KEY" ]]; then
        opts+=(-i "$TARGET_SSH_KEY" -o IdentitiesOnly=yes)
    fi
    ssh "${opts[@]}" "${TARGET_USER}@${TARGET_HOST}" "$@"
}

ssh_installer() {
    ssh \
        -p "$TARGET_INSTALLER_PORT" \
        -i "$INSTALL_KEY" \
        -o IdentitiesOnly=yes \
        -o BatchMode=yes \
        -o ConnectTimeout=10 \
        -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile=/dev/null \
        "root@${TARGET_HOST}" "$@"
}

remote_file_exists() {
    local path="$1"
    ssh_bootstrap "${REMOTE_SUDO}test -e $(printf '%q' "$path")" >/dev/null 2>&1
}

remote_cat() {
    local path="$1"
    ssh_bootstrap "${REMOTE_SUDO}cat $(printf '%q' "$path")"
}

select_target() {
    clear_screen

    echo "Etape 4 : Connexion au VPS"
    echo ""

    rm -f /tmp/nixos-vps-bootstrap-* 2>/dev/null || true

    read -r -p "Adresse ou user@host du VPS : " TARGET_INPUT
    if [[ -z "$TARGET_INPUT" ]]; then
        echo "/!\\ L'adresse ne peut pas être vide."
        exit 1
    fi

    if [[ "$TARGET_INPUT" == *"@"* ]]; then
        TARGET_USER="${TARGET_INPUT%@*}"
        TARGET_HOST="${TARGET_INPUT#*@}"
    else
        TARGET_USER="root"
        TARGET_HOST="$TARGET_INPUT"
    fi

    if [[ -z "$TARGET_HOST" || -z "$TARGET_USER" ]]; then
        echo "/!\\ Adresse SSH invalide."
        exit 1
    fi

    local port_input
    read -r -p "Port SSH [22] : " port_input
    TARGET_PORT="${port_input:-22}"
    if [[ ! "$TARGET_PORT" =~ ^[0-9]+$ ]] || [[ "$TARGET_PORT" -lt 1 ]] || [[ "$TARGET_PORT" -gt 65535 ]]; then
        echo "/!\\ Port SSH invalide : $TARGET_PORT"
        exit 1
    fi

    local key_input
    read -r -p "Clé SSH privée pour la connexion initiale (vide = ssh-agent/config) : " key_input
    if [[ -n "$key_input" ]]; then
        TARGET_SSH_KEY="${key_input/#\~/$HOME}"
        if [[ ! -f "$TARGET_SSH_KEY" ]]; then
            echo "/!\\ Clé SSH introuvable : $TARGET_SSH_KEY"
            exit 1
        fi
    fi

    echo ""
    echo "Test de la connexion SSH..."

    if ! ssh_bootstrap true; then
        echo "/!\\ Connexion SSH impossible."
        echo "    Vérifie l'adresse, le port, la clé ou utilise user@host."
        exit 1
    fi

    echo "Connexion SSH OK."
    echo ""

    local facts
    facts=$(ssh_bootstrap sh -s <<'REMOTE'
set -e
echo "OS=$(uname -s)"
echo "ARCH=$(uname -m)"
echo "UID=$(id -u)"

SUDO=""
if [ "$(id -u)" -ne 0 ]; then
    if command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
        SUDO="sudo "
        echo "SUDO=1"
    else
        echo "SUDO=0"
    fi
else
    echo "SUDO=1"
fi

if [ -d /sys/firmware/efi ]; then
    echo "EFI=1"
else
    echo "EFI=0"
fi

SB_FILE=/sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c
if [ -f "$SB_FILE" ]; then
    SB=$(od -An -tu1 -j4 -N1 "$SB_FILE" 2>/dev/null | tr -d ' \n')
    echo "SECUREBOOT=${SB:-0}"
else
    echo "SECUREBOOT=0"
fi

echo "MEM_MB=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)"

if command -v lsblk >/dev/null 2>&1; then
    echo "HAS_LSBLK=1"
else
    echo "HAS_LSBLK=0"
fi

for c in tar setsid cpio kexec; do
    if command -v "$c" >/dev/null 2>&1; then
        case "$c" in
            tar)    echo "HAS_TAR=1" ;;
            setsid) echo "HAS_SETSID=1" ;;
            cpio)   echo "HAS_CPIO=1" ;;
            kexec)  echo "HAS_KEXEC=1" ;;
        esac
    else
        case "$c" in
            tar)    echo "HAS_TAR=0" ;;
            setsid) echo "HAS_SETSID=0" ;;
            cpio)   echo "HAS_CPIO=0" ;;
            kexec)  echo "HAS_KEXEC=0" ;;
        esac
    fi
done

if ${SUDO}test -f /etc/ssh/ssh_host_ed25519_key; then
    echo "HOST_KEY=1"
else
    echo "HOST_KEY=0"
fi

if ${SUDO}test -f /root/.secrets/keys.txt; then
    echo "SOPS_KEY=1"
else
    echo "SOPS_KEY=0"
fi

if ${SUDO}test -f /root/.ssh/authorized_keys; then
    echo "ROOT_AUTH=1"
else
    echo "ROOT_AUTH=0"
fi
REMOTE
)

    declare -A FACTS=()
    local key value
    while IFS='=' read -r key value; do
        [[ -z "$key" ]] && continue
        FACTS["$key"]="$value"
    done <<< "$facts"

    local os="${FACTS[OS]:-unknown}"
    local arch="${FACTS[ARCH]:-unknown}"
    local uid="${FACTS[UID]:-unknown}"
    local sudo_ok="${FACTS[SUDO]:-0}"
    local efi="${FACTS[EFI]:-0}"
    local secureboot="${FACTS[SECUREBOOT]:-0}"
    local mem_mb="${FACTS[MEM_MB]:-0}"

    if [[ "$os" != "Linux" ]]; then
        echo "/!\\ La cible n'est pas sous Linux (détecté : $os)."
        exit 1
    fi

    if [[ "$arch" != "x86_64" ]]; then
        echo "/!\\ Architecture non supportée en V1 : $arch"
        echo "    nixos-anywhere peut gérer aarch64, mais cette version du script est prévue pour x86_64."
        exit 1
    fi

    if [[ "$uid" = "0" ]]; then
        TARGET_IS_ROOT=true
        REMOTE_SUDO=""
    elif [[ "$sudo_ok" = "1" ]]; then
        TARGET_IS_ROOT=false
        REMOTE_SUDO="sudo "
    else
        echo "/!\\ Il faut être root ou avoir sudo sans mot de passe sur la cible."
        exit 1
    fi

    if [[ "$mem_mb" -lt 1024 ]]; then
        echo "/!\\ RAM insuffisante pour kexec : ${mem_mb} Mo (minimum ~1 Go)."
        exit 1
    fi
    if [[ "$mem_mb" -lt 1536 ]]; then
        echo "/!\\ Attention : seulement ${mem_mb} Mo de RAM. L'installation peut être lente."
    fi

    if [[ "${FACTS[HAS_LSBLK]:-0}" != "1" ]]; then
        echo "/!\\ La commande lsblk est absente sur la cible (paquet util-linux)."
        exit 1
    fi
    if [[ "${FACTS[HAS_TAR]:-0}" != "1" || "${FACTS[HAS_SETSID]:-0}" != "1" || "${FACTS[HAS_CPIO]:-0}" != "1" ]]; then
        echo "/!\\ La cible doit fournir tar, setsid et cpio pour nixos-anywhere."
        exit 1
    fi
    if [[ "${FACTS[HAS_KEXEC]:-0}" != "1" ]]; then
        echo "/!\\ Attention : commande kexec absente. nixos-anywhere utilise son propre bundle,"
        echo "    mais l'installation peut échouer sur certains systèmes."
    fi

    if [[ "$efi" = "1" ]]; then
        BOOT_MODE="efi"
    else
        BOOT_MODE="bios"
    fi

    if [[ "$secureboot" = "1" ]]; then
        echo ""
        echo "/!\\ Secure Boot est ACTIF sur la cible."
        echo "    Cette version du script ne gère pas la signature Secure Boot."
        echo "    Désactive Secure Boot dans le firmware du VPS avant de continuer."
        exit 1
    fi

    if [[ "${FACTS[HOST_KEY]:-0}" = "1" ]]; then
        OLD_HOST_KEY_FOUND=true
    fi
    if [[ "${FACTS[ROOT_AUTH]:-0}" = "1" ]]; then
        OLD_AUTH_KEYS_FOUND=true
    fi
    if [[ "${FACTS[SOPS_KEY]:-0}" = "1" ]]; then
        OLD_SOPS_KEY_FOUND=true
    fi

    echo ""
    echo "Résumé de la cible :"
    echo "  - OS           : $os ($arch)"
    echo "  - Utilisateur  : $TARGET_USER"
    echo "  - Root         : $([[ "$TARGET_IS_ROOT" = true ]] && echo oui || echo non)"
    echo "  - Sudo         : $([[ "$TARGET_IS_ROOT" = true || "$REMOTE_SUDO" = "sudo " ]] && echo oui || echo non)"
    echo "  - RAM          : ${mem_mb} Mo"
    echo "  - Démarrage    : $([[ "$BOOT_MODE" = "efi" ]] && echo UEFI || echo BIOS)"
    echo "  - Clé hôte     : $([[ "$OLD_HOST_KEY_FOUND" = true ]] && echo présente || echo absente)"
    echo "  - Sops keys    : $([[ "$OLD_SOPS_KEY_FOUND" = true ]] && echo présente || echo absente)"
    echo "  - Authorized   : $([[ "$OLD_AUTH_KEYS_FOUND" = true ]] && echo présente || echo absente)"
    echo ""

    echo "Informations réseau de l'ancien système :"
    ssh_bootstrap sh -s <<'REMOTE' || true
echo "Interfaces IPv4 :"
ip -o -4 addr show 2>/dev/null | awk '{printf "  - %s : %s\n", $2, $4}'
echo "Passerelle par défaut :"
ip route show default 2>/dev/null | sed 's/^/  /'
echo "Adresses MAC :"
ip -o link show 2>/dev/null | awk '/link\/ether/ {printf "  - %s : %s\n", $2, $(NF-2)}'
REMOTE

    echo ""
    echo "Vérifie que le networking.nix de l'hôte correspond bien à ces informations."
    echo ""
    echo "/!\\ Rappel : l'installateur kexec utilise DHCP."
    echo "    Si le VPS n'a pas de DHCP, l'installation échouera après le kexec."
    echo "    Dans ce cas, il faudra une image kexec personnalisée avec l'IP statique."
    echo ""
    read -r -p "Appuyez sur Entrée pour continuer..." _
    sleep 1
}

# ============================================================================
# Sélection du disque
# ============================================================================

select_disk() {
    clear_screen

    echo "Etape 5 : Sélection du disque distant"
    echo ""

    local raw
    if ! raw=$(ssh_bootstrap "lsblk -dn -o NAME,TYPE,SIZE,ROTA" 2>/dev/null); then
        echo "/!\\ Impossible de lister les disques de la cible."
        exit 1
    fi

    local -a disk_names=()
    local -a disk_sizes=()
    local -a disk_rotas=()
    local name type size rota

    while read -r name type size rota; do
        [[ "$type" = "disk" ]] || continue
        disk_names+=("$name")
        disk_sizes+=("$size")
        disk_rotas+=("$rota")
    done <<< "$raw"

    if [[ ${#disk_names[@]} -eq 0 ]]; then
        echo "/!\\ Aucun disque trouvé sur la cible."
        exit 1
    fi

    echo "Disques disponibles :"
    echo ""

    local i model interface
    for i in "${!disk_names[@]}"; do
        name="${disk_names[$i]}"
        size="${disk_sizes[$i]}"
        rota="${disk_rotas[$i]}"
        model=$(ssh_bootstrap "lsblk -dn -o MODEL /dev/${name} | xargs" 2>/dev/null || echo "Inconnu")

        if [[ "$name" = *mmcblk* ]]; then
            interface="eMMC"
        elif [[ "$name" = *nvme* ]]; then
            interface="NVMe SSD"
        elif [[ "$rota" = "0" ]]; then
            interface="SSD / virtio"
        else
            interface="HDD"
        fi

        echo "  [$(($i + 1))] /dev/${name}"
        echo "      Taille : ${size}"
        echo "      Modèle : ${model:-Inconnu}"
        echo "      Interface : ${interface}"
        echo ""
    done

    PS3="Disque à utiliser : "
    select disk_choice in "${disk_names[@]}"; do
        if [[ -n "${disk_choice:-}" ]]; then
            DISK="/dev/${disk_choice}"
            break
        fi
        echo ""
        echo "/!\\ Veuillez entrer un disque valide"
        echo ""
    done

    echo ""
    echo "Disque sélectionné : $DISK"
    echo ""
    echo "Partitions actuellement présentes sur $DISK :"
    ssh_bootstrap "lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT '$DISK'" 2>/dev/null || true
    echo ""

    local confirm
    read -r -p "Tapez 'OUI' pour confirmer que ce disque sera entièrement effacé : " confirm
    if [[ "$confirm" != "OUI" ]]; then
        echo "Installation annulée."
        exit 1
    fi

    sleep 1
}

# ============================================================================
# Validation de la configuration de l'hôte
# ============================================================================

validate_host_config() {
    clear_screen

    echo "Etape 6 : Validation de la configuration de l'hôte"
    echo ""

    local host_dir="${LOCAL_TMP_CONFIG}/hosts/${FLAKE_CONFIG}"
    local disko_nix="${host_dir}/disko.nix"
    local bootloader_nix="${host_dir}/bootloader.nix"
    local mount_nix="${host_dir}/mount.nix"
    local hardware_nix="${host_dir}/hardware-configuration.nix"
    local default_nix="${host_dir}/default.nix"

    if [[ ! -f "$disko_nix" ]]; then
        echo "/!\\ Fichier disko.nix introuvable pour ${FLAKE_CONFIG}."
        exit 1
    fi

    if ! grep -q 'disk\.main' "$disko_nix"; then
        echo "/!\\ Le disko.nix de ${FLAKE_CONFIG} ne définit pas 'disk.main'."
        echo "    Ce script V1 suppose une configuration disko avec disko.devices.disk.main."
        exit 1
    fi

    if grep -qE 'luks[[:space:]]*\?[[:space:]]*true' "$disko_nix"; then
        echo "/!\\ Le disko.nix de ${FLAKE_CONFIG} active LUKS par défaut."
        echo "    LUKS n'est pas supporté par cette version du script."
        exit 1
    fi

    # V1 : pas de LUKS. On refuse les hôtes dont la configuration en dépend.
    if grep -rqE 'boot\.initrd\.luks|/dev/mapper/cryptroot|luks\.devices' \
        --exclude='disko.nix' "$host_dir"; then
        echo "/!\\ La configuration de ${FLAKE_CONFIG} dépend de LUKS."
        echo "    LUKS n'est pas supporté par cette version du script."
        echo "    Utilise un hôte non chiffré (par exemple billcipher ou jax-server-vm)."
        exit 1
    fi

    # Un hardware-configuration.nix est nécessaire pour évaluer le flake.
    # S'il manque, on crée un fichier générique ; il sera remplacé après disko.
    if [[ ! -f "$hardware_nix" ]]; then
        cat > "$hardware_nix" <<'EOF'
{
  lib,
  modulesPath,
  ...
}:

{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  swapDevices = [ ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
EOF
        echo "  hardware-configuration.nix générique créé."
    fi

    # Un mount.nix est nécessaire si default.nix l'importe.
    if [[ ! -f "$mount_nix" ]]; then
        cat > "$mount_nix" <<'EOF'
_:

{
  swapDevices = [ ];
}
EOF
        echo "  mount.nix minimal créé."
    fi

    if ! grep -q './hardware-configuration.nix' "$default_nix"; then
        echo "/!\\ ${FLAKE_CONFIG}/default.nix n'importe pas hardware-configuration.nix."
        exit 1
    fi

    if ! grep -q './mount.nix' "$default_nix"; then
        echo "/!\\ ${FLAKE_CONFIG}/default.nix n'importe pas mount.nix."
        exit 1
    fi

    if [[ "$BOOT_MODE" = "bios" ]]; then
        echo "  Cible en BIOS : vérification de la configuration Limine BIOS..."

        if ! grep -qE 'EF02|bios_grub' "$disko_nix"; then
            echo "/!\\ Le disko.nix de ${FLAKE_CONFIG} ne contient pas de partition EF02/bios_grub."
            echo "    Une installation BIOS est impossible avec cette configuration."
            exit 1
        fi

        if [[ ! -f "$bootloader_nix" ]]; then
            echo "/!\\ bootloader.nix introuvable pour ${FLAKE_CONFIG}."
            exit 1
        fi

        if ! grep -q 'biosSupport' "$bootloader_nix"; then
            echo "/!\\ Le bootloader.nix de ${FLAKE_CONFIG} ne force pas le support BIOS."
            echo "    Utilise un hôte configuré pour BIOS (comme billcipher) ou adapte la configuration."
            exit 1
        fi

        if ! grep -q 'biosDevice' "$bootloader_nix"; then
            echo "/!\\ Le bootloader.nix de ${FLAKE_CONFIG} ne définit pas biosDevice."
            exit 1
        fi

        # Remplacer le disque BIOS par celui choisi sur la cible.
        sed -i -E 's#(biosDevice[[:space:]]*=[[:space:]]*(lib\.mkForce[[:space:]]*)?")[^"]*"#\1'"${DISK}"'"#' "$bootloader_nix"

        echo "  Limine BIOS configuré sur ${DISK}."
    else
        echo "  Cible en UEFI : vérification de la configuration Limine EFI..."

        if [[ -f "$bootloader_nix" ]]; then
            if grep -qE 'biosSupport[[:space:]]*=[[:space:]]*(lib\.mkForce[[:space:]]*)?true' "$bootloader_nix" \
                || grep -qE 'efiSupport[[:space:]]*=[[:space:]]*(lib\.mkForce[[:space:]]*)?false' "$bootloader_nix"; then
                echo "/!\\ Le bootloader.nix de ${FLAKE_CONFIG} force le mode BIOS."
                echo "    La cible est en UEFI : utilise un hôte configuré pour UEFI."
                exit 1
            fi
        fi

        if ! grep -qE 'EF00|ESP' "$disko_nix"; then
            echo "/!\\ Le disko.nix de ${FLAKE_CONFIG} ne contient pas de partition ESP (EF00)."
            exit 1
        fi

        echo "  Limine EFI configuré."
    fi

    if [[ -f "${host_dir}/configuration.nix" ]] \
        && grep -q 'secureboot\.enable[[:space:]]*=[[:space:]]*true' "${host_dir}/configuration.nix" \
        && ! grep -rq 'secureboot\.enable[[:space:]]*=[[:space:]]*lib\.mkForce[[:space:]]*false' "$host_dir"; then
        echo "/!\\ La configuration de ${FLAKE_CONFIG} active Secure Boot."
        echo "    Cette version du script ne gère pas Secure Boot."
        exit 1
    fi

    echo ""
    echo "Configuration de l'hôte validée."
    sleep 2
}

# ============================================================================
# Clé SSH temporaire d'installation
# ============================================================================

prepare_install_key() {
    echo ""
    echo "Génération de la clé SSH temporaire d'installation..."

    rm -f "$INSTALL_KEY" "${INSTALL_KEY}.pub"
    ssh-keygen -t ed25519 -f "$INSTALL_KEY" -N "" -C "nixos-anywhere-vps-${FLAKE_CONFIG}" >/dev/null
    chmod 600 "$INSTALL_KEY"

    echo "  Clé temporaire : $INSTALL_KEY"
}

bootstrap_install_key() {
    echo ""
    echo "Autorisation de la clé temporaire sur l'ancien système..."

    # Ajouter la clé au compte utilisé pour la connexion initiale.
    if ! ssh_bootstrap "mkdir -p ~/.ssh && chmod 700 ~/.ssh && touch ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys && cat >> ~/.ssh/authorized_keys" < "${INSTALL_KEY}.pub"; then
        echo "/!\\ Impossible d'ajouter la clé temporaire à ~/.ssh/authorized_keys."
        exit 1
    fi

    # Si l'utilisateur initial n'est pas root, l'ajouter aussi à root.
    if [[ "$TARGET_IS_ROOT" != true ]]; then
        if ! ssh_bootstrap "${REMOTE_SUDO}sh -c 'mkdir -p /root/.ssh && chmod 700 /root/.ssh && touch /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys && cat >> /root/.ssh/authorized_keys'" < "${INSTALL_KEY}.pub"; then
            echo "/!\\ Impossible d'ajouter la clé temporaire à /root/.ssh/authorized_keys."
            exit 1
        fi
    fi

    if ! ssh -p "$TARGET_PORT" -i "$INSTALL_KEY" \
        -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10 \
        -o StrictHostKeyChecking=accept-new \
        "${TARGET_USER}@${TARGET_HOST}" true; then
        echo "/!\\ La clé temporaire ne permet pas de se connecter à la cible."
        exit 1
    fi

    echo "  Clé temporaire autorisée."
}

# ============================================================================
# Récupération des clés et secrets de l'ancien système
# ============================================================================

collect_old_system_material() {
    clear_screen

    echo "Etape 7 : Sauvegarde des clés et secrets de l'ancien système"
    echo ""

    rm -rf "$LOCAL_TMP_EXTRA"
    install -d -m 700 \
        "$LOCAL_TMP_EXTRA" \
        "$LOCAL_TMP_EXTRA/etc/ssh" \
        "$LOCAL_TMP_EXTRA/root/.ssh" \
        "$LOCAL_TMP_EXTRA/root/.secrets"

    local type priv pub
    for type in ed25519 rsa ecdsa; do
        priv="/etc/ssh/ssh_host_${type}_key"
        pub="${priv}.pub"

        if remote_file_exists "$priv"; then
            if remote_cat "$priv" > "${LOCAL_TMP_EXTRA}${priv}"; then
                chmod 600 "${LOCAL_TMP_EXTRA}${priv}"
                OLD_HOST_KEY_FOUND=true
                echo "  Clé hôte copiée : ${priv}"
            else
                echo "  /!\\ Impossible de copier ${priv}"
            fi
        fi

        if remote_file_exists "$pub"; then
            if remote_cat "$pub" > "${LOCAL_TMP_EXTRA}${pub}"; then
                chmod 644 "${LOCAL_TMP_EXTRA}${pub}"
            fi
        fi
    done

    # Clés autorisées de root.
    if remote_file_exists "/root/.ssh/authorized_keys"; then
        if remote_cat "/root/.ssh/authorized_keys" > "${LOCAL_TMP_EXTRA}/root/.ssh/authorized_keys"; then
            chmod 600 "${LOCAL_TMP_EXTRA}/root/.ssh/authorized_keys"
            if [[ -s "${LOCAL_TMP_EXTRA}/root/.ssh/authorized_keys" ]]; then
                OLD_AUTH_KEYS_FOUND=true
            fi
            echo "  authorized_keys root copié."
        fi
    fi

    # Ancien emplacement NixOS / sshd.
    if remote_file_exists "/etc/ssh/authorized_keys.d/root"; then
        remote_cat "/etc/ssh/authorized_keys.d/root" >> "${LOCAL_TMP_EXTRA}/root/.ssh/authorized_keys" || true
        if [[ -s "${LOCAL_TMP_EXTRA}/root/.ssh/authorized_keys" ]]; then
            OLD_AUTH_KEYS_FOUND=true
        fi
    fi

    # Si l'utilisateur initial n'est pas root, récupérer aussi ses clés.
    if [[ "$TARGET_IS_ROOT" != true ]]; then
        if ssh_bootstrap "test -f ~/.ssh/authorized_keys && cat ~/.ssh/authorized_keys" \
            >> "${LOCAL_TMP_EXTRA}/root/.ssh/authorized_keys" 2>/dev/null; then
            if [[ -s "${LOCAL_TMP_EXTRA}/root/.ssh/authorized_keys" ]]; then
                OLD_AUTH_KEYS_FOUND=true
            fi
        fi
    fi

    # Clé age utilisée par sops-nix.
    if remote_file_exists "/root/.secrets/keys.txt"; then
        if remote_cat "/root/.secrets/keys.txt" > "${LOCAL_TMP_EXTRA}/root/.secrets/keys.txt"; then
            chmod 600 "${LOCAL_TMP_EXTRA}/root/.secrets/keys.txt"
            OLD_SOPS_KEY_FOUND=true
            echo "  /root/.secrets/keys.txt copié."
        fi
    fi

    # Toujours ajouter la clé temporaire aux authorized_keys pour garder
    # un accès root de secours après le redémarrage.
    touch "${LOCAL_TMP_EXTRA}/root/.ssh/authorized_keys"
    chmod 600 "${LOCAL_TMP_EXTRA}/root/.ssh/authorized_keys"
    cat "${INSTALL_KEY}.pub" >> "${LOCAL_TMP_EXTRA}/root/.ssh/authorized_keys"

    echo ""
    echo "Bilan des clés récupérées :"
    echo "  - Clé hôte SSH        : $([[ "$OLD_HOST_KEY_FOUND" = true ]] && echo oui || echo non)"
    echo "  - authorized_keys     : $([[ "$OLD_AUTH_KEYS_FOUND" = true ]] && echo oui || echo non)"
    echo "  - Clé age sops        : $([[ "$OLD_SOPS_KEY_FOUND" = true ]] && echo oui || echo non)"

    # Vérifier si la clé age de l'hôte est présente dans .sops.yaml.
    local pub_key="${LOCAL_TMP_EXTRA}/etc/ssh/ssh_host_ed25519_key.pub"
    if [[ -f "$pub_key" ]]; then
        local age_key=""
        if command -v ssh-to-age >/dev/null 2>&1; then
            age_key=$(ssh-to-age < "$pub_key" 2>/dev/null || true)
        else
            age_key=$("${NIX[@]}" shell nixpkgs#ssh-to-age -c ssh-to-age < "$pub_key" 2>/dev/null || true)
        fi

        if [[ -n "$age_key" ]]; then
            echo ""
            echo "  Clé age du host : $age_key"
            if grep -q "$age_key" "${LOCAL_TMP_CONFIG}/.sops.yaml" 2>/dev/null; then
                echo "  Cette clé est présente dans .sops.yaml."
            else
                echo "  /!\\ Cette clé n'est pas présente dans .sops.yaml."
                if [[ "$OLD_SOPS_KEY_FOUND" != true ]]; then
                    echo "  /!\\ Aucune clé age de secours récupérée : sops ne pourra probablement"
                    echo "      pas déchiffrer les secrets au premier démarrage."
                    echo "      L'accès root restera possible via les authorized_keys copiées."
                fi
            fi
        fi
    fi

    echo ""
    read -r -p "Appuyez sur Entrée pour continuer..." _
    sleep 1
}

# ============================================================================
# Flake wrapper pour l'installation disko
# ============================================================================

prepare_wrapper_flake() {
    clear_screen

    echo "Etape 8 : Préparation du flake d'installation"
    echo ""

    rm -rf "$LOCAL_TMP_INSTALL"
    mkdir -p "$LOCAL_TMP_INSTALL"

    cat > "${LOCAL_TMP_INSTALL}/flake.nix" <<EOF
{
  inputs.src.url = "path:${LOCAL_TMP_CONFIG}";

  outputs = { self, src }: {
    nixosConfigurations."${FLAKE_CONFIG}" =
      src.nixosConfigurations."${FLAKE_CONFIG}".extendModules {
        modules = [
          src.inputs.disko.nixosModules.disko
          (import (src.outPath + "/hosts/${FLAKE_CONFIG}/disko.nix") {
            disk = "${DISK}";
            luks = false;
          })
          {
            disko.enableConfig = false;
          }
        ];
      };
  };
}
EOF

    echo "  Flake wrapper généré : ${LOCAL_TMP_INSTALL}/flake.nix"
    echo ""
    echo "  Évaluation du script disko..."

    if ! "${NIX[@]}" eval --raw \
        "path:${LOCAL_TMP_INSTALL}#nixosConfigurations.${FLAKE_CONFIG}.config.system.build.diskoScript.drvPath" \
        >/dev/null 2>/tmp/nix-vps-disko.err; then
        echo "/!\\ Impossible d'évaluer le script disko :"
        echo ""
        cat /tmp/nix-vps-disko.err
        rm -f /tmp/nix-vps-disko.err
        exit 1
    fi
    rm -f /tmp/nix-vps-disko.err

    echo "  Script disko évalué avec succès."

    echo "  Vérification de nixos-anywhere..."
    if ! "${NIX[@]}" run "$NIXOS_ANYWHERE" -- --help \
        >/dev/null 2>/tmp/nix-vps-anywhere.err; then
        echo "/!\\ Impossible de lancer nixos-anywhere :"
        echo ""
        cat /tmp/nix-vps-anywhere.err
        rm -f /tmp/nix-vps-anywhere.err
        exit 1
    fi
    rm -f /tmp/nix-vps-anywhere.err
    echo "  nixos-anywhere disponible."

    sleep 1
}

# ============================================================================
# Phase 1 : kexec + disko
# ============================================================================

run_phase1() {
    clear_screen

    echo "Etape 9 : Partitionnement du VPS (phase 1/2)"
    echo ""
    echo "/!\\ ATTENTION : le disque ${DISK} de ${TARGET_HOST} va être entièrement effacé."
    echo ""

    local confirm
    read -r -p "Tapez 'EFFACER' pour lancer le partitionnement : " confirm
    if [[ "$confirm" != "EFFACER" ]]; then
        echo "Installation annulée."
        exit 1
    fi

    echo ""
    echo "Lancement de nixos-anywhere (kexec + disko)..."
    echo ""

    DISK_WIPED=true

    "${NIX[@]}" run "$NIXOS_ANYWHERE" -- \
        --flake "${LOCAL_TMP_INSTALL}#${FLAKE_CONFIG}" \
        --target-host "${TARGET_USER}@${TARGET_HOST}" \
        -i "$INSTALL_KEY" \
        --ssh-port "$TARGET_PORT" \
        --phases kexec,disko

    echo ""
    echo "Partitionnement terminé."
    sleep 2
}

# ============================================================================
# Récupération du hardware config et mise à jour de mount.nix
# ============================================================================

fetch_hardware_config() {
    clear_screen

    echo "Etape 10 : Récupération du hardware-configuration.nix réel"
    echo ""

    local host_dir="${LOCAL_TMP_CONFIG}/hosts/${FLAKE_CONFIG}"
    local out="${host_dir}/hardware-configuration.nix"
    local attempt

    for attempt in 1 2 3 4 5; do
        if ssh_installer 'nixos-generate-config --root /mnt --show-hardware-config' > "$out" 2>/tmp/nix-vps-hw.err; then
            break
        fi
        if [[ "$attempt" -eq 5 ]]; then
            echo "/!\\ Impossible de générer le hardware-configuration.nix :"
            cat /tmp/nix-vps-hw.err
            rm -f /tmp/nix-vps-hw.err
            exit 1
        fi
        sleep 3
    done
    rm -f /tmp/nix-vps-hw.err

    if ! grep -q 'fileSystems' "$out"; then
        echo "/!\\ Le fichier généré ne contient pas de fileSystems :"
        echo ""
        cat "$out"
        exit 1
    fi

    echo "  hardware-configuration.nix récupéré."
    sleep 1
}

update_mount_nix() {
    clear_screen

    echo "Etape 11 : Mise à jour de mount.nix"
    echo ""

    local mount_nix="${LOCAL_TMP_CONFIG}/hosts/${FLAKE_CONFIG}/mount.nix"

    if [[ ! -f "$mount_nix" ]]; then
        cat > "$mount_nix" <<'EOF'
_:

{
  swapDevices = [ ];
}
EOF
        echo "  mount.nix minimal créé."
    fi

    # Supprimer les blocs fileSystems (couverts par hardware-configuration.nix).
    # Le scan gère les deux formes utilisées dans le dépôt :
    #   fileSystems."/xxx" = { ... };
    #   fileSystems = { ... };
    #   fileSystems = let ... in { ... };
    awk '
        function skip_statement(line,   i, c) {
            for (i = 1; i <= length(line); i++) {
                c = substr(line, i, 1)
                if (!seen_open) {
                    # fileSystems = let ... in { ... }; : ignorer les ; du let
                    # tant que l attrset final n est pas encore ouvert.
                    if (c == "{") {
                        seen_open = 1
                        depth = 1
                    }
                } else {
                    if (c == "{") depth++
                    else if (c == "}") depth--
                    else if (c == ";" && depth == 0) return 1
                }
            }
            return 0
        }
        {
            if (!skipping) {
                if ($0 ~ /^[[:space:]]*fileSystems[[:space:]]*=/ \
                    || $0 ~ /^[[:space:]]*fileSystems\."[^"]*"[[:space:]]*=/) {
                    skipping = 1
                    seen_open = 0
                    depth = 0
                } else {
                    print
                    next
                }
            }

            if (skipping) {
                if (skip_statement($0)) {
                    skipping = 0
                    seen_open = 0
                    depth = 0
                }
                next
            }
        }
    ' "$mount_nix" > "${mount_nix}.tmp" && mv "${mount_nix}.tmp" "$mount_nix"

    if grep -qE '^[[:space:]]*fileSystems' "$mount_nix"; then
        echo "/!\\ Il reste des blocs fileSystems dans ${mount_nix}."
        echo "    Supprime-les manuellement avant de relancer."
        exit 1
    fi

    # Récupérer l'UUID réel de la racine depuis l'installateur.
    local root_src root_uuid
    root_src=$(ssh_installer "findmnt -n -o SOURCE /mnt | sed 's/\\[.*//'" 2>/dev/null || true)
    if [[ -n "$root_src" ]]; then
        root_uuid=$(ssh_installer "blkid -s UUID -o value '${root_src}'" 2>/dev/null || true)
    fi

    if [[ -n "${root_uuid:-}" ]]; then
        NEW_ROOT_UUID="$root_uuid"
        echo "  UUID racine : $NEW_ROOT_UUID"

        # Mettre à jour resumeDevice si présent (hibernation).
        if grep -q 'resumeDevice' "$mount_nix"; then
            local old_uuid
            old_uuid=$(grep -oE '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}' "$mount_nix" | head -1 || true)
            if [[ -n "$old_uuid" && "$old_uuid" != "$NEW_ROOT_UUID" ]]; then
                sed -i "s/${old_uuid}/${NEW_ROOT_UUID}/g" "$mount_nix"
                echo "  resumeDevice : $old_uuid -> $NEW_ROOT_UUID"
            fi
            echo "  /!\\ resumeDevice détecté : vérifie le resume_offset d'hibernation si utilisé."
        fi
    fi

    echo ""
    echo "  mount.nix mis à jour :"
    sed 's/^/    /' "$mount_nix"

    sleep 2
}

# ============================================================================
# Phase 2 : installation + reboot
# ============================================================================

run_phase2() {
    clear_screen

    echo "Etape 12 : Installation de NixOS (phase 2/2)"
    echo ""

    echo "Vérification de l'évaluation de la configuration finale..."
    if ! "${NIX[@]}" eval --raw \
        "path:${LOCAL_TMP_CONFIG}#nixosConfigurations.${FLAKE_CONFIG}.config.system.build.toplevel.drvPath" \
        >/dev/null 2>/tmp/nix-vps-eval.err; then
        echo "/!\\ La configuration finale ne s'évalue pas :"
        echo ""
        cat /tmp/nix-vps-eval.err
        rm -f /tmp/nix-vps-eval.err
        exit 1
    fi
    rm -f /tmp/nix-vps-eval.err

    echo "  Configuration finale valide."
    echo ""
    echo "Lancement de nixos-install via nixos-anywhere..."
    echo ""

    "${NIX[@]}" run "$NIXOS_ANYWHERE" -- \
        --flake "${LOCAL_TMP_CONFIG}#${FLAKE_CONFIG}" \
        --target-host "root@${TARGET_HOST}" \
        -i "$INSTALL_KEY" \
        --ssh-port "$TARGET_INSTALLER_PORT" \
        --phases install,reboot \
        --extra-files "$LOCAL_TMP_EXTRA"

    TARGET_INSTALLED=true
    echo ""
    echo "Installation terminée. Attente du redémarrage..."
    sleep 2
}

wait_for_reboot() {
    clear_screen

    echo "Etape 13 : Attente du redémarrage du VPS"
    echo ""

    local start=$SECONDS
    local timeout=900
    local dots=0

    while (( SECONDS - start < timeout )); do
        if ssh_installer 'test -e /run/current-system' >/dev/null 2>&1; then
            echo ""
            echo "  VPS joignable en SSH."
            TARGET_INSTALLED=true
            return 0
        fi

        if (( dots % 6 == 0 )); then
            echo -n "."
        fi
        dots=$((dots + 1))
        sleep 5
    done

    echo ""
    echo "/!\\ Le VPS n'a pas répondu après ${timeout} secondes."
    echo "    Vérifie la console du provider et la configuration réseau du host."
    return 1
}

# ============================================================================
# Post-installation
# ============================================================================

postinstall() {
    clear_screen

    echo "Etape 14 : Finalisation de l'installation"
    echo ""

    local target_user="greep"
    local clone_ok=false
    local branch_q
    printf -v branch_q '%q' "$GIT_BRANCH"

    echo "  Version NixOS : $(ssh_installer 'nixos-version' 2>/dev/null || echo 'inconnue')"

    if ! ssh_installer "id '${target_user}' >/dev/null 2>&1"; then
        echo "  /!\\ L'utilisateur ${target_user} n'existe pas sur la cible."
        echo "      Le clone de la configuration sera ignoré."
        return 0
    fi

    # Cloner le dépôt Git dans le home de greep.
    echo "  Clone de la configuration dans /home/${target_user}/nixos-config..."

    if ssh_installer "test -e /home/${target_user}/nixos-config"; then
        ssh_installer "mv /home/${target_user}/nixos-config /home/${target_user}/nixos-config.bak.\$(date +%s)" || true
    fi

    if [[ -n "$GIT_CRED_FILE" ]]; then
        ssh_installer "umask 077; cat > /home/${target_user}/.git-credentials" < "$GIT_CRED_FILE"
        ssh_installer "chown ${target_user}:users /home/${target_user}/.git-credentials 2>/dev/null || chown ${target_user} /home/${target_user}/.git-credentials; chmod 600 /home/${target_user}/.git-credentials"
    fi

    if ! ssh_installer "su - ${target_user} -c 'git config --global credential.helper store && git clone -q --branch ${branch_q} https://${GIT_REPO_URL} /home/${target_user}/nixos-config'"; then
        echo "  /!\\ Échec du clone Git. La configuration reste disponible dans /etc/nixos"
        echo "      ou dans les fichiers d'installation."
    else
        echo "  Dépôt cloné."
        clone_ok=true

        # Copier les fichiers générés dans le dépôt cloné.
        local host_dir="${LOCAL_TMP_CONFIG}/hosts/${FLAKE_CONFIG}"
        local remote_host_dir="/home/${target_user}/nixos-config/hosts/${FLAKE_CONFIG}"
        local -a files_to_copy=(
            "${host_dir}/hardware-configuration.nix"
            "${host_dir}/mount.nix"
        )
        if [[ -f "${host_dir}/bootloader.nix" ]]; then
            files_to_copy+=("${host_dir}/bootloader.nix")
        fi

        ssh_installer "mkdir -p '${remote_host_dir}'"

        scp -q -P "$TARGET_INSTALLER_PORT" -i "$INSTALL_KEY" \
            -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
            "${files_to_copy[@]}" \
            "root@${TARGET_HOST}:${remote_host_dir}/"

        ssh_installer "chown -R ${target_user}:users '${remote_host_dir}' 2>/dev/null || chown -R ${target_user} '${remote_host_dir}'"
    fi

    # Nettoyer les credentials Git sur la cible.
    ssh_installer "rm -f /home/${target_user}/.git-credentials"
    ssh_installer "su - ${target_user} -c 'git config --global --unset credential.helper || true'" >/dev/null 2>&1 || true
    rm -f "$GIT_CRED_FILE"
    GIT_CRED_FILE=""

    # Lien /etc/nixos uniquement si le clone a réussi.
    if [[ "$clone_ok" = true ]]; then
        ssh_installer "if [ -e /etc/nixos ] && [ ! -L /etc/nixos ]; then mv /etc/nixos /etc/nixos.bak; fi; ln -sfn /home/${target_user}/nixos-config /etc/nixos"
        CONFIG_LINKED=true
        echo "  Lien /etc/nixos créé."
    else
        echo "  /!\\ /etc/nixos n'a pas été créé car le clone Git a échoué."
        echo "      Tu pourras le faire manuellement après avoir corrigé l'accès Git."
    fi

    # État de sops.
    local sops_state
    sops_state=$(ssh_installer "systemctl show -p ActiveState --value sops-install-secrets 2>/dev/null || true")
    if [[ "$sops_state" = "failed" ]]; then
        echo ""
        echo "  /!\\ sops-install-secrets est en échec."
        echo "      Vérifie que la clé age du host est dans .sops.yaml,"
        echo "      ou que /root/.secrets/keys.txt contient une clé valide."
    else
        echo "  État sops : ${sops_state:-inconnu}"
    fi

    # Retirer la clé temporaire des authorized_keys si on a une clé de secours.
    if [[ "$OLD_AUTH_KEYS_FOUND" = true ]]; then
        ssh_installer "sed -i '/nixos-anywhere-vps-/d' /root/.ssh/authorized_keys" >/dev/null 2>&1 || true
    fi

    echo ""
    echo "Finalisation terminée."
    sleep 2
}

# ============================================================================
# Copie des fichiers générés dans le dépôt local
# ============================================================================

copy_config_back() {
    clear_screen

    echo "Etape 15 : Récupération des fichiers générés"
    echo ""

    local host_dir="${LOCAL_TMP_CONFIG}/hosts/${FLAKE_CONFIG}"
    local dest_dir=""
    local timestamp
    timestamp="$(date +%Y%m%d-%H%M%S)"

    if [[ -n "$LOCAL_REPO_DIR" && -d "${LOCAL_REPO_DIR}/hosts/${FLAKE_CONFIG}" ]]; then
        dest_dir="${LOCAL_REPO_DIR}/hosts/${FLAKE_CONFIG}"
        echo "Les fichiers suivants ont été générés pour ${FLAKE_CONFIG} :"
        echo "  - hardware-configuration.nix"
        echo "  - mount.nix"
        if [[ -f "${host_dir}/bootloader.nix" ]]; then
            echo "  - bootloader.nix"
        fi
        echo ""
        echo "Ils sont déjà présents dans le dépôt cloné sur le VPS."
        echo ""

        local copy_choice
        read -r -p "Les copier aussi dans le dépôt local ${dest_dir} ? [O/n] : " copy_choice
        case "${copy_choice,,}" in
            n|non)
                dest_dir=""
                ;;
            *)
                ;;
        esac
    fi

    if [[ -z "$dest_dir" ]]; then
        dest_dir="${HOME}/nixos-vps-artifacts/${FLAKE_CONFIG}-${timestamp}"
        mkdir -p "$dest_dir"
        echo "Copie des fichiers dans ${dest_dir}..."
    else
        mkdir -p "$dest_dir"
        echo "Copie des fichiers dans ${dest_dir}..."
    fi

    cp -f "${host_dir}/hardware-configuration.nix" "${dest_dir}/hardware-configuration.nix"
    cp -f "${host_dir}/mount.nix" "${dest_dir}/mount.nix"
    if [[ -f "${host_dir}/bootloader.nix" ]]; then
        cp -f "${host_dir}/bootloader.nix" "${dest_dir}/bootloader.nix"
    fi

    echo "  Fichiers copiés dans ${dest_dir}"

    if [[ -n "$LOCAL_REPO_DIR" ]]; then
        echo ""
        echo "Pense à vérifier et committer ces fichiers dans le dépôt :"
        echo "  git -C ${LOCAL_REPO_DIR} diff -- hosts/${FLAKE_CONFIG}"
    fi

    sleep 2
}

# ============================================================================
# Fin
# ============================================================================

finished() {
    clear_screen

    echo "/!\\ Installation terminée !"
    echo ""
    echo "Hôte        : ${FLAKE_CONFIG}"
    echo "VPS         : ${TARGET_HOST}"
    echo "Disque      : ${DISK}"
    echo "Démarrage   : $([[ "$BOOT_MODE" = "efi" ]] && echo UEFI || echo BIOS)"
    echo "UUID racine : ${NEW_ROOT_UUID:-inconnu}"
    echo ""
    echo "Tu peux te connecter avec :"
    echo "  ssh greep@${TARGET_HOST}"
    echo "  ssh root@${TARGET_HOST}"
    echo ""
    if [[ "$CONFIG_LINKED" = true ]]; then
        echo "La configuration est disponible dans /etc/nixos sur le VPS."
    else
        echo "/!\\ /etc/nixos n'a pas été configuré (clone Git en échec)."
        echo "    Vérifie l'accès Git puis clone manuellement la configuration."
    fi
    echo "Pense à commit/push les fichiers hardware-configuration.nix, mount.nix"
    echo "et éventuellement bootloader.nix récupérés dans ton dépôt local."
    echo ""

    INSTALL_SUCCESS=true
    cleanup_all
    exit 0
}

# ============================================================================
# Main
# ============================================================================

main() {
    require_local_tools
    get_git_credentials
    select_git_branch
    fetch_config_tmp
    select_host
    select_target
    select_disk
    validate_host_config
    prepare_install_key
    prepare_wrapper_flake
    collect_old_system_material
    bootstrap_install_key
    run_phase1
    fetch_hardware_config
    update_mount_nix
    run_phase2
    wait_for_reboot
    postinstall
    copy_config_back
    finished
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main
fi
