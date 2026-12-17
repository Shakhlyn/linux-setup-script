#!/bin/bash

# ====================================
# Script for Zsh + Oh My Zsh Installer
# ====================================


source ./utils/lib-logger.sh
source ./utils/utils.sh


check_if_ohmyzsh_installed() {
  if [ -d "$HOME/.oh-my-zsh" ]; then
    log_confirm "Oh My Zsh is already installed. Skipping.\n"
    return 0
  else
    return 1
  fi
}

# -----------------------------------------
# Install zsh based on distro
# -----------------------------------------
install_zsh() {
  printf "\n"
  cat <<'info'
  ================================
  Installing Zsh + Oh My Zsh Suite
  ================================
info
  printf "\n"

    case "$DISTRO" in
    ubuntu|debian|pop)
      sudo apt update -y
      sudo apt install -y zsh wget
      ;;
    fedora)
      sudo dnf install -y zsh wget
      ;;
#    arch)
#      sudo pacman -Sy --noconfirm zsh git wget
#      ;;
    *)
      log_error "Unsupported distribution: $DISTRO"
      return 1
      ;;
  esac

  log_success "ZSH is installed successfully.\n"
}


# -----------------------------------------
# Install Oh My Zsh
# -----------------------------------------
install_ohmyzsh() {
  log_info "Installing Oh My Zsh...\n"

#Setting RUNZSH=no tells it: Do not start Zsh automatically after installation.”
  RUNZSH=no \
  sh -c "$(wget -O - https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"

  log_success "Oh My Zsh installed.\n"
}



# -----------------------------------------
# Install plugins
# -----------------------------------------
install_plugins() {

  log_info "Installing plugins...\n"

  local ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"

  # Autosuggestions
  if [ ! -d "$ZSH_CUSTOM/plugins/zsh-autosuggestions" ]; then
    git clone https://github.com/zsh-users/zsh-autosuggestions \
      "$ZSH_CUSTOM/plugins/zsh-autosuggestions"
    log_success "zsh-autosuggestions installed.\n"
  else
    log_info "zsh-autosuggestions already installed.\n"
  fi

  # Syntax highlighting
  if [ ! -d "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting" ]; then
    git clone https://github.com/zsh-users/zsh-syntax-highlighting.git \
      "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting"
    log_success "zsh-syntax-highlighting installed."
  else
    log_info "zsh-syntax-highlighting already installed."
  fi

  printf "\n"
}



# -----------------------------------------
# Update ~/.zshrc
# -----------------------------------------
configure_zshrc() {

  log_info "Updating ~/.zshrc...\n"

  if grep -q "zsh-autosuggestions" ~/.zshrc; then
    log_info "Plugins already configured.\n"
    return
  fi

  sed -i 's/^plugins=(\(.*\))/plugins=(\1 zsh-autosuggestions zsh-syntax-highlighting)/' ~/.zshrc

  log_success "Added plugins to ~/.zshrc\n"
}



# -----------------------------------------
# Make Zsh default
# -----------------------------------------
# $SHELL only changes after a new login, so the login shell is read from the
# user database. The logout note is added only while the session still runs
# the old shell.
make_default_shell() {
  local zsh_path login_shell

  zsh_path="$(command -v zsh)"
  login_shell="$(getent passwd "$USER" | cut -d: -f7)"

  if [[ "${login_shell##*/}" != "zsh" ]]; then
    log_info "Changing default shell to zsh...\n"
    if ! chsh -s "$zsh_path"; then
      log_error "Could not change the default shell to zsh."
      return 1
    fi
    log_success "Default shell changed.\n"
  fi

  _zsh_relogin_note_if_needed
}

# The login shell is zsh but this session started before that.
_zsh_relogin_note_if_needed() {
  local login_shell

  login_shell="$(getent passwd "$USER" | cut -d: -f7)"

  # Compare names only: /bin/zsh and /usr/bin/zsh are the same shell.
  if [[ "${login_shell##*/}" == "zsh" && "${SHELL##*/}" != "zsh" ]]; then
    add_post_install_note "Log out and log back in: zsh becomes your default shell only after a new login."
  fi
}



# -----------------------------------------
# Main installer sequence
# -----------------------------------------
install_zsh_suit() {
  if is_installed "zsh"; then
    log_confirm "ZSH is already installed in your system. Skipping re-installation..."
    _zsh_relogin_note_if_needed
    return 0
  fi

  install_zsh

  if check_if_ohmyzsh_installed; then
    return 0
  fi

  install_ohmyzsh

  install_plugins
  configure_zshrc
  make_default_shell
}
