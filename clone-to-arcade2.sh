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
#     match     purga el escritorio GNOME extra, servicios/archivos de /etc, plymouth, xpadneo,
#               sunshine/nomachine — lo que dejó distinto la comparación arcade vs arcade2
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

no_sleep() {
    # Kiosko: nunca suspender. Sin esto, al instalar GNOME arranca gdm3 y su greeter suspende la
    # máquina a los ~20 min sin uso — cortó el wifi en medio de la instalación de paquetes.
    sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target >/dev/null
    sudo install -d /etc/systemd/logind.conf.d
    printf '[Login]\nHandleSuspendKey=ignore\nHandleHibernateKey=ignore\nHandleLidSwitch=ignore\nHandleLidSwitchExternalPower=ignore\nIdleAction=ignore\n' \
        | sudo tee /etc/systemd/logind.conf.d/90-arcade-no-sleep.conf >/dev/null
    sudo systemctl stop gdm3 lightdm 2>/dev/null || true
    sudo systemctl disable gdm3 lightdm 2>/dev/null || true
    # Kiosko sin escritorio: arranca en consola (tty1 autologin → startx → openbox + ES-DE), igual que el arcade.
    sudo systemctl set-default multi-user.target >/dev/null
}

step_apt() {
    no_sleep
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
    # linux-image/headers-<versión>: atados a un kernel puntual que puede ya no estar en el repo
    # (el metapaquete linux-image-amd64 / linux-headers-amd64 sí se instala y trae el actual).
    $SSH "$SRC" 'apt-mark showmanual' \
        | grep -vxE 'sunshine|nomachine|linux-(image|headers)-[0-9].*' > /tmp/arcade-pkgs.txt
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

    # El arcade original es Intel (N95). Si la máquina nueva tiene GPU AMD, sumar sus drivers
    # (los de Intel que vienen en la lista no molestan, simplemente no se usan).
    if lspci | grep -qiE 'VGA.*(AMD|ATI)'; then
        log "GPU AMD detectada — firmware + drivers Mesa/VA-API/Vulkan de AMD"
        sudo DEBIAN_FRONTEND=noninteractive apt-get install -y firmware-amd-graphics \
            xserver-xorg-video-amdgpu mesa-va-drivers mesa-vdpau-drivers mesa-vulkan-drivers \
            mesa-vulkan-drivers:i386 libgl1-mesa-dri:i386 mesa-va-drivers:i386 \
            amd64-microcode radeontop vainfo vulkan-tools
    fi

    # Wifi Realtek rtw88 (RTL8822CE/8821CE): sin ahorro de energía ni ASPM — causas clásicas de
    # cortes y lentitud con estas placas. Toma efecto en el próximo reinicio.
    if lspci | grep -qiE 'Network controller.*Realtek'; then
        log "Wifi Realtek: sin powersave ni ASPM (efectivo al reiniciar)"
        printf '[connection]\nwifi.powersave = 2\n' \
            | sudo tee /etc/NetworkManager/conf.d/90-arcade-wifi-powersave-off.conf >/dev/null
        printf 'options rtw88_pci disable_aspm=y\noptions rtw88_core disable_lps_deep=y\n' \
            | sudo tee /etc/modprobe.d/90-arcade-rtw88.conf >/dev/null
    fi
    no_sleep   # gdm3 recién instalado arranca solo: volver a apagarlo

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
UUID=833c22e5-5fe7-4bb8-be90-ee1faa9302b4 /mnt/hdd ext4 defaults,nofail,x-systemd.device-timeout=30s 0 2

#roms (viven en el disco del sistema, se ven dentro de /mnt/hdd/roms)
#  COMENTADAS hasta conectar el HDD — activarlas con ~/activar-hdd.sh
#BIND /home/daniel/roms2/fbneo /mnt/hdd/roms/fbneo none bind,nofail,x-systemd.requires-mounts-for=/mnt/hdd 0 0
#BIND /home/daniel/roms2/x68000 /mnt/hdd/roms/x68000 none bind,nofail,x-systemd.requires-mounts-for=/mnt/hdd 0 0
EOF
        echo "  ✔ líneas agregadas (binds de roms2 comentados hasta conectar el HDD)"
    else
        echo "  ✔ ya estaba"
    fi
    sudo mkdir -p /mnt/hdd

    cat > /home/daniel/activar-hdd.sh <<'EOF'
#!/bin/bash
# Correr UNA VEZ después de conectar el HDD de ROMs a esta máquina.
set -e
sudo mount -a
mountpoint -q /mnt/hdd || { echo "El HDD no está montado en /mnt/hdd (¿conectado? ver lsblk -f)"; exit 1; }
sudo sed -i 's|^#BIND ||' /etc/fstab
sudo systemctl daemon-reload
sudo mount -a
findmnt /mnt/hdd/roms/fbneo  >/dev/null && echo "✔ fbneo"  || echo "✗ fbneo no montó"
findmnt /mnt/hdd/roms/x68000 >/dev/null && echo "✔ x68000" || echo "✗ x68000 no montó"

# Si el HDD está por USB (adaptador USB-SATA): desactivar el autosuspend USB de ESE adaptador,
# si no el kernel lo duerme y aparecen pausas al leer ROMs después de un rato sin uso.
DISK=$(lsblk -no PKNAME "$(findmnt -no SOURCE /mnt/hdd)")
if [ "$(lsblk -dno TRAN "/dev/$DISK")" = "usb" ]; then
    # Subir por sysfs desde el disco hasta el dispositivo USB (el primero que tiene idVendor)
    d="/sys$(udevadm info -q path -n "/dev/$DISK")"
    while [ "$d" != /sys ] && [ ! -f "$d/idVendor" ]; do d=$(dirname "$d"); done
    USBDEV="${d#/sys}"
    VID=$(cat "/sys$USBDEV/idVendor"); PID=$(cat "/sys$USBDEV/idProduct")
    echo "ACTION==\"add\", SUBSYSTEM==\"usb\", ATTR{idVendor}==\"$VID\", ATTR{idProduct}==\"$PID\", TEST==\"power/control\", ATTR{power/control}=\"on\"" \
        | sudo tee /etc/udev/rules.d/90-arcade-hdd-usb-no-autosuspend.rules >/dev/null
    echo on | sudo tee "/sys$USBDEV/power/control" >/dev/null
    echo "✔ HDD por USB ($VID:$PID): autosuspend desactivado"
    echo "  driver: $(basename "$(readlink -f "/sys$USBDEV/$(basename "$USBDEV"):1.0/driver")") (uas = modo rápido)"
    echo "  velocidad: $(cat /sys$USBDEV/speed) Mbps (5000 = USB 3.0; 480 = USB 2.0, cambiar de puerto)"
fi
echo "Listo. Reiniciar ES-DE (o la máquina) para que vea las ROMs."
EOF
    chmod +x /home/daniel/activar-hdd.sh
    echo "  ✔ ~/activar-hdd.sh"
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

# Deja el sistema igual al arcade en lo que `apt` + `etc` no cubren. Salió de comparar las dos
# máquinas (servicios, /etc archivo por archivo, paquetes) después del primer clonado real.
step_match() {
    local tmp f V=v0.11-pre-1-ge159faa
    log "Paquetes de escritorio que el arcade NO tiene (GNOME completo, LibreOffice, Evolution...)"
    # El instalador de Debian deja task-gnome-desktop si no se desmarca "Debian desktop environment".
    # Se purga solo lo que el arcade no tiene instalado, sin tocar drivers propios de esta placa.
    tmp="$(mktemp -d)"
    $SSH "$SRC" 'dpkg -l | awk "/^ii/{print \$2}" | sed "s/:amd64//"' | LC_ALL=C sort > "$tmp/src"
    dpkg -l | awk '/^ii/{print $2}' | sed 's/:amd64//' | LC_ALL=C sort > "$tmp/me"
    apt-cache depends --installed --recurse --no-recommends --no-suggests --no-conflicts --no-breaks \
        --no-replaces --no-enhances amd64-microcode firmware-amd-graphics xserver-xorg-video-amdgpu \
        mesa-va-drivers mesa-vdpau-drivers radeontop vainfo vulkan-tools sudo linux-image-amd64 \
        linux-headers-amd64 dkms 2>/dev/null | grep -v '^ ' | sed 's/:amd64//' | LC_ALL=C sort -u > "$tmp/keep"
    LC_ALL=C comm -13 "$tmp/src" "$tmp/me" | LC_ALL=C comm -23 - "$tmp/keep" \
        | grep -vE '^(linux-(image|headers)|.*:i386$)' > "$tmp/purge" || true
    if [ -s "$tmp/purge" ]; then
        # Seguridad: si la purga arrastrara algo que el arcade SÍ tiene, no hacer nada.
        sudo apt-get -s purge $(cat "$tmp/purge") | awk '/^Purg/{print $2}' | sed 's/:amd64//' \
            | LC_ALL=C sort | LC_ALL=C comm -12 - "$tmp/src" > "$tmp/clash"
        if [ -s "$tmp/clash" ]; then
            warn "No purgo: arrastraría paquetes que el arcade tiene: $(tr '\n' ' ' < "$tmp/clash")"
        else
            sudo DEBIAN_FRONTEND=noninteractive apt-get purge -y $(cat "$tmp/purge")
        fi
    else
        echo "  ✔ nada que purgar"
    fi
    rm -rf "$tmp"

    log "Servicios deshabilitados en el arcade → deshabilitados acá"
    for f in cups cups-browsed input-remapper-daemon ModemManager samba-ad-dc winbind blueman-mechanism; do
        sudo systemctl disable --now "$f" 2>/dev/null || true
    done
    sudo rm -f /etc/xdg/autostart/input-remapper-autoload.desktop   # openbox lo correría al iniciar

    log "/etc sueltos que difieren del default de Debian"
    for f in /etc/lightdm/lightdm.conf /etc/X11/default-display-manager /etc/ImageMagick-7/policy.xml \
             /etc/plymouth/plymouthd.conf /etc/modprobe.d/bluetooth.conf /etc/modprobe.d/xpadneo.conf; do
        pull_file "$f"
    done

    log "Pantalla de arranque: plymouth aurorav1 + GRUB silencioso"
    mkdir -p ~/.cache/stage && rsync -a -e "$RSYNC_SSH" "$SRC:/usr/share/plymouth/themes/aurorav1" ~/.cache/stage/
    sudo rsync -a --chown=root:root ~/.cache/stage/aurorav1 /usr/share/plymouth/themes/
    sudo sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT=.*/GRUB_CMDLINE_LINUX_DEFAULT="quiet splash loglevel=0 systemd.show_status=false"/' /etc/default/grub
    sudo plymouth-set-default-theme aurorav1
    sudo update-initramfs -u -k all
    sudo update-grub

    log "xpadneo (driver de mandos Xbox por Bluetooth) vía DKMS para el kernel de esta máquina"
    # En el arcade está compilado solo para 6.12.73: con el kernel actual (.74) NO carga. Acá se
    # compila con linux-headers-amd64 (metapaquete) para que DKMS lo recompile en cada kernel nuevo.
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y linux-headers-amd64 dkms
    rsync -a -e "$RSYNC_SSH" "$SRC:/usr/src/hid-xpadneo-$V" ~/.cache/stage/
    sudo rsync -a --chown=root:root ~/.cache/stage/hid-xpadneo-$V /usr/src/
    sudo dkms status hid-xpadneo/$V 2>/dev/null | grep -q . || sudo dkms add hid-xpadneo/$V
    sudo dkms install hid-xpadneo/$V -k "$(uname -r)" || warn "xpadneo no compiló"

    log "Sunshine + NoMachine (instalados pero deshabilitados, como en el arcade)"
    mkdir -p ~/debs
    [ -f ~/debs/sunshine.deb ] || curl -fsSL -o ~/debs/sunshine.deb \
        https://github.com/LizardByte/Sunshine/releases/download/v2025.924.154138/sunshine-debian-trixie-amd64.deb
    [ -f ~/debs/nomachine.deb ] || rsync -a -e "$RSYNC_SSH" \
        "$SRC:/home/daniel/Downloads/nomachine_9.4.14_1_amd64.deb" ~/debs/nomachine.deb
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y ~/debs/sunshine.deb ~/debs/nomachine.deb
    sudo systemctl disable --now nxserver sunshine 2>/dev/null || true
    rm -rf ~/.cache/stage
}

step_home() {
    log "rsync de /home/daniel desde $SRC (la parte larga — se puede cortar y re-correr)"
    $SSH "$SRC" 'pgrep -x es-de >/dev/null && echo "  (ES-DE está corriendo en el arcade — no pasa nada, solo puede quedar algún log a medias)"' || true
    # Steam: se copia el cliente, login, userdata y compatdata (prefijos de Proton = saves locales),
    # pero NO los juegos (common/ + appmanifest_*.acf, ~30 GB): se reinstalan desde Steam y reusan
    # su compatdata. Sin los .acf, Steam los muestra como "no instalados" en vez de "corruptos".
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
        --exclude='/.steam/debian-installation/steamapps/common/' \
        --exclude='/.steam/debian-installation/steamapps/appmanifest_*.acf' \
        --exclude='/.steam/debian-installation/steamapps/downloading/' \
        --exclude='/.steam/debian-installation/steamapps/temp/' \
        --exclude='/.local/share/Trash/' \
        "$SRC:/home/daniel/" /home/daniel/
    # known_hosts del arcade sí sirve (mismas máquinas de la red), sin pisar el propio
    $SSH "$SRC" 'cat ~/.ssh/known_hosts 2>/dev/null' >> ~/.ssh/known_hosts || true
    sort -u -o ~/.ssh/known_hosts ~/.ssh/known_hosts
}

step_finalize() {
    log "Servicios"
    no_sleep
    sudo systemctl enable cpu-performance.service x11vnc.service smbd nmbd ssh
    # sunshine / nxserver: instalados y deshabilitados (paso match). ollama: no se clona (sin uso).

    log "Wine: no mostrar diálogo de crash (ya viene en ~/.wine copiado, se reaplica por las dudas)"
    WINEPREFIX=/home/daniel/.wine timeout 60 wine reg add 'HKEY_CURRENT_USER\Software\Wine\WineDbg' \
        /v ShowCrashDialog /t REG_DWORD /d 0 /f >/dev/null 2>&1 || warn "no se pudo (correr de nuevo con sesión X)"

    log "es-bgm: parche de buffer (ya viene copiado en ~/.local, se verifica)"
    local pkg
    pkg="$(PYGAME_HIDE_SUPPORT_PROMPT=1 python3 -c 'import bgm, os; print(os.path.dirname(bgm.__file__))' 2>/dev/null | tail -1 || true)"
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

ALL=(keys apt extras etc match home finalize)
STEPS=("$@")
[ ${#STEPS[@]} -gt 0 ] || STEPS=("${ALL[@]}")
for s in "${STEPS[@]}"; do
    case "$s" in
        keys|apt|extras|etc|match|home|finalize) "step_$s" ;;
        *) die "Paso desconocido: $s (válidos: ${ALL[*]})" ;;
    esac
done
log "Listo: ${STEPS[*]}"
