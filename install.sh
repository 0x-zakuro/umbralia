#!/usr/bin/env bash
# ══════════════════════════════════════════════════════════════
#  U M B R A L I A   —   dotfiles & system installer
# ══════════════════════════════════════════════════════════════
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_USER="$(id -un)"
TARGET_HOME="$HOME"
BACKUP_DIR="$HOME/.umbralia-backup-$(date +%Y%m%d-%H%M%S)"
TOTAL_STEPS=8

# ── Color palette (respects NO_COLOR / non-tty) ──────────────
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  B=$'\033[1m'
  D=$'\033[2m'
  R=$'\033[0m'
  GREEN=$'\033[38;5;71m'
  YELLOW=$'\033[38;5;178m'
  RED=$'\033[38;5;167m'
  BLUE=$'\033[38;5;110m'
  GRAY=$'\033[38;5;244m'
  # banner gradient (top → bottom)
  G=($'\033[38;5;189m' $'\033[38;5;153m' $'\033[38;5;111m' $'\033[38;5;105m' $'\033[38;5;99m' $'\033[38;5;61m')
else
  B='' D='' R='' GREEN='' YELLOW='' RED='' BLUE='' GRAY=''
  G=('' '' '' '' '' '')
fi

# ── Printers ─────────────────────────────────────────────────
line() { printf "  ${GRAY}%s${R}\n" "──────────────────────────────────────────────────────"; }
info() { printf "  ${BLUE}●${R} %s\n" "$1"; }
ok() { printf "  ${GREEN}✔${R} %s\n" "$1"; }
warn() { printf "  ${YELLOW}▲${R} %s\n" "$1"; }
err() { printf "  ${RED}✖${R} %s\n" "$1" >&2; }

step() { # step 3 "Official packages"
  printf "\n  ${BLUE}${B}%d${R}${GRAY}/%d${R}  ${B}%s${R}\n" "$1" "$TOTAL_STEPS" "$2"
  line
}

die() {
  err "$1"
  exit 1
}

# ── Cleanup (single trap, covers sudo keepalive + temp dir) ──
SUDO_KEEPALIVE=""
TMPDIR_YAY=""
cleanup() {
  [[ -n "$SUDO_KEEPALIVE" ]] && kill "$SUDO_KEEPALIVE" 2>/dev/null || true
  [[ -n "$TMPDIR_YAY" ]] && rm -rf "$TMPDIR_YAY" || true
}
trap cleanup EXIT

# ── Pre-flight checks ─────────────────────────────────────────
clear 2>/dev/null || true
BANNER=(
  "██╗   ██╗███╗   ███╗██████╗ ██████╗  █████╗ ██╗     ██╗ █████╗ "
  "██║   ██║████╗ ████║██╔══██╗██╔══██╗██╔══██╗██║     ██║██╔══██╗"
  "██║   ██║██╔████╔██║██████╔╝██████╔╝███████║██║     ██║███████║"
  "██║   ██║██║╚██╔╝██║██╔══██╗██╔══██╗██╔══██║██║     ██║██╔══██║"
  "╚██████╔╝██║ ╚═╝ ██║██████╔╝██║  ██║██║  ██║███████╗██║██║  ██║"
  " ╚═════╝ ╚═╝     ╚═╝╚═════╝ ╚═╝  ╚═╝╚═╝  ╚═╝╚══════╝╚═╝╚═╝  ╚═╝"
)
printf "\n"
for i in "${!BANNER[@]}"; do
  printf "  ${G[$i]}%s${R}\n" "${BANNER[$i]}"
done
printf "\n  ${GRAY}%s${R}\n\n" "dotfiles & system installer  ·  Arch Linux  ·  Hyprland"
printf "  ${GRAY}%-9s${R} %s\n" "dotfiles" "$DOTFILES_DIR"
printf "  ${GRAY}%-9s${R} %s\n" "backups" "$BACKUP_DIR"
printf "\n"

[[ $EUID -eq 0 ]] && die "Do NOT run as root — run as your normal user."
command -v pacman &>/dev/null || die "This script targets Arch Linux (pacman not found)."
ping -c1 -W3 archlinux.org &>/dev/null || die "No network connection detected."

mkdir -p "$BACKUP_DIR"

# Cache sudo + keep it alive for the whole script
sudo -v
(while true; do
  sudo -n true
  sleep 55
done) 2>/dev/null &
SUDO_KEEPALIVE=$!

backup() {
  local path="$1"
  if [[ -e "$path" ]]; then
    mkdir -p "$BACKUP_DIR$(dirname "$path")"
    cp -a "$path" "$BACKUP_DIR$path"
    info "${D}backed up →${R} $path"
  fi
}

# ─────────────────────────────────────────────────────────────
step 1 "Dotfiles → home"
backup "$TARGET_HOME/.config"
backup "$TARGET_HOME/.local"
mkdir -p "$TARGET_HOME/.config" "$TARGET_HOME/.local"
cp -r "$DOTFILES_DIR/home/kuro/.config/." "$TARGET_HOME/.config/"
cp -r "$DOTFILES_DIR/home/kuro/.local/." "$TARGET_HOME/.local/"
ok "user configs in place"

# ─────────────────────────────────────────────────────────────
step 2 "System config → /etc"
sudo cp -r "$DOTFILES_DIR/etc/." /etc/
sudo sed -i "s/__USER__/$TARGET_USER/g" \
  /etc/greetd/config.toml \
  /etc/polkit-1/rules.d/49-noctalia-greeter.rules
ok "/etc merged"

info "enabling NVIDIA runtime power management…"
echo 'ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{power/control}="auto"' |
  sudo tee /etc/udev/rules.d/80-nvidia-pm.rules >/dev/null
ok "NVIDIA power rule installed"

info "refreshing font cache…"
fc-cache -f "$TARGET_HOME/.local/share/fonts" 2>/dev/null || true
ok "font cache refreshed"

# ─────────────────────────────────────────────────────────────
step 3 "Official packages"
UCODE="amd-ucode"
grep -q GenuineIntel /proc/cpuinfo && UCODE="intel-ucode"
info "microcode: $UCODE"

sudo pacman -Syu --needed --noconfirm \
  "$UCODE" \
  adw-gtk-theme base-devel ffmpeg foot gvfs gvfs-mtp libva-mesa-driver loupe mesa mpv neovim noctalia obsidian starship udisks2 vulkan-radeon wl-clipboard zed zsh zsh-autosuggestions zsh-syntax-highlighting
ok "pacman packages installed"

# ─────────────────────────────────────────────────────────────
step 4 "yay (AUR helper)"
if command -v yay &>/dev/null; then
  info "yay already installed — skipping"
else
  TMPDIR_YAY="$(mktemp -d)"
  git clone --quiet https://aur.archlinux.org/yay.git "$TMPDIR_YAY/yay"
  (cd "$TMPDIR_YAY/yay" && makepkg -si --noconfirm)
  rm -rf "$TMPDIR_YAY" "$HOME/.cache/go"
  TMPDIR_YAY=""
  if pacman -Qi go &>/dev/null &&
    [[ "$(pacman -Qi go | awk -F': ' '/Install Reason/{print $2}')" == *"dependency"* ]]; then
    sudo pacman -Rns --noconfirm go
  fi
  ok "yay built & installed"
fi

# ─────────────────────────────────────────────────────────────
step 5 "AUR packages"
yay -S --needed --noconfirm \
  activate-linux deckcraft-bin gridcraft-bin helium-browser-bin localsend-bin luciole-git mpv-uosc noctalia-greeter qt6ct-kde rayburst-bin umbriel-git wordcraft-bin
ok "AUR packages installed"

# ─────────────────────────────────────────────────────────────
step 6 "Snapper tuning"
for cfg in /etc/snapper/configs/root /etc/snapper/configs/home; do
  if [[ -f "$cfg" ]]; then
    sudo sed -i \
      -e 's/^TIMELINE_LIMIT_HOURLY=.*/TIMELINE_LIMIT_HOURLY="4"/' \
      -e 's/^TIMELINE_LIMIT_DAILY=.*/TIMELINE_LIMIT_DAILY="0"/' \
      -e 's/^TIMELINE_LIMIT_WEEKLY=.*/TIMELINE_LIMIT_WEEKLY="3"/' \
      -e 's/^TIMELINE_LIMIT_MONTHLY=.*/TIMELINE_LIMIT_MONTHLY="3"/' \
      -e 's/^TIMELINE_LIMIT_QUARTERLY=.*/TIMELINE_LIMIT_QUARTERLY="0"/' \
      -e 's/^TIMELINE_LIMIT_YEARLY=.*/TIMELINE_LIMIT_YEARLY="0"/' \
      "$cfg"
    ok "tuned $(basename "$cfg")"
  else
    warn "$(basename "$cfg") not found — skipped"
  fi
done

if systemctl cat snapper-timeline.timer &>/dev/null; then
  sudo mkdir -p /etc/systemd/system/snapper-timeline.timer.d
  sudo tee /etc/systemd/system/snapper-timeline.timer.d/override.conf >/dev/null <<'EOF'
[Timer]
OnCalendar=
OnCalendar=00/6:00
EOF
  sudo systemctl daemon-reload
  sudo systemctl restart snapper-timeline.timer
  ok "timeline timer → every 6h"
else
  warn "snapper not installed — timer override skipped"
fi

# ─────────────────────────────────────────────────────────────
step 7 "Services"
for svc in NetworkManager bluetooth fstrim.timer udisks2; do
  if sudo systemctl enable --now "$svc" &>/dev/null; then
    ok "enabled ${D}$svc${R}"
  else
    warn "could not enable $svc"
  fi
done
if sudo systemctl enable greetd &>/dev/null; then
  ok "enabled ${D}greetd${R}"
else
  warn "could not enable greetd"
fi

# ─────────────────────────────────────────────────────────────
step 8 "Zsh as default shell"
if [[ ! -f /etc/zsh/zshenv ]] || ! grep -q 'ZDOTDIR' /etc/zsh/zshenv; then
  sudo mkdir -p /etc/zsh
  # shellcheck disable=SC2016  # literal $HOME is intended, expanded at login
  echo 'export ZDOTDIR=$HOME/.config/zsh' | sudo tee -a /etc/zsh/zshenv >/dev/null
fi
sudo chsh -s /usr/bin/zsh "$USER"
ok "shell → zsh"

# ─────────────────────────────────────────────────────────────
printf "\n"
printf "  %s%s%s\n" "$GREEN" "╭────────────────────────────────────────────────────╮" "$R"
printf "  %s│%s  %s✔%s %sUmbralia installed%s                              %s│%s\n" "$GREEN" "$R" "$GREEN" "$R" "$B" "$R" "$GREEN" "$R"
printf "  %s%s%s\n" "$GREEN" "╰────────────────────────────────────────────────────╯" "$R"
printf "\n  ${GRAY}%-9s${R} %s\n" "backups" "$BACKUP_DIR"
printf "\n  Press %sEnter%s to reboot now, or %sCtrl+C%s to reboot later… " "$B" "$R" "$B" "$R"
read -r
sudo reboot