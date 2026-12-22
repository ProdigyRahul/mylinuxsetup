#!/bin/bash

# Puts my apps, dev tools and services on a fresh Omarchy install.
# Omarchy already ships the desktop, the drivers, docker, mise, neovim, tmux
# and yay, so only what I add on top is listed here. Safe to run again: what is
# already set up is skipped.
#
# Configs live in https://github.com/ProdigyRahul/dotfiles

set -euo pipefail

if (( EUID == 0 )); then
    echo "Run this as your normal user, not root; it asks for sudo itself." >&2
    exit 1
fi

if ! command -v omarchy >/dev/null; then
    echo "This is for Omarchy (https://omarchy.org), which wasn't found here." >&2
    exit 1
fi

print_status() {
    echo -e "\e[1;34m==> $1\e[0m"
}

PACKAGES=(
    # Coding agents
    antigravity-cli
    claude-code
    cursor-cli
    openai-codex
    openai-codex-desktop
    opencode

    # Editors and terminal
    cursor-bin
    ghostty
    vim
    visual-studio-code-bin
    zed

    # Apps
    blender
    gimp
    inkscape
    obs-studio
    slack-desktop
    spotify

    # Development
    android-tools
    github-cli
    jdk-openjdk
    lld
    mold
    nasm
    python-pip
    python-virtualenv
    rustup
    xorg-server-xvfb

    # Databases (valkey is the Redis replacement)
    postgresql
    valkey

    # Virtual machines
    guestfs-tools
    libvirt
    qemu-full
    swtpm
    virt-install
    virt-manager
    virt-viewer

    # Command line and network
    7zip
    htop
    tailscale
    wget
    yazi

    # Fonts
    ttf-fira-code
    ttf-firacode-nerd
    ttf-hack-nerd
)

AUR_PACKAGES=(
    zoom
)

print_status "Updating the system"
omarchy update

print_status "Installing packages"
sudo pacman -S --needed --noconfirm "${PACKAGES[@]}"

print_status "Installing AUR packages"
yay -S --needed --noconfirm "${AUR_PACKAGES[@]}"

# mise manages the language runtimes and sets JAVA_HOME itself, in place of nvm.
print_status "Installing Java 17, Node, pnpm and bun with mise"
mise use --global java@17 node@latest pnpm@latest bun@latest

print_status "Setting up PostgreSQL"
if sudo test -s /var/lib/postgres/data/PG_VERSION; then
    echo "Already initialized, skipping..."
else
    sudo -iu postgres initdb -D /var/lib/postgres/data
fi

print_status "Enabling services"
sudo systemctl enable --now postgresql valkey libvirtd tailscaled docker

print_status "Setting up the default VM network"
sudo virsh net-autostart default
if ! sudo virsh net-list --name | grep -qx default; then
    sudo virsh net-start default
fi

# The docker group is as good as passwordless root, so Omarchy leaves you out
# of it; I want docker without sudo.
print_status "Adding $USER to the docker group"
if id -nG "$USER" | grep -qw docker; then
    echo "Already in it, skipping..."
else
    sudo usermod -aG docker "$USER"
fi

print_status "Done"
echo "Restart to pick up the docker group and any new kernel."
echo "Then: 'sudo tailscale up' to join the tailnet, and copy the configs from dotfiles."
