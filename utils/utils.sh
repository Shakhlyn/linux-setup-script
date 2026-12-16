#!/bin/bash

source ./utils/lib-logger.sh


error_exit() {
  log_error "$1" >&2
  exit 1
}


generate_log_files() {
    log_info "Setting up log directory and files..."

    # Check and create logs directory if it doesn't exist
    if [[ ! -d "$LOGS_DIR" ]]; then
        if ! mkdir -p "$LOGS_DIR"; then
            error_exit "Failed to create logs directory: $LOGS_DIR"
        fi
        log_info "Created logs directory: $LOGS_DIR"
    else
        log_info "Logs directory already exists: $LOGS_DIR"
    fi

    # Initialize (truncate/create) each log file
    for log_file in "${LOG_FILES[@]}"; do
        if ! : > "$log_file"; then
            error_exit "Failed to initialize log file: $log_file"
        fi
        log_info "Ready: $log_file"
    done

    log_info "All log files are ready in $LOGS_DIR"
}


is_installed() {
    local target="$1"

    log_info "Checking for $target ..."

    if command -v "$target" &> /dev/null; then
        log_info "Found in PATH: $(command -v "$target")"
        return 0
    fi

    if dpkg-query -W -f='${Status}' "$target" 2>/dev/null | grep -q "install ok installed"; then
        log_info "Installed via apt"
        return 0
    fi

    if snap list 2>/dev/null | grep -q "^$target "; then
        log_info "Installed via snap"
        return 0
    fi

    if flatpak list --app 2>/dev/null | grep -q -i "$target"; then
        log_info "Installed via flatpak"
        return 0
    fi

    # Check for pip packages (Python)
    if python3 -m pip show "$target" &> /dev/null; then
        log_info "Installed via pip"
        return 0
    fi

    return 1
}


update_apt() {
    local retries=5
    local delay=5
    local count=0

    log_info "Updating apt package indexes..."

    while ! sudo apt update -qq; do
        count=$((count + 1))
        if [[ $count -ge $retries ]]; then
            error_exit "Error: 'apt update' failed after $retries attempts." >&2
        fi
        log_error "apt update failed (attempt $count/$retries). Retrying in $delay seconds..."
        sleep $delay
    done

    log_success "apt package indexes updated successfully.\n"
}



# ─────────────────────────────────────────────────────────────────────────────
# update_dnf
# Refreshes the dnf package index with retry logic.
# ─────────────────────────────────────────────────────────────────────────────
 
update_dnf() {
    local retries=5
    local delay=5
    local count=0
 
    log_info "Updating dnf package cache..."
 
    while ! sudo dnf makecache -q; do
        count=$((count + 1))
        if [[ $count -ge $retries ]]; then
            error_exit "'dnf makecache' failed after $retries attempts. Check your internet connection."
        fi
        log_error "dnf makecache failed (attempt $count/$retries). Retrying in ${delay}s..."
        sleep "$delay"
    done
 
    log_success "dnf package cache updated.\n"
}

# ─────────────────────────────────────────────────────────────────────────────
# update_packages
# Distro-aware wrapper. Call this from main.sh instead of update_apt directly.
# ─────────────────────────────────────────────────────────────────────────────
 
update_packages() {
    case "${DISTRO:-}" in
        ubuntu | lubuntu | pop)
            update_apt
            ;;
        fedora)
            update_dnf
            ;;
        *)
            error_exit "update_packages: Unsupported distribution '${DISTRO:-unset}'."
            ;;
    esac
}


# ─────────────────────────────────────────────────────────────────────────────
# install_packages for ubuntu/pop os/ lubuntu
# ─────────────────────────────────────────────────────────────────────────────


apt_install() {
    local pkg="$1"
    local cmd="${2:-$1}"

    if is_installed "$cmd"; then
        log_confirm "$pkg is already installed. Skipping re-installation..."
        return 0
    fi

    log_info "Installing $pkg..."
    if ! sudo apt install "$pkg" -y; then
        log_error "Couldn't install $pkg. Please try again later."
        return 1
    fi

    echo ""
    log_success "$pkg Installation complete\n"
}

apt_install_multiple() {
    local failed=()

    for pkg in "$@"; do
        apt_install "$pkg" || failed+=("$pkg")
    done

    if [ ${#failed[@]} -gt 0 ]; then
        log_error "Failed packages: ${failed[*]}"
        return 1
    fi
}


# ─────────────────────────────────────────────────────────────────────────────
# dnf_install <package> [binary_name] --> for fedora
# ─────────────────────────────────────────────────────────────────────────────
 
dnf_install() {
    local pkg="$1"
    local cmd="${2:-$1}"
 
    if is_installed "$cmd"; then
        log_confirm "'$pkg' is already installed. Skipping."
        return 0
    fi
 
    log_info "Installing '$pkg' via dnf..."
    if ! sudo dnf install -y "$pkg"; then
        log_error "Failed to install '$pkg'. Check your internet connection and try again."
        return 1
    fi
 
    log_success "'$pkg' installed successfully.\n"
}
 

dnf_install_multiple() {
    local failed=()

    for pkg in "$@"; do
        dnf_install "$pkg" || failed+=("$pkg")
    done

    if [ ${#failed[@]} -gt 0 ]; then
        log_error "Failed packages: ${failed[*]}"
        return 1
    fi
}


# ─────────────────────────────────────────────────────────────────────────────
# Distro-aware wrapper. Call this from main.sh instead of update_apt directly.
# ─────────────────────────────────────────────────────────────────────────────

install_packages() {
    case "${DISTRO:-}" in
        ubuntu|lubuntu|pop)
            apt_install_multiple "$@"
            ;;
        fedora)
            dnf_install_multiple "$@"
            ;;
        *)
            error_exit "install_packages: Unsupported distribution '${DISTRO:-unset}'."
            ;;
    esac
}


# ─────────────────────────────────────────────────────────────────────────────
# verify_package
# Confirms a package or binary is available after installation.
# ─────────────────────────────────────────────────────────────────────────────

verify_package() {
    local pkg="$1"

    if ! is_installed "${pkg}"; then
        log_error "${pkg} was not found after installation. Something went wrong."
        return 1
    fi

}


# ─────────────────────────────────────────────────────────────────────────────
# Shell file
# ─────────────────────────────────────────────────────────────────────────────

# Reads the login shell from the user database instead of $SHELL.
# $SHELL is fixed when the session starts, so right after 'chsh' (e.g. the
# ZSH module) it still says bash, while the user database already says zsh.

get_shell_rc_file() {
    local shell_config=""
    local login_shell default_shell

    login_shell="$(getent passwd "$USER" | cut -d: -f7)"
    default_shell=$(basename "${login_shell:-${SHELL:-}}")

    if [[ "$default_shell" == "zsh" ]]; then
        shell_config="$HOME/.zshrc"
    elif [[ "$default_shell" == "bash" ]]; then
        shell_config="$HOME/.bashrc"
    else
        error_exit "Only BASH or ZSH shell can use this script."
    fi

    echo "${shell_config}"
}


# ─────────────────────────────────────────────────────────────────────────────
# Post-install notes
# Modules call add_post_install_note when the user has to do something after
# the installation (log out, reload the shell, ...). installer.sh prints every
# note once at the end. Duplicate notes are ignored.
# ─────────────────────────────────────────────────────────────────────────────

[[ -v POST_INSTALL_NOTES ]] || POST_INSTALL_NOTES=()

add_post_install_note() {
    local note="$1"
    local existing

    for existing in "${POST_INSTALL_NOTES[@]}"; do
        [[ "$existing" == "$note" ]] && return 0
    done

    POST_INSTALL_NOTES+=("$note")
}

# Shared note for modules that write PATH entries or aliases to the rc file.
add_reload_shell_note() {
    local rc_file

    rc_file="$(get_shell_rc_file)" || return 0
    add_post_install_note "Open a new terminal (or run 'source $rc_file') to load the new PATH entries and aliases."
}
