#!/usr/bin/env bash
set -euo pipefail

BLUE="\033[38;2;37;104;151m"; GREEN="\033[0;92m"; YELLOW="\033[0;93m"; RED="\033[0;91m"; RESET="\033[0m"
msg()  { echo -e "${BLUE}[SoloLinux]${RESET} $*"; }
ok()   { echo -e "${GREEN}[OK]${RESET} $*"; }
warn() { echo -e "${YELLOW}[WARN]${RESET} $*"; }
err()  { echo -e "${RED}[ERROR]${RESET} $*" >&2; }

backup_if_exists() {
    if [[ -e "$1" ]]; then
        local backup="${1}.backup.$(date +%Y%m%d_%H%M%S)"
        cp -a -- "$1" "$backup"
        warn "Backed up $1 → $backup"
    fi
}

append_once() {
    local line="$1" file="$2"
    touch "$file"
    grep -qxF -- "$line" "$file" || printf '%s\n' "$line" >> "$file"
}

if ! sudo -v; then
    err "This script requires sudo access."
    exit 1
fi
cd "$HOME"

msg "Installing core tools, fonts, and development dependencies…"
sudo slpm install \
    git base-devel curl \
    fontconfig ttf-jetbrains-mono-nerd noto-fonts noto-fonts-emoji noto-fonts-cjk ttf-dejavu jq \
    zsh zsh-autosuggestions figlet eza zoxide fzf yad dunst ripgrep \
    gcc github-cli tree-sitter tree-sitter-cli \
    ghcup python python-pip python-virtualenv uv \
    gnome-disk-utility xcb-util-cursor xorg-xhost
fc-cache -fv

msg "Configuring PipeWire audio (replacing PulseAudio if present)…"
old_audio_packages=()
for package in pulseaudio pulseaudio-alsa; do
    if pacman -Q "$package" &>/dev/null; then
        old_audio_packages+=("$package")
    fi
done
if ((${#old_audio_packages[@]})); then
    sudo pacman -Rns --noconfirm "${old_audio_packages[@]}"
fi
sudo slpm install pipewire pipewire-audio pipewire-alsa pipewire-pulse wireplumber alsa-utils alsa-ucm-conf sof-firmware pavucontrol

msg "Installing Starship prompt…"
curl -fsSL https://starship.rs/install.sh | sh -s -- -y
append_once 'eval "$(starship init bash)"' "$HOME/.bashrc"

# Install Oh My Zsh unattended, then install its autosuggestions plugin.
if [[ -d "$HOME/.oh-my-zsh" ]]; then
    backup_if_exists "$HOME/.oh-my-zsh"
    rm -rf "$HOME/.oh-my-zsh"
fi
RUNZSH=no CHSH=no sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
rm -rf "$HOME/.oh-my-zsh/custom/plugins/zsh-autosuggestions"
git clone https://github.com/zsh-users/zsh-autosuggestions "$HOME/.oh-my-zsh/custom/plugins/zsh-autosuggestions"

msg "Installing yay and AUR applications…"
if ! command -v yay &>/dev/null; then
    git clone https://aur.archlinux.org/yay.git "$HOME/yay-build"
    (cd "$HOME/yay-build" && makepkg -si --noconfirm)
    rm -rf "$HOME/yay-build"
fi
yay -S --noconfirm brave-bin hyprshade visual-studio-code-insiders-bin waypaper sddm-theme-mountain-git git-credential-manager hyprshot-gui

msg "Installing Hyprland desktop and supporting tools…"
sudo slpm install \
    hyprland hyprpaper hyprlock waybar rofi fastfetch cpufetch brightnessctl \
    kitty virt-manager networkmanager neovim emacs nautilus sddm uwsm \
    xdg-desktop-portal-hyprland qt5-wayland qt6-wayland \
    polkit hyprpolkitagent meson \
    archiso qemu yazi virtualbox

msg "Installing Haskell Language Server with GHCup…"
# Configure GHCup for this user's Zsh sessions and install a matching GHC/HLS.
append_once '. "$HOME/.ghcup/env"' "$HOME/.zshrc"
# Starship init is appended again after the GUI dotfiles are copied below.
source "$HOME/.ghcup/env"
ghcup install ghc recommended
ghcup set ghc recommended
ghcup install hls recommended
ghcup set hls recommended
command -v haskell-language-server-wrapper

msg "Backing up existing configuration and fetching SoloLinux dotfiles…"
backup_if_exists "$HOME/.zshrc"
backup_if_exists "$HOME/.config"
mkdir -p "$HOME/.config"
rm -rf "$HOME/SoloLinux_GUI"
git clone https://github.com/Solomon-DbW/SoloLinux_GUI "$HOME/SoloLinux_GUI"
cp "$HOME/SoloLinux_GUI/zshrcfile" "$HOME/.zshrc"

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

# Re-add shell integrations after replacing .zshrc with the project's dotfile.
append_once 'eval "$(starship init zsh)"' "$HOME/.zshrc"
append_once '. "$HOME/.ghcup/env"' "$HOME/.zshrc"

msg "Enabling networking, display manager, and the Hyprland polkit agent…"
sudo systemctl enable NetworkManager sddm
systemctl --user enable --now hyprpolkitagent.service

chmod +x "$HOME/.config/hypr/scripts/"* 2>/dev/null || true
chmod +x "$HOME/.config/waybar/switch_theme.sh" "$HOME/.config/waybar/scripts/"* 2>/dev/null || true

if command -v zsh >/dev/null 2>&1; then
    chsh -s "$(command -v zsh)"
fi

ok "Setup complete. Log out and back in, then choose Hyprland from SDDM."
