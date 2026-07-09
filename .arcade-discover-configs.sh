#!/usr/bin/env bash
set -u

USER_HOME=$(getent passwd daniel | cut -d: -f6)

echo ---USER_HOME---
printf 'HOME=%s\n' "$USER_HOME"

echo ---KNOWN_CONFIG_DIRS---
paths=(
  "$USER_HOME/.emulationstation"
  "$USER_HOME/.config/ES-DE"
  "$USER_HOME/.config/retroarch"
  "$USER_HOME/.var/app/org.libretro.RetroArch/config/retroarch"
  "$USER_HOME/.config/Cemu"
  "$USER_HOME/.local/share/Cemu"
  "$USER_HOME/.config/PCSX2"
  "$USER_HOME/.config/PCSX2/inis"
  "$USER_HOME/.var/app/net.pcsx2.PCSX2/config/PCSX2"
  "$USER_HOME/.local/share/PCSX2"
  "$USER_HOME/.config/autostart"
  "$USER_HOME/.xinitrc"
  "$USER_HOME/.xsession"
  "$USER_HOME/.profile"
  "$USER_HOME/.bashrc"
  "$USER_HOME/.config/systemd/user"
)

for p in "${paths[@]}"; do
  if [ -e "$p" ]; then
    echo "FOUND $p"
    du -sh "$p" 2>/dev/null || true
    if [ -d "$p" ]; then
      find "$p" -maxdepth 3 -type f | sed 's#^#FILE #' | head -n 120
    fi
  fi
done

echo ---SYSTEM_CONFIGS---
sys_paths=(
  /etc/samba/smb.conf
  /etc/fstab
  /etc/systemd/system
  /usr/local/bin
  /usr/local/sbin
  /etc/cron.d
  /etc/crontab
  /var/spool/cron/crontabs/daniel
  /etc/lightdm
  /etc/sddm.conf
  /etc/sddm.conf.d
  /etc/greetd
  /etc/default/grub
  /etc/X11/xorg.conf
  /etc/X11/xorg.conf.d
)

for p in "${sys_paths[@]}"; do
  [ -e "$p" ] && echo "FOUND $p" && ls -ld "$p"
done

echo ---ENABLED_SYSTEMD---
systemctl list-unit-files --state=enabled --no-pager

echo ---USER_SYSTEMD---
XDG_RUNTIME_DIR=/run/user/$(id -u daniel) systemctl --user list-unit-files --state=enabled --no-pager 2>/dev/null || true

echo ---CRONS_DANIEL---
crontab -l 2>/dev/null || true