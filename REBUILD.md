# 🔧 Checklist de reconstrucción — ARCADE desde cero

Guía para reconstruir esta máquina partiendo de un Debian recién instalado. Complementa a `README.MD`
(que documenta la arquitectura ROMs → Skyscraper → ES-DE → RetroArch); acá va todo lo que hace falta
para que ese flujo *arranque* en una instalación nueva: paquetes, autologin/kiosko, red, audio, y los
fixes puntuales que se fueron aplicando.

Última actualización: backup `backups/arcade-config-backup-20260727-135931.tar.gz` (ver más abajo).

---

## 0. Antes de empezar: qué disco es cuál

```
sda  → disco del sistema (/, /boot/efi, swap)       ← este es el que se reinstala
sdb  → disco secundario "SHARE"/BATOCERA, montado en /mnt/hdd  ← ROMs, saves, media, backups
```

**Si `sdb` no se toca/formatea, los ROMs y la media del scraper sobreviven a una reinstalación
completa del sistema operativo.** No hace falta restaurar ROMs desde ningún backup salvo que ese
disco se haya perdido/formateado.

---

## 1. Instalar Debian base

- Debian 13 (trixie), `amd64`. Kernel de referencia: `6.12.74+deb13+1-amd64`.
- Particionado del disco del sistema: EFI (vfat) + `/` (ext4) + swap. Ver `/etc/fstab` restaurado
  (sección 3) para los UUIDs exactos si se reusa el mismo disco.
- Usuario: `daniel`, hostname: `ARCADE`.
- Habilitar multiarch antes de instalar `steam:i386`:
  ```bash
  sudo dpkg --add-architecture i386 && sudo apt update
  ```

## 2. Grupos del usuario `daniel`

```bash
sudo usermod -aG cdrom,floppy,sudo,audio,dip,video,plugdev,users,input,render,netdev,scanner,bluetooth,lpadmin daniel
```
(el grupo `ollama` que aparece en el sistema actual es de una instalación de Ollama sin relación con
el arcade — omitilo salvo que también uses eso acá.)

## 3. Paquetes

Lista completa de paquetes marcados como manuales en el sistema actual: **`packages-manual.txt`**
(en este repo, 330 líneas — incluye tanto lo esencial del arcade como el entorno de escritorio
Cinnamon/GNOME que queda de la instalación base "desktop" de Debian).

```bash
sudo apt update
xargs -a packages-manual.txt sudo apt install -y
```

Núcleo específico del arcade dentro de esa lista (por si preferís una instalación mínima sin
Cinnamon/GNOME completo):

| Categoría | Paquetes |
|---|---|
| Emulación | `retroarch`, `retroarch-assets`, `libretro-snes9x` |
| Audio | `pipewire-audio` |
| X11 / kiosko | `openbox`, `xinit`, `xorg`, `xserver-xorg-video-intel`, `x11-xserver-utils`, `unclutter-xfixes`, `xdotool`, `xbindkeys`, `wmctrl` |
| Controles | `joystick`, `jstest-gtk`, `evtest`, `xboxdrv`, `input-remapper`, `python3-evdev`, `python3-pynput` |
| Menús/scripts auxiliares | `rofi`, `yad`, `zenity`, `whiptail` |
| Red / compartir | `samba`, `avahi-daemon` |
| PC gaming adicional | `lutris`, `winetricks`, `steam:i386` |
| Streaming remoto | `sunshine`, `nomachine`, `tigervnc-standalone-server` |
| GPU/drivers | `firmware-intel-graphics`, `firmware-realtek`, `firmware-sof-signed`, `intel-microcode`, `intel-media-va-driver`, `mesa-vulkan-drivers`, `mesa-utils`, `vulkan-tools`, `vkmark` |
| Build (Skyscraper) | `build-essential`, `qtbase5-dev`, `qtbase5-dev-tools`, `qt5-qmake`, `libsdl2-dev` |

Paquetes Python de usuario (`pip list --user`):
```bash
pip install --user confuse==1.7.0 deepmerge==1.1.1 es-bgm==1.2.2 psutil==5.9.8 pydantic==1.10.26 python-decouple==3.8 transitions==0.8.11
```
`es-bgm` es el reproductor de música de fondo (`esbgm`) — después de instalarlo, aplicar el parche
de la sección 7.3 (buffer de audio) antes de darlo por terminado.

## 4. Discos y mounts

`/etc/fstab` (agregar al final, además de las líneas estándar que genera el instalador para `/`,
`/boot/efi` y `swap`):

```fstab
#hdd
UUID=833c22e5-5fe7-4bb8-be90-ee1faa9302b4 /mnt/hdd ext4 defaults 0 2

#roms
/home/daniel/roms2/fbneo /mnt/hdd/roms/fbneo none bind 0 0
/home/daniel/roms2/x68000 /mnt/hdd/roms/x68000 none bind 0 0
```

Conseguí el UUID real del disco secundario con `blkid` o `lsblk -f` antes de escribirlo (puede
cambiar si se reparticiona). Después: `sudo mkdir -p /mnt/hdd && sudo mount -a`.

## 5. Emuladores y frontend (ver también `README.MD`)

- **ES-DE**: AppImage en `~/Applications/ES-DE_x64.AppImage`. Instalación activa/usada:
  `~/.emulationstation/ES-DE/` (⚠️ no `~/ES-DE/`, esa quedó sin usar).
- **PCSX2**: AppImage en `~/Applications/pcsx2-v2.6.3-linux-appimage-x64-Qt.AppImage`.
- **RetroArch**: instalado vía APT (no Flatpak). Cores bajados de
  `https://buildbot.libretro.com/stable/1.22.2/linux/x86_64/` a `/usr/lib/x86_64-linux-gnu/libretro/`.
  Hay un symlink de compatibilidad: `genesis_plus_gx_libretro.so → genesisplusgx_libretro.so`.
- **Skyscraper**: compilado desde fuente en `~/skysource/skyscraper-3.7.7/`, binario instalado en
  `/usr/local/bin/Skyscraper`.
- **`~/sync_es.sh`**: pega gamelists/media generados por Skyscraper hacia la estructura que ES-DE
  realmente lee (`~/.emulationstation/ES-DE/gamelists/<sistema>/` y `downloaded_media/<sistema>/`).
- **`~/arcade-control.sh`**: recibe teclas del RP2040-Zero (EXIT/RESET/PAUSE) y actúa sobre el
  emulador corriendo (mata procesos, relanza ES-DE, envía teclas a RetroArch/PCSX2/Cemu). El botón
  **EXIT** mata por nombre de proceso: `retroarch`, `pcsx`, `cemu`, `steam`, `wineserver`,
  `wine64-preloader`, `wine-preloader` y `wine` (agregado 2026-07 para juegos de PC vía Wine/Steam
  que quedaban corriendo en segundo plano al volver a ES-DE).
- **`~/rp2040zero.py`**: firmware/lógica del microcontrolador de botones físicos.

⚠️ **`arcade-control.sh`, `sync_es.sh` y `rp2040zero.py` viven sueltos en `~/`** (no dentro de
`.config/` ni ningún otro path que `.arcade-create-config-backup.sh` capture) — **no están en el
tarball de backup**, verificado. La copia autoritativa es la de este repo. Al editarlos acá, **hay
que subirlos a mano**: `scp arcade-control.sh daniel@arcade:/home/daniel/`, no hay sync automático —
ya pasó una vez que un script del arcade quedó desactualizado respecto al del repo por olvidarse
este paso (misma lección con `.arcade-create-config-backup.sh`, sección 8). Para una reconstrucción
completa, copiar estos 3 archivos del repo directamente a `/home/daniel/` en vez de esperar
encontrarlos en el backup.

Restaurar las configs de estas apps (retroarch.cfg, gamelists, controllers, Cemu/PCSX2 configs)
desde el backup de la sección 8 en vez de rehacerlas a mano.

## 5.1 Cemu — 2 jugadores (Twin USB Gamepad) y volumen

Instalado en `/home/daniel/emulators/cemu/Cemu_2.6/Cemu` (no AppImage), con symlink
`/usr/local/bin/cemu`. Config de usuario en `~/.config/Cemu/` (`settings.xml` +
`controllerProfiles/`), **no** en la carpeta del instalador — restaurar esa ruta desde el backup
alcanza para recuperar todo lo de acá abajo.

**Los 2 controles físicos son el mismo hardware** ("Twin USB Gamepad", vendor/product
`0810:e001`), conectados como dos dispositivos USB separados (`js0`/`event6` y `js1`/`event7` en
esta sesión — el número de `eventN` puede correrse entre reinicios, guiarse por
`grep -B5 js0 /proc/bus/input/devices`, no asumir el número).

Dos problemas encontrados y su causa real (no es un problema del hardware en sí):

1. **El 2do control no respondía en Mario Kart 8** (sí andaba en Donkey Kong Tropical Freeze).
   Causa: en `controllerProfiles/controller1.xml` (slot del jugador 2) el `<type>` estaba en
   `Wii U GamePad` — la Wii U real solo soporta **un** GamePad a la vez (es el control con
   pantalla), tener dos es inválido. DKCTF no lo valida y por eso "andaba"; Mario Kart 8 sí lo
   valida y descarta el input. Fix: `<type>Wii U Pro Controller</type>` para el slot 2 (el slot 1
   se dejó como estaba).

2. **Después de ese cambio, el direccional del jugador 2 quedó invertido** (arriba↔abajo,
   izquierda↔derecha). Causa: los IDs de `<mapping>` en Cemu **no son universales entre tipos de
   control** — el mismo número de mapping puede representar un botón físico distinto según si el
   slot es `Wii U GamePad` o `Wii U Pro Controller`. Copiar el XML de mapeo del jugador 1 tal cual
   (aunque sea el mismo hardware) no alcanza si cambiaste el `<type>`, porque el archivo de origen
   fue grabado bajo la semántica del tipo viejo.
   **Fix correcto: reconfigurar el direccional desde la UI de Cemu** (`Input Settings` → controller
   2 → click en cada dirección y presionarla en el stick), no editar el XML a mano — así Cemu graba
   los IDs correctos para el tipo actual. Los dos controles terminaron en `Wii U Pro Controller`.

3. **Volumen bajo**: `~/.config/Cemu/settings.xml` → `<TVVolume>` de 50 (default) a 100.
   ⚠️ Si Cemu está abierto mientras se edita el archivo, al cerrarlo normalmente puede
   reescribir el valor viejo desde memoria — subirlo también desde **Options → Audio Settings →
   TV Volume** dentro de Cemu para que quede consistente.

4. **Cemu se cierra solo en medio de una partida** (vuelve a ES-DE sin que se haya tocado EXIT).
   Confirmado en `~/.emulationstation/ES-DE/logs/es_log.txt` (el output crudo del emulador que ES-DE
   captura al lanzarlo) que es un crash real, no el botón EXIT ni `arcade-control.sh`:
   ```
   Error: signal 11: ...
   Segmentation fault!
   ```
   Pasó 2 veces jugando Mario Kart 8 (a los 174s y 101s de empezar). El `~/.local/share/Cemu/log.txt`
   propio de Cemu no sirve para diagnosticar esto — se sobreescribe en cada arranque y el
   crash-handler interno solo vuelca una dirección de memoria sin symbols; el log útil es el de ES-DE.
   Causa más probable: inestabilidad de la compilación asíncrona de shaders (`AsyncCompile`) sobre el
   iGPU Intel N95 (ADL-N) con Mesa — es un problema conocido de Cemu en iGPUs Intel/Mesa, no específico
   de este juego. Fix aplicado en `~/.config/Cemu/settings.xml`:
   ```xml
   <AsyncCompile>false</AsyncCompile>
   ```
   (editar con Cemu **cerrado**, si no reescribe el archivo al salir). Compensación: puede introducir
   algo de stutter/hitching la primera vez que se compila un shader nuevo, a cambio de estabilidad.
   Si los crashes vuelven a pesar de esto, el siguiente paso es revisar versión de Mesa/drivers o
   probar el backend OpenGL en vez de Vulkan como diagnóstico.

   **Actualización 2026-07-10:** `AsyncCompile=false` no resolvió los crashes — siguieron cayendo
   jugando Mario Tennis (signal 11, entre 56s y 300s de juego) con `AsyncCompile` ya en `false`. Es
   un bug conocido y sin resolver de Cemu en Linux, no específico de esta máquina ni de este juego —
   ver [issue #937](https://github.com/cemu-project/Cemu/issues/937) del repo de Cemu (mismo síntoma
   reportado desde 2023 en Mario Kart 8/Splatoon/BotW, tanto en Vulkan como en OpenGL, sin causa raíz
   identificada ni siquiera por los mantenedores). 2.6 ya es la última versión estable, no hay upgrade
   que lo arregle. Como siguiente experimento se cambió el backend gráfico de Vulkan a OpenGL en
   `~/.config/Cemu/settings.xml`:
   ```xml
   <api>0</api>  <!-- 0 = OpenGL, 1 = Vulkan -->
   ```
   Backup del valor anterior (Vulkan) en `~/.config/Cemu/settings.xml.bak-vulkan` — para revertir,
   copiar ese archivo encima de `settings.xml` con Cemu cerrado. Falta confirmar en la práctica si
   OpenGL reduce la frecuencia de crashes; de no ser así, asumir que son inevitables de tanto en tanto
   con este emulador en Linux y confiar en que ES-DE recupera el foco solo (ya lo hace).

## 5.2 Juegos de Windows vía Wine (`.desktop` en el sistema `windows` de ES-DE)

Los juegos de PC/Windows viven en `/mnt/hdd/roms/windows/<juego>/`, cada uno con su propio archivo
`.desktop` (`Exec=wine /ruta/al/Juego.exe`). El sistema `windows` de ES-DE lanza estos `.desktop`
con el emulador especial `%EMULATOR_OS-SHELL%` (que resuelve a `bash`/`sh`, ver
`systems/linux/es_find_rules.xml` dentro del AppImage) — ES-DE sí parsea el `.desktop` (confirmado
en `~/.emulationstation/ES-DE/logs/es_log.txt`: "Parsing desktop file..."), pero **no hace ningún
manejo especial del directorio de trabajo** salvo lo que el propio `Exec=` le indique.

**Problema encontrado (Street of Rage Remake, motor BennuGD):** el juego carga sus propios recursos
(`mod/system.txt`, `mod/resources/`, `palettes/`) con **rutas relativas a su carpeta de instalación**.
Si el proceso arranca con el directorio de trabajo equivocado, esas cargas fallan (`fopen` devuelve
`NULL`) y el motor crashea al primer `fseek` sobre ese puntero nulo — síntoma: page fault leyendo
cerca de `0x34`, siempre en el mismo punto, indistinto de arquitectura (probado igual en WOW64 y en
un prefijo de 32 bits puro) o de si el savegame estaba presente. Esto probablemente afecta a
**cualquier juego de Windows con activos por ruta relativa**, no es exclusivo de este.

**⚠️ `Path=` en el `.desktop` NO sirve para arreglarlo en este ES-DE.** Agregar
`Path=/mnt/hdd/roms/windows/<juego>` hace que ES-DE **recorte la ruta absoluta del `Exec=` a solo el
nombre del ejecutable** (confirmado en el log: `Expanded emulator launch command: wine SorR.exe`),
pero **no** setea el directorio de trabajo real del proceso lanzado — resultado: Wine ni siquiera
encuentra el ejecutable (`ShellExecuteEx failed: File not found.`), peor que el problema original.

**Fix correcto: que el propio `Exec=` haga el `cd`, sin depender de `Path=`:**
```ini
[Desktop Entry]
Name=Street of Rage Remake
Comment=Play this game (Windows)
Exec=bash -c 'cd "/mnt/hdd/roms/windows/SORRv52" && exec wine SorR.exe'
Icon=steam_icon_45760
Terminal=false
Type=Application
Categories=Game;
```
El `exec wine ...` (no solo `wine ...`) reemplaza el proceso de `bash` por el de `wine` en vez de
dejarlo como hijo — evita un proceso `bash` colgante de más sin ganar nada.

**Complementario, ya aplicado globalmente:** `ShowCrashDialog=0` en el registro de Wine
(`HKEY_CURRENT_USER\Software\Wine\WineDbg`, prefijo `~/.wine`) — si un juego crashea igual por otra
razón, el proceso termina limpio en vez de quedar colgado esperando un diálogo de `winedbg` invisible
en este kiosko (así fue como se descubrió este problema: "el juego se colgó" en realidad era esto, no
un cuelgue real). Para reaplicar en un prefijo nuevo o tras recrear `~/.wine`:
```bash
WINEPREFIX=/home/daniel/.wine wine reg add 'HKEY_CURRENT_USER\Software\Wine\WineDbg' /v ShowCrashDialog /t REG_DWORD /d 0 /f
```
Sumado al kill de `wine`/`wineserver` en el botón EXIT de `arcade-control.sh` (sección 5), entre los
dos cubren tanto el cuelgue silencioso como el "quedó corriendo en segundo plano".

**Otra causa de pantalla trabada tras matar un juego de Wine (no es el motor ni `wine`, es cómo lo
matamos):** `arcade-control.sh` originalmente hacía `pkill -9 wineserver` directo. Un `SIGKILL` al
`wineserver` **no mata en cascada** sus procesos auxiliares (`services.exe`, `explorer.exe`,
`svchost.exe`, `plugplay.exe`, `rpcss.exe` — el "Windows" virtual que Wine arma para cualquier app,
normal y esperado, no un bug del juego) — quedan huérfanos y reparentados a init, vivos e invisibles
para un `pkill -f wine` (sus nombres no contienen "wine"). Uno de ellos puede sostener una ventana X11
que tapa la pantalla con el último frame aunque el juego ya haya muerto (confirmado con
`wmctrl -l`/`xwininfo -root -tree`: la ventana del juego seguía listada con el proceso ya zombie).

Fix en `arcade-control.sh`: pedirle a wineserver que cierre la sesión completa **de forma
coordinada** en vez de matarlo a la fuerza, con un timeout por las dudas de que quede colgado:
```bash
timeout 3 wineserver -k -w 2>/dev/null
```
Y como red de seguridad si igual queda algo vivo, matar los auxiliares por nombre explícitamente
(`pkill -9 -f services.exe`, `explorer.exe`, `svchost.exe`, `plugplay.exe`, `rpcss.exe`,
`winedevice.exe` — ver el EXIT case completo en `arcade-control.sh`).

Si esto vuelve a pasar (pantalla trabada después de cerrar un juego de Wine, aunque se oiga la
música de `esbgm` de fondo): `ps aux | grep -iE 'wine|\.exe'` para encontrar lo que haya quedado
vivo (no alcanza con buscar solo "wine"), y `wmctrl -l` / `xwininfo -root -tree` para encontrar la
ventana huérfana (`xdotool windowkill <id>` para destruirla si `wmctrl -c` no responde por no haber
cliente vivo del otro lado).

## 6. Arranque en modo kiosko (autologin → ES-DE)

Cadena completa: **tty1 autologin → `.bash_profile` ejecuta `startx` → `.xinitrc` levanta
openbox + ES-DE → openbox autostart corre los `.desktop` de `~/.config/autostart`.**

**a) Autologin en tty1** — `/etc/systemd/system/getty@tty1.service.d/autologin.conf`:
```ini
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin daniel --noclear %I $TERM
```
```bash
sudo systemctl daemon-reload
sudo systemctl restart getty@tty1
```

**b) `~/.bash_profile`** — dispara `startx` solo en la consola física (tty1), no por SSH:
```bash
if [ -z "$DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
    exec startx
fi
```

**c) `~/.xinitrc`**:
```bash
#!/bin/sh
xset -dpms
xset s off
xset s noblank

unclutter -idle 0 &
openbox-session &
exec emulationstation
```

**d) `~/.config/autostart/esbgm.desktop`** (música de fondo, arranca 60s después para no pisar el
splash de ES-DE):
```ini
[Desktop Entry]
Type=Application
Name=ESBGM
Exec=sh -c "sleep 60 && exec flock -n /tmp/esbgm.lock /home/daniel/.local/bin/esbgm >/tmp/esbgm.log 2>&1"
X-GNOME-Autostart-enabled=true
```
El `flock -n /tmp/esbgm.lock` es un guard de instancia única: si ya hay un `esbgm` corriendo (por
ejemplo uno lanzado a mano por SSH que quedó vivo de una sesión anterior, o el autostart disparándose
de nuevo tras un reinicio de la sesión X sin reboot completo), el segundo intento falla en silencio y
no arranca — nunca hay más de un proceso. Se detectó y corrigió el 2026-07-10 después de encontrar 2
instancias corriendo a la vez (música sonando doble): una de un `setsid nohup esbgm &` manual de horas
antes que nunca se mató, más la del autostart normal. Cualquier lanzamiento manual de `esbgm` (sección
7.3/7.5) tiene que pasar por el mismo lock — ver ahí.

**Importante:** `gdm3` y `lightdm` están instalados (vienen de la instalación de escritorio) pero
deben quedar **deshabilitados** — si un display manager toma tty1, el autologin de agetty +
`startx` no se dispara:
```bash
sudo systemctl disable gdm3 lightdm 2>/dev/null || true
```

## 7. Audio — fixes aplicados (todos necesarios, no son opcionales)

Estos tres problemas se diagnosticaron por cortes de audio intermitentes en esta máquina. Sin
ellos, es muy probable que reaparezcan los cortes.

### 7.1 WirePlumber: no suspender el HDMI por inactividad

El HDMI hacia la TV LG se suspendía tras 5s de silencio; al reactivarse, la TV tarda en
resincronizar y se pierde el arranque del sonido.

`~/.config/wireplumber/wireplumber.conf.d/51-disable-suspend.conf`:
```
monitor.alsa.rules = [
  {
    matches = [
      {
        node.name = "~alsa_output.pci-0000_00_1f.3.*"
      }
    ]
    actions = {
      update-props = {
        session.suspend-timeout-seconds = 0
      }
    }
  }
]
```
```bash
systemctl --user restart wireplumber
```

### 7.2 RetroArch: buffer de audio más grande

`~/.config/retroarch/retroarch.cfg`:
```
audio_latency = "64"
```
(el default de 32ms es muy ajustado para el CPU N95 bajo carga — provoca xruns/cortes).

### 7.3 `es-bgm`: buffer de pygame mixer más grande

`mixer.init()` sin argumentos usa un buffer de 512 samples (~11.6ms), demasiado chico para este
CPU bajo contención (ES-DE escaneando/cargando videos de preview). Parche de una línea, **hay que
reaplicarlo cada vez que se reinstale/actualice el paquete `es-bgm` vía pip**:

```bash
PKG_DIR=$(python3 -c "import bgm, os; print(os.path.dirname(bgm.__file__))")
sed -i 's/mixer.init()/mixer.init(buffer=4096)/' "$PKG_DIR/music_player.py"
```
Después reiniciar el proceso (matar el `esbgm` corriendo; el autostart de la sección 6.d lo vuelve
a levantar, o lanzarlo manualmente con el mismo lock que usa el autostart para no terminar con 2
instancias):
```bash
pkill -9 -f /home/daniel/.local/bin/esbgm
setsid sh -c 'exec flock -n /tmp/esbgm.lock /home/daniel/.local/bin/esbgm >/tmp/esbgm.log 2>&1' &
disown
```
Si por error se lanza sin el `pkill` previo y ya había una instancia viva, `flock -n` simplemente no
arranca la nueva (falla en silencio, log vacío) — nunca queda una segunda instancia sonando en paralelo.

### 7.5 `es-bgm`: reconocer Cemu, PCSX2 y Steam como emulador

`es-bgm` decide si pausar la música comparando el nombre exacto de proceso (`psutil` `.name()`,
sensible a mayúsculas) contra una lista fija (`emulator_names`) que por default solo trae
emuladores retro clásicos (RetroArch, MAME, etc.) — **no incluía Cemu ni PCSX2** (Steam ya se había
agregado en algún momento anterior), así que la música seguía sonando al abrir esos.

**⚠️ Ojo con la ruta de la config — trampa en la que caí:** el paquete pip se llama `es-bgm` y el
módulo Python `bgm`, pero el `appname` que usa internamente (`bgm/__init__.py`,
`confuse.Configuration("esbgm", __name__)`) es **`esbgm`**. La config real de usuario vive en:
```
~/.config/esbgm/config.yaml
```
**No** en `~/.config/bgm/` — ese path no lo lee nadie, es fácil asumirlo mal por el nombre del
módulo/paquete. Este archivo ya se auto-generó la primera vez que corrió `esbgm` (confuse vuelca ahí
todos los defaults) y **además ya estaba personalizado** antes de esta sesión:
```yaml
musicdir: /mnt/hdd/music
restart: no
mainprocess: es-de
```
(`mainprocess` está en minúscula porque así se llama el proceso real de ES-DE — ver `ps aux`, no
"emulationstatio" como en el default del paquete). Como `confuse` reemplaza listas enteras en vez de
mezclarlas, cualquier edición de `emulator_names` tiene que partir de este archivo ya existente, no
de crear uno nuevo copiando el default del paquete.

Nombres de proceso reales verificados en esta máquina (no son los nombres de los ejecutables/AppImage,
son lo que reporta `psutil`/`/proc/PID/comm`):
- Cemu → `Cemu` (ejecutable nativo, se agregó también `cemu` en minúscula por las dudas)
- PCSX2 (AppImage `pcsx2-v2.6.3-linux-appimage-x64-Qt.AppImage`) → `pcsx2-qt` (confirmado extrayendo
  el AppImage con `--appimage-extract`, sin ejecutarlo)
- Steam (`steam-launcher` de Debian, `/usr/games/steam`) → `steam` (el wrapper termina ejecutando el
  cliente nativo, que en cualquier instalación Linux de Steam se reporta como `steam`; esta entrada
  ya estaba en el archivo antes de esta sesión)
- **RetroArch → `Main`, no `retroarch`** (⚠️ el default del paquete trae `retroarch` en la lista y
  aun así no funciona). Una vez que RetroArch carga un core/juego, renombra su hilo/proceso
  principal a `Main` — así queda en `/proc/PID/comm` y así lo reporta `psutil`. `retroarch` sigue
  matcheando solo en el instante inicial antes de cargar el juego, por eso la música no se pausaba
  con un juego ya corriendo. Confirmado en vivo con `ps -eo comm` mientras corría PPSSPP.
  Riesgo conocido: `Main` es un nombre de hilo genérico — si algún día otro proceso en esta máquina
  nombra su hilo principal igual, `esbgm` lo va a tratar también como "hay un emulador corriendo".
  Se verificó que a 2026-07-10 ningún otro proceso usa ese nombre (`ps -eo comm | grep -x Main`).

Agregado al final de `emulator_names` en `~/.config/esbgm/config.yaml`:
```yaml
  - steam
  - Cemu
  - cemu
  - pcsx2-qt
  - Main
```
Reiniciar `esbgm` después de editarlo (matar el proceso Python — cuidado, a veces no muere con
`kill` simple y hace falta `kill -9`; el autostart de la sección 6.d lo relanza solo, o lanzarlo a
mano con el comando con `flock` de la sección 7.3, para que no quede atado a la sesión SSH ni se
dupliquen instancias).

Si en el futuro se agrega otro emulador/launcher no-retro y la música no se pausa, el diagnóstico es
el mismo: confirmar que se está editando `~/.config/esbgm/config.yaml` (no `~/.config/bgm/`),
chequear el nombre real del proceso (`ps aux | grep -i <nombre>` mientras corre, o extraer el
AppImage con `--appimage-extract` sin ejecutarlo) y agregarlo a la lista.

### 7.4 CPU: gobernador `performance`

El N95 solo soporta gobernadores `performance`/`powersave` (sin `schedutil`/`ondemand`); en
`powersave` queda anclado a 800MHz en reposo, lo que agrava xruns de audio ante picos de carga.

`/etc/systemd/system/cpu-performance.service`:
```ini
[Unit]
Description=Set CPU governor to performance
After=multi-user.target

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'echo performance | tee /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor'

[Install]
WantedBy=multi-user.target
```
```bash
sudo systemctl daemon-reload && sudo systemctl enable --now cpu-performance.service
```

## 8. Restaurar configuración desde backup

Este repo mantiene backups periódicos de configuración generados por
`.arcade-create-config-backup.sh` (los archivos `.arcade-*.sh` son scripts de mantenimiento, no
config del arcade en sí). El más reciente:

```
backups/arcade-config-backup-20260727-135931.tar.gz
```

Incluye (además de retroarch/ES-DE/Cemu/PCSX2/samba/fstab/systemd de siempre): `~/.config/wireplumber`,
el paquete `es-bgm` ya parcheado, `~/.bash_profile`, el override de autologin de
`getty@tty1.service.d`, y en `command-output/` los listados de paquetes (`dpkg`, `apt-mark`, `pip`),
grupos, gobernador de CPU, `lsusb` y dispositivos Bluetooth emparejados — como referencia, no se
restauran solos.

Para restaurar: extraer el tar en la home de `daniel` y copiar cada ruta bajo `files/` a su
ubicación real (`files/home/...` → `~/...`, `files/etc/...` → `/etc/...`, esto último con `sudo`).

Para generar uno nuevo en cualquier momento: `ssh daniel@arcade '~/.arcade-create-config-backup.sh'`
y bajarlo con `scp`.

## 9. Samba

`/etc/samba/smb.conf` — shares custom agregados al final del archivo estándar de Debian:

```ini
[share]
path = /mnt/hdd
browseable = yes
writable = yes
read only = no
guest ok = no
create mask = 0777
directory mask = 0777
follow symlinks = yes
wide links = yes
unix extensions = no

[es-de]
path = /home/daniel/.emulationstation/ES-DE
browseable = yes
read only = no
guest ok = yes
create mask = 0777
directory mask = 0777

[daniel]
path = /home/daniel
browseable = yes
writable = yes
read only = no
guest ok = no
create mask = 0777
directory mask = 0777
```

Falta crear el usuario Samba (la contraseña no viaja en ningún backup, por seguridad):
```bash
sudo smbpasswd -a daniel
sudo systemctl enable --now smbd nmbd
```

## 10. Bluetooth

Dispositivos emparejados en el sistema actual (nombre/MAC — el pairing en sí no es restaurable por
software, hay que re-emparejar físicamente cada control/periférico):

| Dispositivo | MAC | Trusted | Uso |
|---|---|---|---|
| Xbox Wireless Controller | `40:8E:2C:4D:21:9C` | sí | control |
| Wireless Controller (PS?) | `A4:53:85:43:C6:70` | sí | control |
| WZ-BT5.0 | `D1:9A:2C:37:DD:C2` | **no** | headset BT sin uso — desconectado y `untrust`eado a propósito (ver sección 7, causaba interferencia). **No lo vuelvas a marcar como `trusted`** salvo que decidas usarlo de verdad como salida de audio (no recomendado: agrega latencia notable vs. HDMI). |

## 11. Verificación post-reconstrucción

- [ ] `uname -a` → kernel Debian 13 arrancando
- [ ] `lsblk -f` → `/mnt/hdd` montado, ROMs visibles en `/mnt/hdd/roms`
- [ ] Reinicio en frío → llega solo a ES-DE sin login manual
- [ ] `wpctl status` → sink por defecto es el HDMI hacia la TV
- [ ] `cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor` → `performance` todos
- [ ] `bluetoothctl info D1:9A:2C:37:DD:C2` → `Trusted: no`
- [ ] Jugar ~30 min con música de fondo → sin cortes de audio
- [ ] Samba visible desde otra máquina (`\\ARCADE\share`, `\\ARCADE\es-de`, `\\ARCADE\daniel`)
- [ ] Botones físicos (RP2040) responden vía `arcade-control.sh`
