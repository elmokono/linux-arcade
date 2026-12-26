#!/bin/bash
# clone-to-arcade2.sh — convierte un Debian 13 recién instalado en una copia del ARCADE.
#
# Se corre EN LA MÁQUINA NUEVA (arcade2), como el usuario `daniel` (no root; pide sudo cuando hace
# falta), y TIRA todo desde el arcade original por SSH/rsync sobre la red local.
#
# Requisitos previos en arcade2 (ver REBUILD.md §12):
#   - Debian 13 netinst amd64, usuario `daniel`, hostname `ARCADE2`, task "SSH server".
#   - `sudo` configurado para daniel (si dejaste la contraseña de root vacía en el instalador ya lo está).
#   - Ambas máquinas en la misma red.
#
# Uso:
#   ./clone-to-arcade2.sh [paso ...]
#   Sin argumentos corre todos los pasos en orden. Pasos disponibles:
#     keys      genera clave SSH y la autoriza en el arcade (pide la contraseña del arcade 1 vez)
#     apt       repos + i386 + todos los paquetes manuales del arcade
#     extras    flatpak Heroic, cores libretro, Skyscraper, wrapper de ES-DE
#     etc       fstab (HDD + bind mounts), autologin, udev, servicios, samba, grupos
#     home      rsync de /home/daniel (~85 GB, la parte lenta; se puede re-correr, retoma)
#     finalize  habilita servicios, deshabilita display managers, chequeos finales
#
# Todo es re-ejecutable: si algo se corta, volver a correr el mismo paso.
# Variables: SRC=daniel@arcade (o la IP, ej. SRC=daniel@192.168.0.195)

set -euo pipefail

SRC="${SRC:-daniel@arcade}"
ME="$(id -un)"
SSH="ssh -o StrictHostKeyChecking=accept-new"
RSYNC_SSH="$SSH -T -c aes128-gcm@openssh.com -o Compression=no"

log()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m!!  %s\033[0m\n' "$*"; }
die()  { printf '\033[1;31mXX  %s\033[0m\n' "$*"; exit 1; }

[ "$ME" = "daniel" ] || die "Correr como el usuario daniel (no root)."
[ "$(hostname)" != "ARCADE" ] || die "Esto se corre en arcade2, no en el arcade original."

# Trae un archivo del arcade y lo instala con sudo en la misma ruta.
pull_file() {
    local path="$1" mode="${2:-644}" tmp
    tmp="$(mktemp)"
    $SSH "$SRC" "cat '$path'" > "$tmp"
    sudo install -D -m "$mode" "$tmp" "$path"
    rm -f "$tmp"
    echo "  ✔ $path"
}

step_keys() {
    log "Clave SSH arcade2 → arcade"
    [ -f ~/.ssh/id_ed25519 ] || ssh-keygen -t ed25519 -N "" -f ~/.ssh/id_ed25519 -C "daniel@ARCADE2"
    if $SSH -o BatchMode=yes "$SRC" true 2>/dev/null; then
        echo "  ✔ ya entra sin contraseña"
    else
        ssh-copy-id -o StrictHostKeyChecking=accept-new "$SRC"
    fi
    $SSH -o BatchMode=yes "$SRC" 'echo "  ✔ conectado a $(hostname)"'
    # Tu PC (Windows) también tiene que poder entrar a arcade2 igual que al arcade
    $SSH "$SRC" 'cat ~/.ssh/authorized_keys' >> ~/.ssh/authorized_keys
    sort -u -o ~/.ssh/authorized_keys ~/.ssh/authorized_keys
    chmod 600 ~/.ssh/authorized_keys

    log "rsync en ambas máquinas"
    command -v rsync >/dev/null || sudo apt-get install -y rsync
    if ! $SSH "$SRC" 'command -v rsync' >/dev/null; then
        echo "  el arcade no tiene rsync — instalando (pide la contraseña de sudo del ARCADE)"
        $SSH -t "$SRC" 'sudo apt-get install -y rsync'
    fi
    echo "  ✔ rsync OK"
}

step_apt() {
    log "Repositorios APT (contrib/non-free) + i386"
    pull_file /etc/apt/sources.list
    # El instalador de trixie puede dejar las fuentes en formato deb822; evitar duplicados.
    if [ -f /etc/apt/sources.list.d/debian.sources ]; then
        sudo mv /etc/apt/sources.list.d/debian.sources /etc/apt/sources.list.d/debian.sources.disabled
    fi
    sudo dpkg --add-architecture i386
    sudo apt-get update

    log "Paquetes manuales del arcade"
    # sunshine y nomachine son .deb sueltos (no vienen de Debian) — van aparte, ver abajo.
    $SSH "$SRC" 'apt-mark showmanual' | grep -vxE 'sunshine|nomachine' > /tmp/arcade-pkgs.txt
    echo "  $(wc -l < /tmp/arcade-pkgs.txt) paquetes"
    # steam pide aceptar licencia interactivamente
    echo steam steam/question select "I AGREE" | sudo debconf-set-selections
    echo steam steam/license note '' | sudo debconf-set-selections
    # Instalar en un solo apt; si alguno no existe, reintentar de a uno para no frenar todo.
    if ! xargs -a /tmp/arcade-pkgs.txt sudo DEBIAN_FRONTEND=noninteractive apt-get install -y; then
        warn "Falló la instalación en bloque, reintentando paquete por paquete"
        while read -r p; do
            sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$p" >/dev/null 2>&1 \
                || warn "no se pudo instalar: $p"
        done < /tmp/arcade-pkgs.txt
    fi

    log "Paquetes .deb fuera de Debian (opcionales, deshabilitados en el arcade)"
    shopt -s nullglob
    local debs=(~/debs/*.deb)
    if [ ${#debs[@]} -gt 0 ]; then
        sudo apt-get install -y "${debs[@]}"
    else
        warn "sunshine / nomachine NO instalados. Si los querés: bajar los .deb a ~/debs/ y re-correr 'apt'."
        warn "  sunshine: https://github.com/LizardByte/Sunshine/releases (debian-trixie-amd64.deb)"
        warn "  nomachine: https://www.nomachine.com/download"
    fi
}

step_extras() {
    log "Flatpak: Heroic Games Launcher"
    sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    sudo flatpak install -y --noninteractive flathub com.heroicgameslauncher.hgl

    log "Cores libretro (bajados a mano del buildbot, no vienen de apt) — ~1.6 GB"
    # Se baja como daniel (la clave SSH es de daniel, no de root) y después se copia con sudo.
    mkdir -p ~/.cache/libretro-staging
    rsync -a --info=progress2 -e "$RSYNC_SSH" \
        "$SRC:/usr/lib/x86_64-linux-gnu/libretro/" ~/.cache/libretro-staging/
    sudo rsync -a --chown=root:root ~/.cache/libretro-staging/ /usr/lib/x86_64-linux-gnu/libretro/
    rm -rf ~/.cache/libretro-staging

    log "/usr/local/bin (Skyscraper, wrapper de ES-DE, symlink de Cemu)"
    pull_file /usr/local/bin/Skyscraper 755
    pull_file /usr/local/bin/emulationstation 755
    sudo ln -sfn /home/daniel/emulators/cemu/Cemu_2.6/Cemu /usr/local/bin/cemu
    echo "  ✔ /usr/local/bin/cemu"
}

step_etc() {
    log "Grupos del usuario"
    sudo usermod -aG cdrom,floppy,sudo,audio,dip,video,plugdev,users,input,render,netdev,scanner,bluetooth,lpadmin daniel

    log "fstab: HDD de ROMs + bind mounts de ~/roms2"
    # NO se copia el fstab entero: las líneas de / , /boot/efi y swap tienen UUIDs propios de cada
    # máquina. Solo se agregan las líneas del HDD (mismo disco físico → mismo UUID) y los binds.
    # `nofail` + timeout para que arcade2 arranque igual aunque el HDD todavía no esté conectado.
    if ! grep -q '/mnt/hdd ' /etc/fstab; then
        sudo tee -a /etc/fstab >/dev/null <<'EOF'

#hdd (disco de ROMs, movido desde el arcade original)
UUID=833c22e5-5fe7-4bb8-be90-ee1faa9302b4 /mnt/hdd ext4 defaults,nofail,x-systemd.device-timeout=10s 0 2

#roms (viven en el disco del sistema, se ven dentro de /mnt/hdd/roms)
/home/daniel/roms2/fbneo /mnt/hdd/roms/fbneo none bind,nofail,x-systemd.requires-mounts-for=/mnt/hdd 0 0
/home/daniel/roms2/x68000 /mnt/hdd/roms/x68000 none bind,nofail,x-systemd.requires-mounts-for=/mnt/hdd 0 0
EOF
        echo "  ✔ líneas agregadas"
    else
        echo "  ✔ ya estaba"
    fi
    sudo mkdir -p /mnt/hdd
    sudo systemctl daemon-reload

    log "Autologin tty1, udev, servicios, samba"
    pull_file /etc/systemd/system/getty@tty1.service.d/autologin.conf
    pull_file /etc/udev/rules.d/99-arcade-controllers.rules
    pull_file /etc/systemd/system/cpu-performance.service
    pull_file /etc/systemd/system/x11vnc.service
    pull_file /etc/systemd/system/sunshine.service
    pull_file /etc/samba/smb.conf
    sudo udevadm control --reload-rules
    sudo systemctl daemon-reload
    warn "La regla udev identifica jugador 1/2 por PUERTO USB (KERNELS==\"1-3\" / \"1-4\")."
    warn "En otra placa los puertos cambian: ver REBUILD.md §12 para ajustarla."
}

step_home() {
    log "rsync de /home/daniel desde $SRC (la parte larga — se puede cortar y re-correr)"
    $SSH "$SRC" 'pgrep -x es-de >/dev/null && echo "  (ES-DE está corriendo en el arcade — no pasa nada, solo puede quedar algún log a medias)"' || true
    # Excluidos: caches regenerables, backups viejos, AppImages viejos, carpetas sin uso,
    # identidad SSH propia de cada máquina, y archivos de sesión X.
    rsync -aHAX --info=progress2 --partial --numeric-ids -e "$RSYNC_SSH" \
        --exclude='/.cache/' \
        --exclude='/.ssh/' \
        --exclude='/.gvfs/' \
        --exclude='/.dbus/' \
        --exclude='/.Xauthority' \
        --exclude='/.xsession-errors*' \
        --exclude='/.x11vnc.log.*' \
        --exclude='/.bash_history' \
        --exclude='/.ollama/' \
        --exclude='/arcade_backup_*.tar.gz' \
        --exclude='/arcade-config-backup-*.tar.gz' \
        --exclude='/backup_arcade/' \
        --exclude='/no_usado/' \
        --exclude='/ES-DE/' \
        --exclude='/Applications/*.OLD' \
        --exclude='/.steam/debian-installation/steamapps/shadercache/' \
        --exclude='/.local/share/Trash/' \
        "$SRC:/home/daniel/" /home/daniel/
    # known_hosts del arcade sí sirve (mismas máquinas de la red), sin pisar el propio
    $SSH "$SRC" 'cat ~/.ssh/known_hosts 2>/dev/null' >> ~/.ssh/known_hosts || true
    sort -u -o ~/.ssh/known_hosts ~/.ssh/known_hosts
}

step_finalize() {
    log "Servicios"
    sudo systemctl disable gdm3 lightdm 2>/dev/null || true
    sudo systemctl enable cpu-performance.service x11vnc.service smbd nmbd ssh
    # sunshine / nxserver / ollama: deshabilitados en el arcade, igual acá.

    log "Wine: no mostrar diálogo de crash (ya viene en ~/.wine copiado, se reaplica por las dudas)"
    WINEPREFIX=/home/daniel/.wine timeout 60 wine reg add 'HKEY_CURRENT_USER\Software\Wine\WineDbg' \
        /v ShowCrashDialog /t REG_DWORD /d 0 /f >/dev/null 2>&1 || warn "no se pudo (correr de nuevo con sesión X)"

    log "es-bgm: parche de buffer (ya viene copiado en ~/.local, se verifica)"
    local pkg
    pkg="$(python3 -c 'import bgm, os; print(os.path.dirname(bgm.__file__))' 2>/dev/null || true)"
    if [ -n "$pkg" ] && grep -q 'mixer.init(buffer=4096)' "$pkg/music_player.py"; then
        echo "  ✔ parcheado"
    elif [ -n "$pkg" ]; then
        sed -i 's/mixer.init()/mixer.init(buffer=4096)/' "$pkg/music_player.py" && echo "  ✔ parche aplicado"
    else
        warn "módulo bgm no encontrado — pip install --user es-bgm==1.2.2 y re-correr 'finalize'"
    fi

    log "Chequeos"
    mountpoint -q /mnt/hdd && echo "  ✔ /mnt/hdd montado" \
        || warn "/mnt/hdd NO montado (¿HDD todavía no conectado?) — conectarlo y: sudo mount -a"
    [ -x ~/Applications/ES-DE_x64.AppImage ] && echo "  ✔ ES-DE presente" || warn "falta ES-DE AppImage"
    [ -x /usr/local/bin/emulationstation ]   && echo "  ✔ wrapper emulationstation" || warn "falta wrapper"
    echo
    echo "Pendientes manuales (REBUILD.md §12):"
    echo "  - sudo smbpasswd -a daniel"
    echo "  - Ajustar 99-arcade-controllers.rules a los puertos USB de esta placa"
    echo "  - Volumen: wpctl status / wpctl set-volume <id> 0.60"
    echo "  - Re-emparejar controles Bluetooth"
    echo "  - Reiniciar: tiene que llegar solo a ES-DE"
}

ALL=(keys apt extras etc home finalize)
STEPS=("$@")
[ ${#STEPS[@]} -gt 0 ] || STEPS=("${ALL[@]}")
for s in "${STEPS[@]}"; do
    case "$s" in
        keys|apt|extras|etc|home|finalize) "step_$s" ;;
        *) die "Paso desconocido: $s (válidos: ${ALL[*]})" ;;
    esac
done
log "Listo: ${STEPS[*]}"
