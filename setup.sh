#!/bin/bash

# If executed as root via sudo, re-run as the original user so privilege
# escalation can be managed explicitly within the script.
if [ "$EUID" -eq 0 ]; then
    if [ -n "$SUDO_USER" ]; then
        SCRIPT_PATH=$(readlink -f "$0")
        exec sudo -u "$SUDO_USER" ORIGINAL_USER="$SUDO_USER" bash "$SCRIPT_PATH" "$@"
    else
        echo "Please run this script as a non-root user with sudo privileges."
        exit 1
    fi
fi

# Get the username of the user who invoked sudo
REAL_USER=${ORIGINAL_USER:-${SUDO_USER:-$(whoami)}}
HOME_DIR=$(eval echo ~$REAL_USER)

# Function to print colored output
print_status() {
    echo -e "\e[1;34m==> $1\e[0m"
}

# Validate sudo credentials once and keep them alive for the duration of the script
print_status "Refreshing sudo credentials (you will be prompted once if needed)"
if ! sudo -v; then
    echo "Unable to acquire sudo credentials. Ensure your user has sudo access."
    exit 1
fi

keep_sudo_alive() {
    while true; do
        sleep 60
        sudo -n true 2>/dev/null || break
    done
}

keep_sudo_alive &
SUDO_KEEPALIVE_PID=$!

cleanup() {
    if [ -n "$SUDO_KEEPALIVE_PID" ]; then
        kill "$SUDO_KEEPALIVE_PID" 2>/dev/null
        wait "$SUDO_KEEPALIVE_PID" 2>/dev/null
    fi
}

trap cleanup EXIT INT TERM

export YAY_SUDO="sudo -n"

# Function to check if command was successful
check_status() {
    if [ $? -eq 0 ]; then
        echo -e "\e[1;32m==> Success: $1\e[0m"
    else
        echo -e "\e[1;31m==> Error: $1\e[0m"
        exit 1
    fi
}

# Function to check if a package is installed
is_package_installed() {
    pacman -Qi "$1" >/dev/null 2>&1
}

# Function to check if an AUR package is installed
is_aur_package_installed() {
    yay -Qi "$1" >/dev/null 2>&1
}

# Install yay if not already installed
print_status "Checking/Installing yay AUR helper"
if ! command -v yay &> /dev/null; then
    cd /tmp
    rm -rf yay  # Clean up any existing yay directory
    git clone https://aur.archlinux.org/yay.git
    cd yay
    makepkg -si --noconfirm
    cd ..
    rm -rf yay
    check_status "yay installation"
else
    echo "yay is already installed, skipping..."
fi

# Add system update
print_status "Updating system packages"
sudo pacman -Syu --noconfirm
check_status "System update"

# Install AUR packages as non-root user
print_status "Installing AUR packages"
AUR_PACKAGES=(
    "postman-bin"
    "google-chrome"
    "spotify"
    "nvm"
    "zoom"
    "cursor-bin"
    "windsurf"
    "visual-studio-code-bin"
    "extension-manager"
    "redis"
    "zed"
    "zen-browser-bin"
    
)

for package in "${AUR_PACKAGES[@]}"; do
    if ! is_aur_package_installed "$package"; then
        echo "Installing $package..."
        yay --sudoloop --noconfirm -S "$package"
    else
        echo "$package is already installed, skipping..."
    fi
done
check_status "AUR packages installation"

# Install official packages
print_status "Installing official packages"
OFFICIAL_PACKAGES=(
    "docker"
    "docker-compose"
    "github-cli"
    "postgresql"
    "jdk-openjdk"
    "jdk17-openjdk"
    "android-tools"
    "gimp"
    "blender"
    "inkscape"
    "libreoffice-fresh"
    "obs-studio"
    "ttf-fira-code"
    "ttf-firacode-nerd"
    "ttf-hack-nerd"
    "python-virtualenv"
    "redis"
    "git"
    "base-devel"        # Essential for development
    "python-pip"       # Python package manager
    "cmake"            # Build system
    "vim"              # Text editor
    "neovim"           # Modern vim
    "htop"             # Process viewer
    "tmux"             # Terminal multiplexer
    "wget"             # File downloader
    "curl"             # URL transfer tool
    "qemu-full"
    "qemu-img"
    "libvirt" 
    "virt-install" 
    "virt-manager" 
    "virt-viewer"
    "edk2-ovmf"
    "swtpm"
    "guestfs-tools" 
    "libosinfo"
)

for package in "${OFFICIAL_PACKAGES[@]}"; do
    if ! is_package_installed "$package"; then
        echo "Installing $package..."
        sudo pacman -S --noconfirm "$package"
    else
        echo "$package is already installed, skipping..."
    fi
done
check_status "Official packages installation"

# Configure Java environment for the real user (only if not already configured)
print_status "Checking/Configuring Java environment"
if ! grep -q "JAVA_17_HOME" "$HOME_DIR/.bashrc"; then
    cat >> "$HOME_DIR/.bashrc" <<'EOL'

# Java configuration
export JAVA_17_HOME=/usr/lib/jvm/java-17-openjdk
export JAVA_23_HOME=/usr/lib/jvm/java-23-openjdk
export JAVA_HOME=$JAVA_17_HOME
export PATH=$JAVA_HOME/bin:$PATH

use_java17() {
    export JAVA_HOME=$JAVA_17_HOME
    export PATH=$(echo $PATH | sed "s|/usr/lib/jvm/[^/]*/bin:|$JAVA_HOME/bin:|")
    echo "Switched to Java 17"
    java -version
}

use_java23() {
    export JAVA_HOME=$JAVA_23_HOME
    export PATH=$(echo $PATH | sed "s|/usr/lib/jvm/[^/]*/bin:|$JAVA_HOME/bin:|")
    echo "Switched to Java 23"
    java -version
}

# Android SDK configuration
export ANDROID_HOME=$HOME/Android/Sdk
export PATH=$PATH:$ANDROID_HOME/emulator
export PATH=$PATH:$ANDROID_HOME/platform-tools

# NVM configuration
export NVM_DIR="$HOME/.nvm"
[ -s "/usr/share/nvm/init-nvm.sh" ] && \. "/usr/share/nvm/init-nvm.sh"
EOL
    check_status "Java and environment configuration"
else
    echo "Java environment already configured, skipping..."
fi

# Configure PostgreSQL if not already initialized
print_status "Checking/Configuring PostgreSQL"
if [ ! -d "/var/lib/postgres/data" ] || [ -z "$(ls -A /var/lib/postgres/data)" ]; then
    sudo -u postgres initdb -D /var/lib/postgres/data
    sudo systemctl start postgresql
    sudo systemctl enable postgresql
    sudo systemctl enable libvirtd.service
    sudo systemctl start libvirtd.service
    sudo virsh net-start default
    sudo virsh net-autostart default
    # Set PostgreSQL password
    print_status "Setting PostgreSQL password"
    sudo -u postgres psql -c "ALTER USER postgres WITH PASSWORD '123456';"
    check_status "PostgreSQL initialization and password configuration"
else
    echo "PostgreSQL already initialized, skipping..."
fi

# Configure Redis if not already running
print_status "Checking/Configuring Redis"
if ! sudo systemctl is-active --quiet redis; then
    sudo systemctl start redis
    sudo systemctl enable redis
    check_status "Redis service configuration"
else
    echo "Redis already running and enabled, skipping..."
fi

# Configure Docker if not already set up
print_status "Checking/Configuring Docker service"
if ! sudo systemctl is-active --quiet docker; then
    sudo systemctl enable docker
    sudo systemctl start docker
fi

# Add user to docker group if not already added
if ! groups "$REAL_USER" | grep -q docker; then
    sudo usermod -aG docker "$REAL_USER"
    check_status "Docker service configuration"
else
    echo "User already in docker group, skipping..."
fi

print_status "Installation completed successfully!"
echo "Please note: Some changes require a system restart to take effect."
echo "Script executed by user: $REAL_USER"

# Add restart prompt
read -p "Would you like to restart the system now? (y/N) " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    print_status "Restarting system in 5 seconds..."
    sleep 5
    sudo reboot
else
    echo "Please remember to restart your system later for all changes to take effect."
fi
