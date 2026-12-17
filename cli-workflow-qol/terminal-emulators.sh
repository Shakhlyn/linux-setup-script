#!/bin/bash

# =============================================================================
# Installs GPU-accelerated terminal emulators: Ghostty, Kitty and WezTerm.
#
#   Kitty   : distro package on every supported distro.
#   Ghostty : apt package where the distro ships it (Ubuntu 26.04+),
#             otherwise the snap. Fedora: COPR scottames/ghostty.
#   WezTerm : the official WezTerm APT repo. Fedora: COPR wezfurlong/wezterm-nightly
#             (the COPR the WezTerm docs point to).
#
# Supported: ubuntu (Lubuntu included), pop, fedora
# =============================================================================

source ./utils/lib-logger.sh
source ./utils/utils.sh

# ─────────────────────────────────────────────────────────────────────────────
# _term_enable_copr <owner/project>
# Enables a COPR repository on Fedora (installs the copr command if needed).
# ─────────────────────────────────────────────────────────────────────────────

_term_enable_copr() {
    local repo="$1"

    if ! sudo dnf install -y 'dnf-command(copr)'; then
        log_error "Could not install the dnf copr plugin."
        return 1
    fi

    log_info "Enabling COPR repository $repo..."
    if ! sudo dnf copr enable -y "$repo"; then
        log_error "Could not enable COPR repository $repo."
        return 1
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# install_kitty
# ─────────────────────────────────────────────────────────────────────────────

install_kitty() {
    log_info "-------- Kitty --------\n"

    case "${DISTRO:-}" in
        ubuntu | lubuntu | pop) apt_install kitty kitty ;;
        fedora)                 dnf_install kitty kitty ;;
        *)
            log_error "install_kitty: Unsupported distribution '${DISTRO:-unset}'."
            return 1
            ;;
    esac
}

# ─────────────────────────────────────────────────────────────────────────────
# install_ghostty
# ─────────────────────────────────────────────────────────────────────────────

_ghostty_on_ubuntu() {
    # Ubuntu 26.04+ ships ghostty in its own repositories.
    if apt-cache show ghostty &>/dev/null; then
        apt_install ghostty ghostty
        return
    fi

    # Older releases: fall back to the snap.
    if ! command -v snap &>/dev/null; then
        log_error "ghostty is not in your apt repositories and snap is not installed."
        log_info "See https://ghostty.org/docs/install/binary for other install options."
        return 1
    fi

    log_info "ghostty is not in your apt repositories. Installing the snap..."
    if ! sudo snap install ghostty --classic; then
        log_error "Could not install the ghostty snap."
        return 1
    fi

    log_success "ghostty installed successfully.\n"
}

_ghostty_on_fedora() {
    _term_enable_copr scottames/ghostty || return 1
    dnf_install ghostty ghostty
}

install_ghostty() {
    log_info "-------- Ghostty --------\n"

    if is_installed ghostty; then
        log_confirm "ghostty is already installed. Skipping re-installation..."
        return 0
    fi

    case "${DISTRO:-}" in
        ubuntu | lubuntu | pop) _ghostty_on_ubuntu ;;
        fedora)                 _ghostty_on_fedora ;;
        *)
            log_error "install_ghostty: Unsupported distribution '${DISTRO:-unset}'."
            return 1
            ;;
    esac
}

# ─────────────────────────────────────────────────────────────────────────────
# install_wezterm
# ─────────────────────────────────────────────────────────────────────────────

_wezterm_on_ubuntu() {
    local keyring="/usr/share/keyrings/wezterm-fury.gpg"

    log_info "Adding the WezTerm APT repository..."

    if ! curl -fsSL https://apt.fury.io/wez/gpg.key | sudo gpg --yes --dearmor -o "$keyring"; then
        log_error "Could not import the WezTerm GPG key."
        return 1
    fi
    sudo chmod 644 "$keyring"

    if ! echo "deb [signed-by=$keyring] https://apt.fury.io/wez/ * *" \
        | sudo tee /etc/apt/sources.list.d/wezterm.list > /dev/null; then
        log_error "Could not create the WezTerm repository file."
        return 1
    fi

    if ! sudo apt update -qq; then
        log_error "apt update failed after adding the WezTerm repository."
        return 1
    fi

    apt_install wezterm wezterm
}

_wezterm_on_fedora() {
    _term_enable_copr wezfurlong/wezterm-nightly || return 1
    dnf_install wezterm wezterm
}

install_wezterm() {
    log_info "-------- WezTerm --------\n"

    if is_installed wezterm; then
        log_confirm "wezterm is already installed. Skipping re-installation..."
        return 0
    fi

    case "${DISTRO:-}" in
        ubuntu | lubuntu | pop) _wezterm_on_ubuntu ;;
        fedora)                 _wezterm_on_fedora ;;
        *)
            log_error "install_wezterm: Unsupported distribution '${DISTRO:-unset}'."
            return 1
            ;;
    esac
}

# ─────────────────────────────────────────────────────────────────────────────
# install_terminal_emulators
# A failed emulator does not stop the rest; the function returns 1 at the end.
# ─────────────────────────────────────────────────────────────────────────────

install_terminal_emulators() {
    local failed=()

    log_info "======== Terminal Emulators Installation ========\n"

    install_ghostty || failed+=("ghostty")
    install_kitty   || failed+=("kitty")
    install_wezterm || failed+=("wezterm")

    if [[ ${#failed[@]} -gt 0 ]]; then
        log_error "Failed to install: ${failed[*]}"
        return 1
    fi

    log_success "Terminal emulators installed successfully.\n"
}
