#!/usr/bin/env bash
set -euo pipefail

TS=$(date +%Y%m%d-%H%M%S)
USER_NAME=daniel
USER_HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
BACKUP_ROOT="$USER_HOME/arcade-config-backup-$TS"
ARCHIVE="$USER_HOME/arcade-config-backup-$TS.tar.gz"

mkdir -p "$BACKUP_ROOT/files" "$BACKUP_ROOT/manifests" "$BACKUP_ROOT/command-output"

copy_path() {
  local src="$1"
  [ -e "$src" ] || return 0
  local rel="${src#/}"
  mkdir -p "$BACKUP_ROOT/files/$(dirname "$rel")"
  cp -a "$src" "$BACKUP_ROOT/files/$rel"
}

copy_selected_files() {
  local base="$1"
  [ -d "$base" ] || return 0
  local rel
  find "$base" -type f \
    \( \
      -iname '*.cfg' -o -iname '*.conf' -o -iname '*.config' -o \
      -iname '*.ini' -o -iname '*.xml' -o -iname '*.json' -o \
      -iname '*.yml' -o -iname '*.yaml' -o -iname '*.toml' -o \
      -iname '*.desktop' -o -iname '*.service' -o -iname '*.timer' -o \
      -iname '*.socket' -o -iname '*.sh' -o -iname '*.py' -o \
      -iname '*.txt' -o -iname '*.bak' \
    \) \
    ! -path '*/logs/*' \
    ! -path '*/log/*' \
    ! -path '*/cache/*' \
    ! -path '*/Cache/*' \
    ! -path '*/screenshots/*' \
    ! -path '*/snaps/*' \
    ! -path '*/sstates/*' \
    ! -path '*/states/*' \
    ! -path '*/saves/*' \
    ! -path '*/save/*' \
    ! -path '*/memcards/*' \
    ! -path '*/roms/*' \
    ! -path '*/downloadedGraphicPacks/*' \
    ! -iname '*cache*' \
    ! -iname '*log*' \
    -print0 | while IFS= read -r -d '' file; do
      rel="${file#/}"
      mkdir -p "$BACKUP_ROOT/files/$(dirname "$rel")"
      cp -a "$file" "$BACKUP_ROOT/files/$rel"
    done
}

# User/application configuration.
copy_selected_files "$USER_HOME/.emulationstation"
copy_selected_files "$USER_HOME/.config/ES-DE"
copy_selected_files "$USER_HOME/.config/retroarch"
copy_selected_files "$USER_HOME/.var/app/org.libretro.RetroArch/config/retroarch"
copy_selected_files "$USER_HOME/.config/Cemu"
copy_selected_files "$USER_HOME/.local/share/Cemu"
copy_selected_files "$USER_HOME/.config/PCSX2"
copy_selected_files "$USER_HOME/.var/app/net.pcsx2.PCSX2/config/PCSX2"
copy_selected_files "$USER_HOME/.local/share/PCSX2"
copy_selected_files "$USER_HOME/.config/autostart"
copy_selected_files "$USER_HOME/.config/systemd/user"

# Login/frontend shell configuration.
copy_path "$USER_HOME/.xinitrc"
copy_path "$USER_HOME/.xsession"
copy_path "$USER_HOME/.profile"
copy_path "$USER_HOME/.bashrc"

# System/server configuration. sudo -n assumes passwordless sudo where needed; otherwise readable files are still copied.
for src in \
  /etc/samba/smb.conf \
  /etc/fstab \
  /etc/crontab \
  /etc/default/grub \
  /etc/lightdm \
  /etc/sddm.conf \
  /etc/sddm.conf.d \
  /etc/greetd \
  /etc/X11/xorg.conf \
  /etc/X11/xorg.conf.d \
  /etc/cron.d \
  /usr/local/bin \
  /usr/local/sbin
do
  if [ -e "$src" ]; then
    rel="${src#/}"
    mkdir -p "$BACKUP_ROOT/files/$(dirname "$rel")"
    cp -a "$src" "$BACKUP_ROOT/files/$rel" 2>/dev/null || sudo -n cp -a "$src" "$BACKUP_ROOT/files/$rel" 2>/dev/null || true
  fi
done

# Custom systemd units: full /etc/systemd/system is usually small and captures overrides, wants, and custom daemons.
if [ -d /etc/systemd/system ]; then
  mkdir -p "$BACKUP_ROOT/files/etc/systemd"
  cp -a /etc/systemd/system "$BACKUP_ROOT/files/etc/systemd/" 2>/dev/null || sudo -n cp -a /etc/systemd/system "$BACKUP_ROOT/files/etc/systemd/" 2>/dev/null || true
fi

# Crontab for daniel.
crontab -l > "$BACKUP_ROOT/files/home/daniel/crontab-daniel.txt" 2>/dev/null || true

# Manifests and command outputs for rebuild documentation.
hostnamectl > "$BACKUP_ROOT/command-output/hostnamectl.txt" 2>&1 || true
uname -a > "$BACKUP_ROOT/command-output/uname.txt" 2>&1 || true
lsblk -f > "$BACKUP_ROOT/command-output/lsblk-f.txt" 2>&1 || true
df -hT > "$BACKUP_ROOT/command-output/df-hT.txt" 2>&1 || true
mount > "$BACKUP_ROOT/command-output/mount.txt" 2>&1 || true
systemctl list-unit-files --state=enabled --no-pager > "$BACKUP_ROOT/command-output/systemd-enabled-system.txt" 2>&1 || true
XDG_RUNTIME_DIR=/run/user/$(id -u "$USER_NAME") systemctl --user list-unit-files --state=enabled --no-pager > "$BACKUP_ROOT/command-output/systemd-enabled-user.txt" 2>&1 || true
dpkg-query -W -f='${binary:Package}\t${Version}\n' > "$BACKUP_ROOT/command-output/dpkg-packages.txt" 2>&1 || true

find "$BACKUP_ROOT/files" -type f -printf '%P\n' | sort > "$BACKUP_ROOT/manifests/files.txt"
du -ah "$BACKUP_ROOT/files" | sort -h > "$BACKUP_ROOT/manifests/sizes.txt"

cat > "$BACKUP_ROOT/README.txt" <<README
ARCADE configuration backup
Created: $TS
Host: $(hostname)

Intent:
- Backup custom configuration needed to recreate the arcade server.
- Excludes ROMs, media, screenshots, caches, logs, savestates, memory cards, and save data where practical.

Important roots inside files/:
- home/daniel/.emulationstation
- home/daniel/.config/retroarch
- home/daniel/.config/Cemu
- home/daniel/.local/share/Cemu selected config files only
- home/daniel/.config/PCSX2 selected config files only
- etc/samba/smb.conf
- etc/fstab
- etc/systemd/system
- etc/cron.d and crontab snapshots
- usr/local/bin and usr/local/sbin
- login/frontend dotfiles under home/daniel

See manifests/files.txt for the exact file list.
README

tar -C "$USER_HOME" -czf "$ARCHIVE" "$(basename "$BACKUP_ROOT")"
rm -rf "$BACKUP_ROOT"

echo "$ARCHIVE"