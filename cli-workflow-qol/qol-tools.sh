#!/bin/bash

# =============================================================================
# Installs command-line quality-of-life tools:
#   btop, tree, ripgrep, fd, bat, fzf, jq, httpie, psql, strace
# Then adds a few shell aliases and the fzf key bindings to the shell rc file.
# Supported: ubuntu (Lubuntu included: it reports ID=ubuntu), pop, fedora
# =============================================================================

source ./utils/lib-logger.sh
source ./utils/utils.sh

# ─────────────────────────────────────────────────────────────────────────────
# QOL_TOOLS
# One entry per tool: "<apt package> <dnf package> <binary name>"
# Use '-' when a package is not available for that package manager.
# ─────────────────────────────────────────────────────────────────────────────

QOL_TOOLS=(
    "btop               btop               btop"
    "tree               tree               tree"
    "ripgrep            ripgrep            rg"
    "fd-find            fd-find            fd"
    "bat                bat                bat"
    "fzf                fzf                fzf"
    "jq                 jq                 jq"
    "httpie             httpie             http"
    "postgresql-client  postgresql         psql"
    "strace             strace             strace"
)

# ─────────────────────────────────────────────────────────────────────────────
# _qol_bin_name
# Debian/Ubuntu rename some binaries to avoid clashes with other packages.
# ─────────────────────────────────────────────────────────────────────────────

_qol_bin_name() {
    local cmd="$1"

    case "${DISTRO:-}" in
        ubuntu | pop)
            case "$cmd" in
                fd)  echo "fdfind" ;;
                bat) echo "batcat" ;;
                *)   echo "$cmd" ;;
            esac
            ;;
        *)
            echo "$cmd"
            ;;
    esac
}

# ─────────────────────────────────────────────────────────────────────────────
# _qol_install_tool <apt package> <dnf package> <binary name>
# Installs one tool with the package manager of the active distribution.
# ─────────────────────────────────────────────────────────────────────────────

_qol_install_tool() {
    local apt_pkg="$1"
    local dnf_pkg="$2"
    local cmd

    cmd="$(_qol_bin_name "$3")"

    case "${DISTRO:-}" in
        ubuntu | pop)
            if [[ "$apt_pkg" == "-" ]]; then
                log_warn "$cmd has no apt package. Skipping."
                return 0
            fi
            apt_install "$apt_pkg" "$cmd"
            ;;
        fedora)
            if [[ "$dnf_pkg" == "-" ]]; then
                log_warn "$cmd has no dnf package in the default repositories. Skipping."
                return 0
            fi
            dnf_install "$dnf_pkg" "$cmd"
            ;;
        *)
            log_error "_qol_install_tool: Unsupported distribution '${DISTRO:-unset}'."
            return 1
            ;;
    esac
}

# ─────────────────────────────────────────────────────────────────────────────
# _qol_add_line <rc file> <line>
# Appends a line to the rc file unless it is already there.
# Returns 0 only when it wrote the line, so the caller knows the file changed.
# ─────────────────────────────────────────────────────────────────────────────

_qol_add_line() {
    local rc_file="$1"
    local line="$2"

    grep -qxF "$line" "$rc_file" && return 1
    echo "$line" >> "$rc_file"
}

# ─────────────────────────────────────────────────────────────────────────────
# _qol_configure_shell
# Adds aliases and fzf key bindings to the user's shell rc file.
# ─────────────────────────────────────────────────────────────────────────────

_qol_configure_shell() {
    local rc_file shell_name bat_cmd fd_cmd fzf_dir
    local changed=0

    if ! rc_file="$(get_shell_rc_file)" || [[ -z "$rc_file" ]]; then
        log_warn "Could not determine the shell rc file. Skipping shell configuration."
        return 0
    fi

    if [[ ! -f "$rc_file" ]]; then
        log_warn "$rc_file not found. Skipping shell configuration."
        return 0
    fi

    log_info "Configuring shell aliases in $rc_file...\n"

    bat_cmd="$(_qol_bin_name bat)"
    if command -v "$bat_cmd" &>/dev/null && ! grep -q "^alias cat=" "$rc_file"; then
        _qol_add_line "$rc_file" "alias cat='$bat_cmd'" && changed=1
    fi

    # Debian/Ubuntu install fd as 'fdfind'; alias it back to 'fd'.
    fd_cmd="$(_qol_bin_name fd)"
    if [[ "$fd_cmd" != "fd" ]] && command -v "$fd_cmd" &>/dev/null \
        && ! grep -q "^alias fd=" "$rc_file"; then
        _qol_add_line "$rc_file" "alias fd='$fd_cmd'" && changed=1
    fi

    if ! grep -q "^alias ll=" "$rc_file"; then
        _qol_add_line "$rc_file" "alias ll='ls -alF'" && changed=1
    fi

    if command -v fzf &>/dev/null; then
        shell_name="$(basename "$rc_file")"
        shell_name="${shell_name#.}"
        shell_name="${shell_name%rc}"

        case "${DISTRO:-}" in
            fedora) fzf_dir="/usr/share/fzf/shell" ;;
            *)      fzf_dir="/usr/share/doc/fzf/examples" ;;
        esac

        _qol_add_line "$rc_file" \
            "[ -f $fzf_dir/key-bindings.$shell_name ] && source $fzf_dir/key-bindings.$shell_name" \
            && changed=1
        log_info "fzf key bindings enabled (Ctrl+R, Ctrl+T, Alt+C)."
    fi

    if [[ $changed -eq 0 ]]; then
        log_confirm "Shell configuration is already up to date. Nothing to reload.\n"
        return 0
    fi

    log_success "Shell configuration updated. Run 'source $rc_file' or restart your terminal.\n"
    add_reload_shell_note
}

# ─────────────────────────────────────────────────────────────────────────────
# install_qol_tools
# Installs every tool in QOL_TOOLS, then configures the shell.
# A failed tool does not stop the rest; the function returns 1 at the end.
# ─────────────────────────────────────────────────────────────────────────────

install_qol_tools() {
    local entry apt_pkg dnf_pkg cmd
    local failed=()

    log_info "======== Quality-of-Life Tools Installation ========\n"

    for entry in "${QOL_TOOLS[@]}"; do
        IFS=' ' read -r apt_pkg dnf_pkg cmd <<< "$entry"
        _qol_install_tool "$apt_pkg" "$dnf_pkg" "$cmd" || failed+=("$cmd")
    done

    _qol_configure_shell

    if [[ ${#failed[@]} -gt 0 ]]; then
        log_error "Failed to install: ${failed[*]}"
        return 1
    fi

    log_success "Quality-of-Life tools installed successfully.\n"
}
