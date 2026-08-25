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
copy_selected_files "$USER_HOME/.config/wireplumber"
copy_selected_files "$USER_HOME/.config/esbgm"

# WirePlumber's persistent state (default sink/source choice + per-device
# volume, e.g. the USB audio output's remembered volume) -- extensionless
# files, not covered by copy_selected_files's extension filter.
copy_path "$USER_HOME/.local/state/wireplumber"

# Custom ES-DE system logo/name images for the "biginstinct" (Killer
# Instinct) custom system: not covered by copy_selected_files, whose
# extension filter deliberately excludes .webp/.svg to avoid bulk-copying
# the entire bundled aura-es-de theme's own stock assets.
copy_path "$USER_HOME/.emulationstation/ES-DE/themes/aura-es-de/_inc/controllers/biginstinct.webp"
copy_path "$USER_HOME/.emulationstation/ES-DE/themes/aura-es-de/_inc/controllers/biginstinct.svg"
copy_path "$USER_HOME/.emulationstation/ES-DE/themes/aura-es-de/_inc/system-logo/biginstinct.webp"
copy_path "$USER_HOME/.emulationstation/ES-DE/themes/aura-es-de/_inc/system-logo/biginstinct.svg"

# Login/frontend shell configuration.
copy_path "$USER_HOME/.xinitrc"
copy_path "$USER_HOME/.xsession"
copy_path "$USER_HOME/.profile"
copy_path "$USER_HOME/.bashrc"
copy_path "$USER_HOME/.bash_profile"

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

# getty autologin override (tty1 auto-login into "daniel", triggers startx via .bash_profile).
if [ -d /etc/systemd/system/getty@tty1.service.d ]; then
  mkdir -p "$BACKUP_ROOT/files/etc/systemd/system/getty@tty1.service.d"
  cp -a /etc/systemd/system/getty@tty1.service.d/. "$BACKUP_ROOT/files/etc/systemd/system/getty@tty1.service.d/" 2>/dev/null || true
fi

# es-bgm pip package: back up the whole installed package so the local
# mixer.init(buffer=4096) patch (audio xrun fix) travels with the backup.
BGM_PKG_DIR=$(python3 -c "import bgm, os; print(os.path.dirname(bgm.__file__))" 2>/dev/null || true)
if [ -n "$BGM_PKG_DIR" ] && [ -d "$BGM_PKG_DIR" ]; then
  rel="${BGM_PKG_DIR#/}"
  mkdir -p "$BACKUP_ROOT/files/$(dirname "$rel")"
  cp -a "$BGM_PKG_DIR" "$BACKUP_ROOT/files/$rel"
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
apt-mark showmanual | sort > "$BACKUP_ROOT/command-output/apt-manual-packages.txt" 2>&1 || true
pip list --user --format=freeze > "$BACKUP_ROOT/command-output/pip-list-daniel.txt" 2>&1 || true
groups "$USER_NAME" > "$BACKUP_ROOT/command-output/groups-daniel.txt" 2>&1 || true
cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor > "$BACKUP_ROOT/command-output/cpu-governor.txt" 2>&1 || true
bluetoothctl devices Paired > "$BACKUP_ROOT/command-output/bluetooth-paired.txt" 2>&1 || true
for mac in $(bluetoothctl devices Paired 2>/dev/null | awk '{print $2}'); do
  bluetoothctl info "$mac" >> "$BACKUP_ROOT/command-output/bluetooth-paired.txt" 2>&1 || true
done
lsusb > "$BACKUP_ROOT/command-output/lsusb.txt" 2>&1 || true

# Redact credentials that live inside otherwise-useful config files.
# ES-DE stores the ScreenScraper account (used for scraping metadata) in
# plaintext in es_settings.xml; RetroArch has several password/token fields
# that are normally empty but must never be shipped if the user ever fills
# them in. Blank the values in the *backup copy* only -- never touch the
# live files on the machine.
find "$BACKUP_ROOT/files" -type f -iname 'es_settings.xml' -print0 | while IFS= read -r -d '' f; do
  sed -i -E 's/(name="ScraperUsernameScreenScraper" value=")[^"]*(")/\1\2/; s/(name="ScraperPasswordScreenScraper" value=")[^"]*(")/\1\2/' "$f"
done
find "$BACKUP_ROOT/files" -type f -iname 'retroarch.cfg' -print0 | while IFS= read -r -d '' f; do
  sed -i -E 's/^(cheevos_password = ")[^"]*(")/\1\2/; s/^(cheevos_token = ")[^"]*(")/\1\2/; s/^(kiosk_mode_password = ")[^"]*(")/\1\2/; s/^(netplay_password = ")[^"]*(")/\1\2/; s/^(netplay_spectate_password = ")[^"]*(")/\1\2/; s/^(webdav_password = ")[^"]*(")/\1\2/; s/^(content_show_settings_password = ")[^"]*(")/\1\2/' "$f"
done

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
- home/daniel/.config/wireplumber (audio xrun/suspend fixes)
- home/daniel/.local/lib/python3.*/site-packages/bgm (es-bgm pip package, includes local patch)
- home/daniel/.emulationstation/ES-DE/themes/aura-es-de/_inc/{controllers,system-logo}/biginstinct.*
  (custom system logo/name images for Killer Instinct, not covered by the emulationstation sweep)
- etc/samba/smb.conf
- etc/fstab
- etc/systemd/system (includes cpu-performance.service and getty@tty1.service.d autologin override)
- etc/cron.d and crontab snapshots
- usr/local/bin and usr/local/sbin
- login/frontend dotfiles under home/daniel (.bash_profile triggers startx on tty1)

See command-output/ for package lists (dpkg, apt-manual, pip), CPU governor,
bluetooth paired devices, and lsusb — useful as a rebuild reference even
though they aren't restored automatically.

See manifests/files.txt for the exact file list.
README

tar -C "$USER_HOME" -czf "$ARCHIVE" "$(basename "$BACKUP_ROOT")"
rm -rf "$BACKUP_ROOT"

echo "$ARCHIVE"