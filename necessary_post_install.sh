#!/usr/bin/env bash
set -euo pipefail

backup_if_exists() {
    if [[ -e "$1" ]]; then
        local backup="${1}.backup.$(date +%Y%m%d_%H%M%S)"
        cp -a -- "$1" "$backup"
        echo "Backed up $1 to $backup"
    fi
}

append_once() {
    local line="$1" file="$2"
    touch "$file"
    grep -qxF -- "$line" "$file" || printf '%s\n' "$line" >> "$file"
}

if ! sudo -v; then
    echo "Error: This script requires sudo access" >&2
    exit 1
fi
cd "$HOME"

# Keep the development tools installed during manual post-install setup in sync
# with the ISO setup. `ghcup` is used as the user account to manage GHC and HLS.
echo "[SoloLinux] Installing fonts and development tools…"
sudo pacman -S --needed --noconfirm \
    git base-devel curl \
    fontconfig ttf-jetbrains-mono-nerd noto-fonts noto-fonts-emoji noto-fonts-cjk ttf-dejavu jq \
    zsh zsh-autosuggestions figlet eza zoxide fzf yad dunst ripgrep \
    gcc github-cli tree-sitter tree-sitter-cli \
    ghcup python python-pip python-virtualenv uv \
    gnome-disk-utility xcb-util-cursor xorg-xhost
fc-cache -fv

# Replace PulseAudio with the PipeWire audio stack; pacman cannot keep both
# PulseAudio and pipewire-pulse as the active PulseAudio implementation.
old_audio_packages=()
for package in pulseaudio pulseaudio-alsa; do
    if pacman -Q "$package" &>/dev/null; then
        old_audio_packages+=("$package")
    fi
done
if ((${#old_audio_packages[@]})); then
    sudo pacman -Rns --noconfirm "${old_audio_packages[@]}"
fi
sudo pacman -S --needed --noconfirm pipewire pipewire-audio pipewire-alsa pipewire-pulse wireplumber alsa-utils alsa-ucm-conf sof-firmware pavucontrol

# Starship installer is upstream's official installer.
curl -fsSL https://starship.rs/install.sh | sh -s -- -y
append_once 'eval "$(starship init bash)"' "$HOME/.bashrc"

if [[ -d "$HOME/.oh-my-zsh" ]]; then
    backup_if_exists "$HOME/.oh-my-zsh"
    rm -rf "$HOME/.oh-my-zsh"
fi
RUNZSH=no CHSH=no sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
rm -rf "$HOME/.oh-my-zsh/custom/plugins/zsh-autosuggestions"
git clone https://github.com/zsh-users/zsh-autosuggestions "$HOME/.oh-my-zsh/custom/plugins/zsh-autosuggestions"

if ! command -v yay &>/dev/null; then
    git clone https://aur.archlinux.org/yay.git "$HOME/yay-build"
    (cd "$HOME/yay-build" && makepkg -si --noconfirm)
    rm -rf "$HOME/yay-build"
fi
yay -S --needed --noconfirm brave-bin hyprshade visual-studio-code-bin waypaper snapd sddm-theme-mountain-git git-credential-manager hyprshot-gui mission-center-git jdtls java-language-server

# Hyprland, Nautilus, polkit agent, and system tools.
sudo pacman -S --needed --noconfirm \
    hyprland hyprpaper hyprlock waybar rofi fastfetch cpufetch brightnessctl kitty \
    nautilus virt-manager networkmanager neovim emacs sddm uwsm \
    xdg-desktop-portal-hyprland qt5-wayland qt6-wayland \
    polkit hyprpolkitagent meson archiso qemu yazi virtualbox

# GHCup installs and selects a compatible GHC and Haskell Language Server.
append_once '. "$HOME/.ghcup/env"' "$HOME/.zshrc"
source "$HOME/.ghcup/env"
ghcup install ghc recommended
ghcup set ghc recommended
ghcup install hls recommended
ghcup set hls recommended
command -v haskell-language-server-wrapper

backup_if_exists "$HOME/.zshrc"
backup_if_exists "$HOME/.config"
mkdir -p "$HOME/.config"
rm -rf "$HOME/SoloLinux_GUI"
git clone https://github.com/Solomon-DbW/SoloLinux_GUI "$HOME/SoloLinux_GUI"
cp "$HOME/SoloLinux_GUI/zshrcfile" "$HOME/.zshrc"

# Preserve the explicitly supported extra window-manager configs.
[[ -d "$HOME/SoloLinux_GUI/.xmonad" ]] && cp -r "$HOME/SoloLinux_GUI/.xmonad" "$HOME/"
[[ -d "$HOME/SoloLinux_GUI/i3" ]] && cp -r "$HOME/SoloLinux_GUI/i3" "$HOME/.config/"
[[ -d "$HOME/SoloLinux_GUI/qtile" ]] && cp -r "$HOME/SoloLinux_GUI/qtile" "$HOME/.config/"

for item in "$HOME"/SoloLinux_GUI/*; do
    name=$(basename "$item")
    [[ "$name" == "zshrcfile" || "$name" == "README.md" ]] && continue
    cp -r "$item" "$HOME/.config/" 2>/dev/null || true
done

sudo cp -r "$HOME/SoloLinux_GUI/sddm.conf.d" /etc/
sudo cp -r "$HOME/SoloLinux_GUI/etc-sddm.conf.d" /etc/sddm.conf.d 2>/dev/null || true
sudo mkdir -p /usr/share/sddm/themes/sololinux
sudo cp -r "$HOME/SoloLinux_GUI/usr-share-sddm-themes-sololinux/." /usr/share/sddm/themes/sololinux/ 2>/dev/null || true
rm -rf "$HOME/SoloLinux_GUI"

# The dotfile copy above replaces .zshrc, so add startup hooks afterward.
append_once 'eval "$(starship init zsh)"' "$HOME/.zshrc"
append_once '. "$HOME/.ghcup/env"' "$HOME/.zshrc"

sudo systemctl enable NetworkManager sddm
systemctl --user enable --now hyprpolkitagent.service

chmod +x "$HOME/.config/hypr/scripts/"* 2>/dev/null || true
chmod +x "$HOME/.config/waybar/switch_theme.sh" "$HOME/.config/waybar/scripts/"* 2>/dev/null || true
chsh -s "$(command -v zsh)"

# Preserve the SoloLinux identity configured by the ISO/slpm rather than
# replacing the distribution's metadata in a post-install script.
echo "Setup complete! Log out and log back in, then select Hyprland from SDDM."
