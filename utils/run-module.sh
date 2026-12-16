#!/bin/bash

source ./utils/lib-logger.sh

FAILED_MODULES=()

run_module() {
    local name="$1"
    shift

    "$@"
    local status=$?

    if [[ $status -ne 0 ]]; then
        log_fail "$name installation failed"
        FAILED_MODULES+=("$name")
    fi

    script_divider
    return $status
}

# ─────────────────────────────────────────────────────────────────────────────
# print_post_install_summary
# Prints the failed modules and the notes the modules registered, so the user
# knows what to do after the installation.
# ─────────────────────────────────────────────────────────────────────────────

print_post_install_summary() {
    local note
    local i=1

    log_info "======== Installation finished: next steps ========\n"

    if [[ ${#FAILED_MODULES[@]} -gt 0 ]]; then
        log_warn "These modules failed: ${FAILED_MODULES[*]}"
        log_warn "See ${LOGS_DIR:-./logs}/error.log for details, then run ./installer.sh again to retry them.\n"
    fi

    if [[ ${#POST_INSTALL_NOTES[@]} -eq 0 ]]; then
        log_success "Nothing else to do. Everything is ready to use.\n"
        return 0
    fi

    for note in "${POST_INSTALL_NOTES[@]}"; do
        log_info "  $i. $note"
        i=$((i + 1))
    done
    echo ""
}
