#!/usr/bin/env bash
set -u

echo ---RUNNING_SERVICES---
systemctl --type=service --state=running --no-pager --no-legend | awk '{print $1}' | sort

echo ---ENABLED_SERVICES---
systemctl list-unit-files --state=enabled --type=service --no-pager --no-legend | awk '{print $1}' | sort

echo ---FAILED_UNITS---
systemctl --failed --no-pager

echo ---USER_RUNNING_SERVICES---
XDG_RUNTIME_DIR=/run/user/$(id -u daniel) systemctl --user --type=service --state=running --no-pager --no-legend 2>/dev/null | awk '{print $1}' | sort || true

echo ---USER_ENABLED_SERVICES---
XDG_RUNTIME_DIR=/run/user/$(id -u daniel) systemctl --user list-unit-files --state=enabled --type=service --no-pager --no-legend 2>/dev/null | awk '{print $1}' | sort || true

echo ---PROCESS_TREE_DANIEL---
ps -u daniel -o pid,ppid,comm,%cpu,%mem,rss,args --sort=-rss | head -n 80

echo ---PROCESS_TREE_ROOT_SERVICES---
ps -eo pid,ppid,user,comm,%cpu,%mem,rss,args --sort=-rss | head -n 80

echo ---LARGEST_DESKTOPISH_PACKAGES---
dpkg-query -W -f='${binary:Package}\t${Installed-Size}\n' 2>/dev/null \
  | egrep '^(gnome|libreoffice|evolution|tracker|localsearch|cups|cups-|blueman|bluez|avahi|modemmanager|ollama|samba|winbind|x11vnc|pipewire|wireplumber|ibus|xdg-desktop-portal|fwupd|packagekit|flatpak|snapd|brltty|speech-dispatcher|orca|rygel|malcontent|colord|geoclue|bolt|power-profiles-daemon|switcheroo-control|upower|udisks2)' \
  | sort -k2 -nr \
  | head -n 100 || true

echo ---INSTALLED_BIG_PACKAGES_TOP80---
dpkg-query -W -f='${binary:Package}\t${Installed-Size}\n' 2>/dev/null | sort -k2 -nr | head -n 80 || true

echo ---LISTENING_PORTS---
ss -tulpn 2>/dev/null || true

echo ---AUTOSTART_FILES---
find /home/daniel/.config/autostart /etc/xdg/autostart -maxdepth 1 -type f -name '*.desktop' -print 2>/dev/null | sort

echo ---CUSTOM_SYSTEM_UNITS---
find /etc/systemd/system -maxdepth 2 \( -name '*.service' -o -name '*.timer' -o -name '*.socket' \) -type f -printf '%p\n' 2>/dev/null | sort

echo ---CUSTOM_USER_UNITS---
find /home/daniel/.config/systemd/user -maxdepth 2 \( -name '*.service' -o -name '*.timer' -o -name '*.socket' \) -type f -printf '%p\n' 2>/dev/null | sort

echo ---BOOT_BLAME_TOP40---
systemd-analyze blame --no-pager 2>/dev/null | head -n 40 || true