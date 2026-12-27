# 🔧 Checklist de reconstrucción — ARCADE desde cero

Guía para reconstruir esta máquina partiendo de un Debian recién instalado. Complementa a `README.MD`
(que documenta la arquitectura ROMs → Skyscraper → ES-DE → RetroArch); acá va todo lo que hace falta
para que ese flujo *arranque* en una instalación nueva: paquetes, autologin/kiosko, red, audio, y los
fixes puntuales que se fueron aplicando.

Última actualización: 2026-12-26 (re-auditoría completa del arcade contra el repo). Último backup de
config: `backups/arcade-config-backup-20260825-132843.tar.gz` (ver más abajo).

**¿Clonar a una segunda máquina en vez de reconstruir?** → sección 12 (`clone-to-arcade2.sh`).

---

## 0. Antes de empezar: qué disco es cuál

Hardware de referencia: Intel N95 (Alder Lake-N, iGPU UHD), 8 GB RAM, wifi Realtek RTL8821CE.

| Disco | Modelo | Uso |
|---|---|---|
| SSD 256 GB | `RS256GSSD310` | sistema: `/boot/efi` (vfat), `/` (ext4), swap ← **este es el que se reinstala** |
| HDD 250 GB | `WDC WD2500BEVT` | `/mnt/hdd` (ext4, UUID `833c22e5-…`) — ROMs, saves, media, música |

⚠️ **No te guíes por `sda`/`sdb`**: el kernel los numera según el orden en que detecta los discos y
se invierte entre arranques/placas (en 2026-12 el HDD era `sda` y el SSD `sdb`). Usar `lsblk -o
NAME,SIZE,MODEL,MOUNTPOINT` y guiarse por modelo/tamaño, y siempre UUID en `fstab`.

**Si el HDD no se toca/formatea, los ROMs y la media del scraper sobreviven a una reinstalación
completa del sistema operativo.** No hace falta restaurar ROMs desde ningún backup salvo que ese
disco se haya perdido/formateado.

⚠️ **Excepción: `~/roms2/` (≈37 GB) vive en el SSD, no en el HDD** — `fbneo` y `x68000` se ven
dentro de `/mnt/hdd/roms/` por bind mounts (sección 4), pero físicamente están en el disco del
sistema. Una reinstalación del SSD los borra; hay que copiarlos aparte antes (o usar el script de la
sección 12, que los incluye).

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
(en este repo, 335 líneas, regenerada 2026-12-26 con `apt-mark showmanual | LC_ALL=C sort` —
incluye tanto lo esencial del arcade como el entorno de escritorio Cinnamon/GNOME que queda de la
instalación base "desktop" de Debian).

Repos APT: solo los oficiales de Debian (`trixie`, `trixie-security`, `trixie-updates`, con
`main contrib non-free non-free-firmware`) — no hay repos de terceros en `sources.list.d`.

```bash
sudo apt update
grep -vxE 'sunshine|nomachine' packages-manual.txt | xargs sudo apt install -y
```
`sunshine` (2025.924.154138, LizardByte) y `nomachine` (9.6.3) **no vienen de ningún repo**: se
instalaron con `.deb` sueltos, por eso se filtran arriba. Si se quieren, bajar los `.deb` de sus
sitios e instalarlos aparte. Los dos están deshabilitados por default (secciones 10.5 y 10.7).

Agregados desde la versión anterior de la lista: `wine` (10.0, Debian — antes venía solo como
dependencia de `winetricks`), `mangohud`, `mame-tools` (`chdman`, para convertir ISOs a CHD),
`vkd3d-compiler`, `libvulkan1`.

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

- **ES-DE**: AppImage en `~/Applications/ES-DE_x64.AppImage` — **versión 3.7.9** (actualizada
  2026-10-11; las anteriores quedaron como `ES-DE_x64.AppImage_3.4.0.OLD` / `_3.4.1.OLD`, se pueden
  borrar). Instalación activa/usada: `~/.emulationstation/ES-DE/` (⚠️ no `~/ES-DE/`, esa quedó sin
  usar).
  Se lanza vía el wrapper **`/usr/local/bin/emulationstation`** (copia en `files/usr/local/bin/` de
  este repo), que es lo que ejecuta `.xinitrc`. Fuerza el driver de joystick `linux` de SDL y
  define el mapeo del "Twin USB Gamepad" para ES-DE, y pasa `--home ~/.emulationstation`:
  ```bash
  #!/bin/bash
  export SDL_JOYSTICK_DRIVER=linux
  export SDL_GAMECONTROLLERCONFIG="030000001008000001e0000001000000,Twin USB Gamepad,leftx:a0,lefty:a1,a:b0,b:b1,x:b2,y:b3,leftshoulder:b4,rightshoulder:b5,lefttrigger:b6,righttrigger:b7,back:b8,start:b9"
  exec /home/daniel/Applications/ES-DE_x64.AppImage --debug --home /home/daniel/.emulationstation
  ```
  Al actualizar ES-DE basta con reemplazar el AppImage (mismo nombre), el wrapper no cambia.
- **PCSX2**: AppImage en `~/Applications/pcsx2-v2.6.3-linux-appimage-x64-Qt.AppImage`.
- **RetroArch**: instalado vía APT (no Flatpak). Cores bajados de
  `https://buildbot.libretro.com/stable/1.22.2/linux/x86_64/` a `/usr/lib/x86_64-linux-gnu/libretro/`.
  Hay un symlink de compatibilidad: `genesis_plus_gx_libretro.so → genesisplusgx_libretro.so`.
- **Skyscraper**: compilado desde fuente en `~/skysource/skyscraper-3.7.7/`, binario instalado en
  `/usr/local/bin/Skyscraper`.
- **`~/sync_es.sh`**: pega gamelists/media generados por Skyscraper hacia la estructura que ES-DE
  realmente lee (`~/.emulationstation/ES-DE/gamelists/<sistema>/` y `downloaded_media/<sistema>/`).
  Usa `rsync -au` (solo copia lo nuevo) y al final **convierte todos los PNG de
  `downloaded_media` a JPG (calidad 85) y borra los PNG** para ahorrar espacio/memoria — requiere
  `imagemagick` (`mogrify`) y `rsync`. (La copia del repo estuvo desactualizada hasta 2026-12; la
  versión con conversión a JPG es la que corría en el arcade.)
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

### 5.2.1 Direccional invertido/cruzado — `~/twin-gamepad-axis-swap.py`

El "Twin USB Gamepad" reporta el eje X (izquierda/derecha) y el eje Y (arriba/abajo) **cruzados**
(y el eje Y además invertido) — un problema del hardware/driver en sí, no de RetroArch ni ES-DE (esos
ya lo leían bien de fábrica). Se probaron y **descartaron** antes de llegar al fix real:
- La pestaña "Controllers" de `winecfg` — no existe en Wine 10 (la sacaron).
- El override clásico de registro `HKCU\Software\Wine\DirectInput\Joysticks\<nombre>\Axes` — no
  tiene ningún efecto en este build de Wine (el backend de dinput basado en SDL2 lo ignora).
- El panel `joy.cpl` (Game Controllers de Windows, vía `wine control.exe joy.cpl` o
  `wine rundll32.exe shell32.dll,Control_RunDLL joy.cpl`) — solo tiene test, no calibración.

**Fix real:** `~/twin-gamepad-axis-swap.py` (en este repo) crea, vía `python3-evdev`, un joystick
virtual por cada control físico (identificados por `phys` — `14.0-3/input0` = jugador 1,
`14.0-4/input0` = jugador 2, **no** por el número de `eventN`, que se corre entre reinicios) con
los ejes ya corregidos (X↔Y intercambiados, Y invertido — verificado a mano jugando). El script
además **agarra cada dispositivo real en modo exclusivo** (`InputDevice.grab()`, `EVIOCGRAB`)
mientras corre — mientras el script está vivo, **nada más recibe eventos del dispositivo real**
(ni siquiera ES-DE, que igual no tiene foco mientras hay un juego/launcher abierto). Esto no es
opcional/cosmético, ver el gotcha de Heroic más abajo.

Uso genérico en cualquier `.desktop` (Wine o no):
```ini
Exec=bash -c '/home/daniel/twin-gamepad-axis-swap.py & SWAPPID=$!; SDL_GAMECONTROLLER_IGNORE_DEVICES="0x0810/0xe001" <programa>; kill $SWAPPID 2>/dev/null'
```
Ejemplo real (Street of Rage Remake, con el `cd` porque el juego necesita su propio directorio de
trabajo — sección 5.2):
```ini
Exec=bash -c 'cd "/mnt/hdd/roms/windows/SORRv52"; /home/daniel/twin-gamepad-axis-swap.py & SWAPPID=$!; SDL_GAMECONTROLLER_IGNORE_DEVICES="0x0810/0xe001" wine SorR.exe; kill $SWAPPID 2>/dev/null'
```
**⚠️ El `cd` (cuando hace falta) tiene que ir en su propia sentencia (`;`), no encadenado con `&&`
justo antes del `&`** que levanta el script en segundo plano — `cd "X" && script.py &` mete TODO
(`cd` incluido) en un subshell backgroundeado, y el `cd` nunca afecta al shell principal donde corre
el programa real después, reproduciendo el mismo "ShellExecuteEx failed: File not found" de la
sección 5.2 (pasó una vez acá, con el juego "colgado" ~150s hasta que Wine tiraba el error).

**Gotcha grande — `SDL_GAMECONTROLLER_IGNORE_DEVICES` no sirve para todo.** Esa variable solo la
consulta SDL2 (por eso funciona con Wine, cuyo dinput es SDL2-backed). **Electron/Chromium (Heroic
Games Launcher, sección 5.5) lee evdev crudo y la ignora por completo** — con el dispositivo real +
el virtual presentes a la vez, cada movimiento de la palanca se traducía en **2 inputs simultáneos**
(ej. arriba = arriba + derecha, la suma de la señal real sin filtrar más la corregida). Por eso el
script agarra el dispositivo real en exclusiva (`grab()`) en vez de confiar en que el programa lo
ignore — así cualquier consumidor de gamepads, sea SDL2, Electron, o lo que sea, solo puede ver el
virtual ya corregido. Confirmado funcionando en ambos casos (Wine y Electron) con este mecanismo.

Si se agrega otro juego/launcher con el mismo problema, reusar el script tal cual (ya soporta los 2
jugadores en un solo proceso) — no hace falta tocarlo, solo el `Exec=` del nuevo `.desktop`.

**DXVK instalado en el prefijo compartido** (`winetricks -q dxvk`, en `~/.wine`) — traduce DirectX
9/10/11 a Vulkan, mejora rendimiento/compatibilidad de juegos DX modernos bajo Wine. Confirmado
funcionando (usa la iGPU Intel vía Mesa) con Ori and the Will of the Wisps. Reinstalar si se recrea
el prefijo:
```bash
WINEPREFIX=/home/daniel/.wine winetricks -q dxvk
```

**Ejemplo de juego moderno funcionando:** `Ori and the Will of the Wisps` (Unity, DX11, 16GB) —
mismo patrón exacto que Street of Rage Remake (`.desktop` con `cd` en su propia sentencia +
`exec wine oriwotw.exe`), sin necesidad de redistribuibles extra ni tocar nada más. Proceso real:
`oriwotw.exe`.

## 5.3 Atari Jaguar — BigPEmu (build nativo de Linux)

ES-DE ya trae soporte de fábrica: sistema `atarijaguar` (`%ROMPATH%/atarijaguar`), comando
`%EMULATOR_BIGPEMU% %ROM%`. Solo falta el binario. **Hay build nativo de Linux, no hace falta Wine.**

```bash
# resolver la IP real primero, ver sección 10.6 (richwhitehouse.com está bloqueado por DNS del ISP)
curl --resolve www.richwhitehouse.com:443:<IP> -L \
  -o /tmp/bigpemu.tar.gz 'https://www.richwhitehouse.com/jaguar/builds/BigPEmu_Linux64_v<version>.tar.gz'
mkdir -p ~/Applications/bigpemu && tar -xzf /tmp/bigpemu.tar.gz -C ~/Applications/bigpemu
```
Ver la versión/URL exacta actual en `https://richwhitehouse.com/jaguar/index.php?content=download`.

**⚠️ El tar.gz trae una subcarpeta `bigpemu/` adentro** — queda doblemente anidado
(`~/Applications/bigpemu/bigpemu/bigpemu`). `find_rules.xml` de ES-DE espera el binario en
`~/Applications/bigpemu/bigpemu` exactamente (o `bigpemu` en el `PATH`), hay que aplanar:
```bash
mv ~/Applications/bigpemu/bigpemu ~/Applications/bigpemu_tmp
rmdir ~/Applications/bigpemu
mv ~/Applications/bigpemu_tmp ~/Applications/bigpemu
chmod +x ~/Applications/bigpemu/bigpemu
```
ROMs en `/mnt/hdd/roms/atarijaguar/` (`.j64 .jag .rom .abs .cof .cdi .cue .bigpimg`, ver
`es_systems.xml` de ES-DE para la lista completa). No hace falta BIOS.

## 5.4 Killer Instinct arcade — BigInstinct + BigHardMaker (sistema custom de ES-DE)

**Killer Instinct nunca salió para Jaguar** — es un juego de arcade (Midway, corre en MAME). El
mismo autor de BigPEmu (Rich Whitehouse) hizo un emulador dedicado y preciso de ese hardware
específico: **BigInstinct**, que necesita convertir la ROM de MAME a su propio formato `.bighard`
con la herramienta **BigHardMaker**. Todo esto es un sistema custom en ES-DE, no viene de fábrica.

Instalación (mismo patrón de descarga que BigPEmu — DNS bloqueado, ver sección 10.6):
```bash
curl --resolve www.richwhitehouse.com:443:<IP> -L -o /tmp/biginstinct.tar.gz \
  'https://www.richwhitehouse.com/ki/builds/BigInstinct_Linux64_v<version>.tar.gz'
curl --resolve www.richwhitehouse.com:443:<IP> -L -o /tmp/bighardmaker.tar.gz \
  'https://www.richwhitehouse.com/ki/hard/bighardmaker_v<version>_linux.tar.gz'
mkdir -p ~/Applications/biginstinct ~/Applications/bighardmaker
tar -xzf /tmp/biginstinct.tar.gz -C ~/Applications/biginstinct
tar -xzf /tmp/bighardmaker.tar.gz -C ~/Applications/bighardmaker
# mismo problema de doble anidado que BigPEmu (sección 5.3) -- aplanar ambas carpetas igual
chmod +x ~/Applications/biginstinct/biginstinct ~/Applications/bighardmaker/bighardmaker_x64
```
URLs/versiones actuales en `https://www.richwhitehouse.com/ki/index.php?content=download`.

**Conversión de la ROM.** Requiere tener ya la ROM de MAME de Killer Instinct (`kinst.zip` +
`kinst/kinst.chd`, versión v1.5d) y/o Killer Instinct 2 (`kinst2.zip` + `kinst2/kinst2.chd`,
v1.4) en la misma carpeta — el `.chd` tiene que estar en una carpeta (`kinst/`), no adentro del zip:
```bash
cd ~/Applications/bighardmaker
./bighardmaker_x64 -indir /mnt/hdd/roms/mame -outdir /mnt/hdd/roms/biginstinct
```
Si el hash final impreso (`AF261441FACBB18A` para KI, `631D0E390FCD3C4D` para KI2) **no coincide**,
la ROM es una versión/revisión distinta a la esperada — sigue funcionando pero sin los extras que
BigHardMaker documenta en su propio `BigHardMaker.txt`. Renombrar el output a algo legible:
```bash
mv /mnt/hdd/roms/biginstinct/kinst.bighard "/mnt/hdd/roms/biginstinct/Killer Instinct.bighard"
mv /mnt/hdd/roms/biginstinct/kinst2.bighard "/mnt/hdd/roms/biginstinct/Killer Instinct 2.bighard"
```

**Sistema custom de ES-DE** — `~/.emulationstation/ES-DE/custom_systems/es_systems.xml`
(⚠️ hay un `es_systems.xml.bak` viejo con una entrada `zsnes` **deshabilitada a propósito** — no
reactivarla sin saber por qué se desactivó; este archivo activo solo debe tener `biginstinct`):
```xml
<systemList>
    <system>
        <name>biginstinct</name>
        <fullname>Killer Instinct 1 &amp; 2</fullname>
        <path>/mnt/hdd/roms/biginstinct</path>
        <extension>.bighard</extension>
        <command>/home/daniel/Applications/biginstinct/biginstinct %ROM%</command>
        <platform>arcade</platform>
        <theme>biginstinct</theme>
    </system>
</systemList>
```
Requiere reiniciar ES-DE (no relee `custom_systems` en caliente) — matar el proceso `es-de` alcanza,
**se relanza solo** (hay un supervisor/wrapper, no hace falta relanzarlo a mano).

**Logo/nombre custom del sistema (gotcha grande del tema `aura-es-de`):** el tema tiene varios
"esquemas de color" (`ThemeColorScheme` en `es_settings.xml`) y cada uno usa una carpeta de imagen
**distinta** para el logo del sistema, resuelta por el `<theme>` tag del sistema:
| Esquema activo | Carpeta que usa | Variable |
|---|---|---|
| `logo-*` | `themes/aura-es-de/_inc/system-logo/<theme>.webp` | vía `systemImagePath` |
| `controller-*` | `themes/aura-es-de/_inc/controllers/<theme>.webp` | vía `systemImagePath` |
| `art-*` | `themes/aura-es-de/_inc/default-art/<theme>/<theme>-blur-full-no-char.webp` | vía `systemBackgroundPath` |

Chequear `ThemeColorScheme` en `es_settings.xml` para saber cuál está activa (esta máquina usa
`controller-violet`) y poner el archivo en la carpeta correcta — si no, ES-DE cae en blanco/sin
imagen sin ningún error visible en el log. Convertir a webp (formato que usa el tema) con
ImageMagick:
```bash
convert /ruta/al/logo.png -resize 800x800 \
  ~/.emulationstation/ES-DE/themes/aura-es-de/_inc/controllers/biginstinct.webp
```
El **nombre/texto** que se ve en el carrusel (`system-carousel-horizontal.xml`) usa
`${system.fullName}`, que sale directo del `<fullname>` de `es_systems.xml` — **no** de un
`<systemName>` en `_inc/system-metadata/<name>.xml` (ese archivo existe como mecanismo separado de
metadata — descripción, año, colores de paleta — pero no controla el texto del carrusel en esta
vista). Para cambiar el nombre visible, editar `<fullname>` directamente.

Agregar `biginstinct` como emulador a: `~/.config/esbgm/config.yaml` (`emulator_names`, sección
7.5) y al botón EXIT de `arcade-control.sh` (`pkill -9 -f biginstinct`, sección 5) — mismo patrón
que cualquier otro emulador nuevo.

## 5.5 Heroic Games Launcher (Epic / GOG / Amazon Games)

Ya instalado vía Flatpak (`com.heroicgameslauncher.hgl`, Flathub) — si hay que reinstalarlo:
```bash
flatpak install flathub com.heroicgameslauncher.hgl
```
Permisos del sandbox ya vienen con `devices=all` (necesario para que vea el joystick, incluido el
virtual del script de la sección 5.2.1) — no hace falta tocar nada de `flatpak override`.

`.desktop` en `/mnt/hdd/roms/emulators/` apuntando al wrapper exportado por flatpak, **con el
joystick virtual agarrando el dispositivo real en exclusiva** (ver 5.2.1 — Electron ignora
`SDL_GAMECONTROLLER_IGNORE_DEVICES`, así que sin el `grab()` el direccional queda duplicado/roto):
```ini
[Desktop Entry]
Name=Heroic Games Launcher
Comment=Epic Games / GOG / Amazon Games Launcher
Exec=bash -c '/home/daniel/twin-gamepad-axis-swap.py & SWAPPID=$!; SDL_GAMECONTROLLER_IGNORE_DEVICES="0x0810/0xe001" /var/lib/flatpak/exports/bin/com.heroicgameslauncher.hgl; kill $SWAPPID 2>/dev/null'
Icon=/var/lib/flatpak/exports/share/icons/hicolor/128x128/apps/com.heroicgameslauncher.hgl.png
Terminal=false
Type=Application
Categories=Game;
```
Agregar `heroic` como emulador a `~/.config/esbgm/config.yaml` y al botón EXIT de
`arcade-control.sh` (`pkill -9 -f heroic` — mata todo el árbol de procesos de Electron/bwrap, el
string "heroic" aparece en el path de `--user-data-dir` de cada subproceso aunque no esté en su
nombre corto), mismo patrón que cualquier otro emulador.

No se hizo backup de `~/.var/app/com.heroicgameslauncher.hgl/` (config/sesión de Heroic) a
propósito — ahí vive el login de Epic/GOG entre otras cosas, mismo criterio que con las credenciales
de ScreenScraper (sección 8): no vale la pena el riesgo de guardar tokens de sesión en el repo.
Reloguearse a mano después de una reconstrucción.

**Gotcha grande — GameMode cuelga los lanzamientos en este kiosko, desactivarlo globalmente.**
Este kiosko no corre una sesión de escritorio completa (no hay `xdg-desktop-portal`), así que
GameMode (`useGameMode`, activado por default en Heroic) intenta registrar el juego vía D-Bus con
`org.freedesktop.portal.Desktop` y **nunca lo encuentra** — cada intento tarda **120 segundos en
tirar timeout** antes de reintentar, y se vieron 4+ reintentos seguidos en un solo lanzamiento (varios
minutos perdidos antes de que el juego arranque, o directamente nunca llega a arrancar). Confirmado
con Wonder Boy: The Dragon's Trap tanto en un intento que **sí llegó a correr** (bien lento) como en
otro que **nunca arrancó** — mismo log de errores de D-Bus/GameMode en ambos casos, solo cambia
cuánto tarda en darse por vencido.

**Fix aplicado — desactivado globalmente**, no hace falta tocarlo juego por juego
(`~/.var/app/com.heroicgameslauncher.hgl/config/heroic/config.json`, con Heroic cerrado):
```bash
sed -i 's/"useGameMode": true,/"useGameMode": false,/' \
  ~/.var/app/com.heroicgameslauncher.hgl/config/heroic/config.json
```
Si algún juego ya instalado tiene su propio override a `true` (config per-juego pisa el default),
desactivarlo también desde Heroic: click derecho → Settings → General → "Use GameMode".

**Gotcha relacionado: un juego puede quedar en "Playing" para siempre aunque ya se haya cerrado
solo.** Pasó en el caso donde el juego sí corrió: su propio log (`<carpeta del juego>/exe64/*.log` o
similar, buscar `find <carpeta> -iname '*.log'`) mostraba que cargó bien, llegó a la pantalla de
título, y se cerró limpio (`App close()` / sin errores) — pero el proceso wrapper de `umu`/GE-Proton
(`umu --verb=waitforexitandrun`) no detectó esa salida y quedó colgado indefinidamente, así que
Heroic seguía mostrando "Playing". Con `useGameMode=false` este caso puntual debería ser menos
frecuente (una fuente de cuelgues menos en el medio), pero si vuelve a pasar, el fix manual es matar
el wrapper a mano (confirmar primero con el log propio del juego que realmente terminó, no asumir):
```bash
pkill -9 -f umu_run.py
pkill -9 -f 'GE-Proton'
pkill -9 -f gamemoderun
```

## 5.6 Steam (juegos nativos / Proton)

`steam:i386` de Debian (`/usr/games/steam`), instalación en `~/.steam/debian-installation/`
(**≈41 GB**, en el SSD, no en el HDD). Juegos instalados a 2026-12: Capcom Arcade Stadium, Cuphead,
FIGHTING EX LAYER, Stumble Guys, Super Street Fighter IV - Arcade Edition, más `Proton -
Experimental` y los runtimes `SteamLinuxRuntime_sniper` / `_4`.

Se lanzan desde ES-DE con `.desktop` en `/mnt/hdd/roms/emulators/` que solo llaman a Steam por
ID (los genera el propio Steam con "Crear acceso directo"):
```ini
[Desktop Entry]
Name=FIGHTING EX LAYER
Exec=steam steam://rungameid/871200
Icon=steam_icon_871200
Type=Application
```
Además está el sistema `steam` de ES-DE (`/mnt/hdd/roms/steam/`, `Steam.steam` + `steam.sh`).
El botón EXIT ya mata `steam` (sección 5) y `esbgm` ya lo reconoce (sección 7.5).

Al migrar a otra máquina conviene copiar `~/.steam` entero (más rápido que re-bajar todo);
`steamapps/shadercache` (≈6 GB) se puede excluir, se regenera solo. La sesión de Steam puede pedir
re-login/Steam Guard en la máquina nueva.

## 5.7 Otros juegos de Windows agregados (2026-10/11)

En `/mnt/hdd/roms/windows/`, junto a SORRv52 y Ori: `Contra Operation Galuga`,
`TMNT - Shredder's Revenge` (y la carpeta del repack de instalación `[FitGirl Repack]`, que se
puede borrar una vez instalado) y `Terminator 2D - NO FATE`. **Todavía no tienen `.desktop`
propio** — para que aparezcan como juego lanzable en ES-DE, crear uno con el mismo patrón de la
sección 5.2.1 (`cd` a su carpeta + `twin-gamepad-axis-swap.py` + `wine <exe>`). Ejecutables:
`ContraOG.exe`, y los que correspondan en las carpetas de TMNT/T2 (`find <carpeta> -maxdepth 1
-iname '*.exe'`).

## 5.8 Restos sin uso (no restaurar)

Detectados en la auditoría de 2026-12, quedan documentados para no confundirlos con algo necesario:
- `~/.local/share/applications/spartanport.desktop` + `~/.local/share/spartanport/` (port de PC
  de God of War III): el AppImage al que apunta (`~/roms2/gow3/`) ya no existe.
- `~/.local/share/applications/Game Menu Daemon.desktop` → `~/scripts/game-menu-daemon.sh`, que no
  existe.
- `/mnt/hdd/roms/wii/` vacío (los saves de Dolphin del core de RetroArch sí existen, en
  `~/.config/retroarch/saves/dolphin-emu/`).
- `~/ES-DE/`, `~/no_usado/`, `~/backup_arcade/`, `arcade_backup_*.tar.gz` y
  `arcade-config-backup-*.tar.gz` en `~/`, `ES-DE_x64.AppImage_*.OLD`.
- `ollama` (`/usr/local/bin/ollama`, servicio deshabilitado).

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

### 7.6 Volumen del USB en 0% al arrancar (no es un reseteo random)

Salida de audio real: **USB Audio and HID Analog Stereo** (no la HDMI — confirmar cuál es la activa
con `wpctl status`, puede haber cambiado del setup original con TV por HDMI documentado más arriba
en esta sección; a la fecha de esta nota es el USB). El volumen arrancaba en 0% en cada boot —
causa real: WirePlumber **recuerda y restaura fielmente** el último volumen guardado en su estado
persistente, y ese estado tenía guardado 0. No hay nada reseteándolo activamente, es que quedó
guardado así en algún momento. Confirmar/arreglar:
```bash
wpctl status                    # buscar el sink con * (default) y su vol
wpctl set-volume <id> 0.60      # id del sink "USB Audio and HID Analog Stereo"
```
Esto actualiza automáticamente `~/.local/state/wireplumber/default-routes` (persiste solo, no hay
que tocar el archivo a mano). El valor ahí adentro se ve distinto al que muestra `wpctl` (ej. `0.60`
en `wpctl` puede guardarse como `~0.216` en el archivo) — es la curva cúbica de volumen que usa
PipeWire internamente, no un bug ni una unidad distinta. Verificado que sobrevive a un
`systemctl --user restart wireplumber` (equivalente a lo que pasa en cada boot real).

Si el dispositivo default alguna vez no es el correcto, forzarlo (queda guardado igual de persistente
en `~/.local/state/wireplumber/default-nodes`):
```bash
wpctl set-default <id>
```

## 8. Restaurar configuración desde backup

Este repo mantiene backups periódicos de configuración generados por
`.arcade-create-config-backup.sh` (los archivos `.arcade-*.sh` son scripts de mantenimiento, no
config del arcade en sí). El más reciente:

```
backups/arcade-config-backup-20260825-132843.tar.gz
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

## 10.5 Acceso remoto (NoMachine)

Paquete `nomachine` (v9.6.3) ya instalado — viene en `packages-manual.txt`. El servicio
(`nxserver.service`) está **deshabilitado por default, a propósito** (no se deja expuesto
permanentemente). Para probar algo de forma remota (por ejemplo, verificar visualmente un fix sin
estar físicamente en el gabinete):
```bash
sudo systemctl start nxserver      # solo para esta sesión, no persiste al reiniciar
```
Para dejarlo habilitado permanentemente (no es el estado por defecto de esta máquina):
```bash
sudo systemctl enable --now nxserver
```
Conectar con el cliente NoMachine a la IP de la máquina (puerto default 4000).

## 10.6 Notas de red / DNS

Dos problemas de resolución de nombres encontrados en esta sesión, ninguno relacionado con la
config de la propia arcade:

**Hostname local `arcade`/`arcade.local` intermitente.** El DNS externo configurado en la red (visto
como `94.140.14.14`, AdGuard) falló varias veces durante la sesión sin causa clara. `ping` cae solo
a mDNS (`arcade.local`) pero `ssh`/`scp` en Windows no siempre lo hacen automáticamente. Fallback más
confiable: usar la IP directa de la máquina en la red local (verificar con
`ping -4 arcade.local` desde Windows, o `ip a` / el router). Al usar una IP nueva por primera vez,
`ssh` pide aceptar la host key — es la misma máquina, `-o StrictHostKeyChecking=accept-new` para no
frenar en el prompt.

**`richwhitehouse.com` (BigPEmu/BigInstinct) bloqueado por DNS del ISP.** Resuelve a `127.9.9.9`
("walledgardenloopback.telefonica" en el PTR) contra el DNS del router — no es un bloqueo de
Pi-hole/AdGuard local, es un walled garden a nivel ISP (Telefónica) para ese dominio específico, sin
razón aparente (el sitio es benigno). Un DNS público externo sí resuelve la IP real:
```bash
dig @1.1.1.1 +short www.richwhitehouse.com    # o @8.8.8.8
```
Con la IP real en mano, bypasear el DNS local para esa descarga puntual con `curl --resolve`
(no requiere tocar `/etc/hosts` ni `/etc/resolv.conf`):
```bash
curl --resolve www.richwhitehouse.com:443:<IP> -L -o archivo.tar.gz 'https://www.richwhitehouse.com/...'
```
La IP puede cambiar con el tiempo (hosting compartido) — volver a resolver con `dig` si el `curl`
empieza a fallar.

## 10.7 VNC (x11vnc) y Sunshine

**`x11vnc.service` está habilitado** (`/etc/systemd/system/x11vnc.service`, copia en
`files/etc/systemd/system/`): comparte la pantalla real `:0` por VNC en el puerto 5900, con la
contraseña de `~/.vnc/passwd` (`~/.vnc` es symlink a `~/.config/tigervnc`). Sirve para ver/controlar
el kiosko desde otra PC sin NoMachine.

**`sunshine.service`** (host de streaming tipo Moonlight) existe pero está **deshabilitado**. Para
usarlo: `sudo systemctl start sunshine` (UI web en `https://<ip>:47990`).

## 10.8 udev: symlinks fijos por jugador

`/etc/udev/rules.d/99-arcade-controllers.rules` (copia en `files/etc/udev/rules.d/`):
```
SUBSYSTEM=="input", KERNEL=="event*", KERNELS=="1-3", SYMLINK+="input/player1"
SUBSYSTEM=="input", KERNEL=="event*", KERNELS=="1-4", SYMLINK+="input/player2"
```
Crea `/dev/input/player1` y `/dev/input/player2` según el **puerto USB físico** (no según el orden
en que se detectan). ⚠️ Los números de puerto (`1-3`, `1-4`) dependen de la placa: en otra máquina
hay que averiguarlos con los controles enchufados y reescribir la regla:
```bash
for d in /dev/input/by-id/*Twin*event*; do udevadm info -q path -n "$d"; done
# buscar el segmento "usb1/1-X/" → KERNELS=="1-X"
sudo udevadm control --reload-rules && sudo udevadm trigger
```

## 11. Verificación post-reconstrucción

- [ ] `uname -a` → kernel Debian 13 arrancando
- [ ] `lsblk -f` → `/mnt/hdd` montado, ROMs visibles en `/mnt/hdd/roms`
- [ ] Reinicio en frío → llega solo a ES-DE sin login manual
- [ ] `wpctl status` → sink por defecto es "USB Audio and HID Analog Stereo" al ~60% (sección 7.6;
  confirmar cuál es la salida real antes de asumir HDMI o USB, puede haber cambiado el hardware)
- [ ] `cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor` → `performance` todos
- [ ] `bluetoothctl info D1:9A:2C:37:DD:C2` → `Trusted: no`
- [ ] Jugar ~30 min con música de fondo → sin cortes de audio
- [ ] Samba visible desde otra máquina (`\\ARCADE\share`, `\\ARCADE\es-de`, `\\ARCADE\daniel`)
- [ ] Botones físicos (RP2040) responden vía `arcade-control.sh`
- [ ] Sistema "Atari Jaguar" visible en ES-DE, BigPEmu arranca una ROM de prueba
- [ ] Sistema "Killer Instinct 1 & 2" visible en ES-DE con el logo/nombre custom (no dice "ARCADE")
- [ ] 2 jugadores en Street of Rage Remake, direccional correcto en ambos controles
- [ ] "Ori and the Will of the Wisps" abre y corre bien desde Emulators (ejemplo Wine moderno + DXVK)
- [ ] "Heroic Games Launcher" abre desde Emulators, direccional de la palanca correcto en su UI
      (sin el grab exclusivo del joystick virtual, queda duplicado — sección 5.2.1/5.5)
- [ ] `ls -l /dev/input/player1 /dev/input/player2` → existen los dos (sección 10.8)
- [ ] Un juego de Steam (ej. FIGHTING EX LAYER) abre desde Emulators
- [ ] `systemctl is-active x11vnc` → `active`, y se puede conectar por VNC al puerto 5900

## 12. Clonar el arcade a una segunda máquina (`clone-to-arcade2.sh`)

Para armar una copia (arcade2) sin rehacer todo a mano. El script **se corre en la máquina nueva**
y trae todo desde el arcade original por la red (SSH + rsync), así que alcanza con que estén en el
mismo wifi. Es re-ejecutable por pasos: si algo se corta, se vuelve a correr el mismo paso y rsync
retoma donde quedó.

**Caso previsto: el HDD de ROMs se mueve físicamente al arcade2.** Por eso las ROMs no viajan por
la red; el `fstab` del arcade2 usa el mismo UUID del HDD (es el mismo disco), con `nofail` para
que arranque igual mientras el disco no esté conectado. Lo que sí viaja es lo que está en el SSD
(≈85 GB después de exclusiones, incluidos `~/roms2` 37 GB y Steam 41 GB) — por wifi, del orden de
2-4 h. Si se puede, un cable Ethernet entre el arcade2 y el router lo acelera mucho.

### Pasos

1. **Instalar Debian 13 netinst amd64** en arcade2 (`debian-13.x.x-amd64-netinst.iso` de
   debian.org, grabado con Rufus/balenaEtcher):
   - Usuario **`daniel`** (las rutas `/home/daniel/...` están hardcodeadas en todos lados), hostname
     **`ARCADE2`**.
   - Contraseña de root **vacía** → así el instalador le da `sudo` a daniel directamente.
   - En "Software selection": desmarcar todo el escritorio, dejar solo **SSH server** + utilidades
     estándar (el script instala después exactamente los paquetes del arcade). Si quedó marcado
     el escritorio, el paso `match` purga lo que el arcade no tiene (GNOME completo, LibreOffice,
     Evolution...).
   - Con el HDD de ROMs **desconectado** durante la instalación, para no formatearlo por error.
2. Desde la PC: `scp clone-to-arcade2.sh daniel@arcade2:~/` (o copiarlo en un USB).
3. En arcade2: `chmod +x clone-to-arcade2.sh && ./clone-to-arcade2.sh`
   (corre todos los pasos: `keys apt extras etc match home finalize`; se pueden pasar sueltos, ej.
   `./clone-to-arcade2.sh home`). Si `arcade` no resuelve: `SRC=daniel@192.168.0.195 ./clone-to-arcade2.sh`.
   El paso `keys` pide la contraseña del arcade una vez (y la de sudo del arcade si hay que
   instalarle `rsync`, que no venía instalado).
   Si al instalar se le puso contraseña a root, `daniel` **no** queda en `sudo`. Arreglarlo antes
   (desde la PC; `su -` con guion, si no el PATH de root no incluye `/usr/sbin` y falla `usermod`):
   ```powershell
   ssh -t daniel@arcade2 "su - -c 'usermod -aG sudo daniel && echo \"daniel ALL=(ALL) NOPASSWD:ALL\" > /etc/sudoers.d/90-clone-temp && chmod 440 /etc/sudoers.d/90-clone-temp'"
   ```
   (el `NOPASSWD` es para que el script corra desatendido; borrar
   `/etc/sudoers.d/90-clone-temp` al terminar).
   Para que no dependa de la sesión SSH, lanzarlo desacoplado y seguir el log:
   `setsid nohup ./clone-to-arcade2.sh > ~/clone.log 2>&1 < /dev/null &` + `tail -f ~/clone.log`.
4. Apagar el arcade original, **pasar el HDD** al arcade2, arrancar y correr **`~/activar-hdd.sh`**
   (lo crea el paso `etc`): monta `/mnt/hdd` y recién ahí activa en `fstab` los bind mounts de
   `~/roms2` (`fbneo`, `x68000`), que quedan comentados con `#BIND` mientras el HDD no está.

**Gotchas encontrados en el primer clonado (2026-12, arcade2):**
- **Suspensión:** al instalar los paquetes de escritorio arranca `gdm3`, y su greeter suspende la
  máquina a los ~20 min sin uso → se cortó el wifi en plena instalación. El script ahora enmascara
  `sleep/suspend/hibernate.target`, pone `logind` en `ignore` (`/etc/systemd/logind.conf.d/90-arcade-no-sleep.conf`)
  y apaga gdm3/lightdm antes y después de instalar. arcade2 queda **siempre encendido**.
- **Headers de kernel viejos:** `apt-mark showmanual` del arcade incluye
  `linux-headers-6.12.73+deb13-amd64`, que ya no existe en el repo y hacía fallar el `apt install`
  en bloque. El script filtra los `linux-(image|headers)-<versión>`; los metapaquetes traen el actual.
- **Hardware distinto:** arcade2 es AMD (Ryzen 3 5400U, Radeon Vega, 16 GB) y el arcade es Intel N95.
  El script detecta GPU AMD e instala `firmware-amd-graphics`, `xserver-xorg-video-amdgpu`,
  `mesa-va-drivers` y Vulkan/GL i386. Cemu guarda el UUID de la GPU en `settings.xml`: si no arranca
  o usa la GPU equivocada, re-elegirla en Options → Graphics.
- `arcade` no resuelve por nombre desde un Debian recién instalado (sin mDNS): usar
  `SRC=daniel@<ip del arcade>`.
- **Steam:** el paso `home` copia cliente, login, `userdata` y `compatdata` (prefijos Proton con
  saves locales), pero **no los juegos** (`steamapps/common` + `appmanifest_*.acf`, ~30 GB): se
  reinstalan desde Steam y reusan su `compatdata`. Copia total del home: ~60 GB.
- **Velocidad:** wifi → wifi por el mismo AP de 5 GHz dio ~6-7 MB/s (≈2,5 h para el home). El
  cuello de botella es el wifi del arcade original (RTL8821CE 1x1, señal 62%). En arcade2 la ruta
  por defecto se fuerza a wifi (`ipv4.route-metric 50` en `CASA-ALT`, 700 en el cable) porque su
  cable va a un router de 2.4 GHz más lento.
- **Progreso en la pantalla del arcade:** `tools/clone-osd.sh` + `tools/clone-osd-gtk.py` (barra
  encima de ES-DE con GB copiados, velocidad y tiempo restante). Ojo: `yad --on-top` queda debajo
  de ES-DE en fullscreen con Openbox; hace falta una ventana POPUP (override-redirect) de GTK.
- **HDD por adaptador USB-SATA (UGREEN):** mismo UUID → el `fstab` funciona igual; timeout de
  montaje subido a 30 s (USB se detecta más tarde). `~/activar-hdd.sh` además desactiva el
  autosuspend USB de ese adaptador (regla udev `90-arcade-hdd-usb-no-autosuspend.rules`) y muestra
  si negoció `uas` y USB 3.0 (5000 Mbps). Usar un puerto azul.
- **Comparación final arcade vs arcade2** (servicios, timers, crons, `/etc` archivo por archivo con
  md5, paquetes): de ahí salió el paso `match`. Diferencias que encontró:
  - arcade2 arrancaba en `graphical.target`; el arcade usa **`multi-user.target`** (consola → tty1
    autologin → `startx` → openbox + ES-DE, nunca un escritorio). `no_sleep()` ahora lo fija.
  - 144 paquetes de más (`task-gnome-desktop` del instalador) y servicios que en el arcade están
    deshabilitados (cups, cups-browsed, ModemManager, input-remapper, samba-ad-dc, winbind).
    `/etc/xdg/autostart/input-remapper-autoload.desktop` se borra: openbox lo ejecutaría.
  - Archivos de `/etc` cambiados a mano en el arcade: `lightdm.conf` (autologin),
    `X11/default-display-manager`, `ImageMagick-7/policy.xml`, `plymouth/plymouthd.conf`,
    `modprobe.d/bluetooth.conf` (`disable_ertm=1`) y `modprobe.d/xpadneo.conf`.
  - Pantalla de arranque: tema plymouth **`aurorav1`** (`/usr/share/plymouth/themes/aurorav1`) y
    `GRUB_CMDLINE_LINUX_DEFAULT="quiet splash loglevel=0 systemd.show_status=false"`.
  - **xpadneo** (Xbox por Bluetooth, DKMS en `/usr/src/hid-xpadneo-v0.11-pre-1-ge159faa`): ⚠️ en el
    arcade está compilado solo para el kernel 6.12.73 y el que corre es 6.12.74 → **no carga**.
    Arreglo en el arcade: `sudo apt install linux-headers-amd64 && sudo dkms autoinstall`. En
    arcade2 se compila con `linux-headers-amd64`, así DKMS lo rehace en cada kernel nuevo.
  - Sunshine (misma versión, bajada de GitHub) y NoMachine (`.deb` de `~/Downloads` del arcade):
    instalados y **deshabilitados**, igual que en el arcade.
  - Queda distinto a propósito: `ollama` (sin uso), sleep enmascarado, config wifi propia, binds
    de `roms2` comentados hasta conectar el HDD, kernel más nuevo en arcade2.
  - No se pudo comparar (requiere sudo en el arcade): `crontab` de root, `/etc/sudoers`,
    `/etc/polkit-1/rules.d`.
- **Gotcha `pkill -f` por SSH:** `ssh host 'pkill -f patrón'` se mata a sí mismo si el patrón
  aparece en la línea de comando del propio `bash -c` remoto (exit 255 sin salida). Usar
  `pkill -f "[p]atrón"` o anclar con `^/bin/bash /ruta/script`.
5. Pendientes manuales que el script no puede hacer:
   - `sudo smbpasswd -a daniel` (sección 9).
   - Ajustar la regla udev a los puertos USB de la placa nueva (sección 10.8).
   - Volumen y salida de audio por defecto (sección 7.6) — puede ser otro dispositivo.
   - Re-emparejar controles Bluetooth (sección 10).
   - Steam / Heroic pueden pedir re-login.
   - Si los botones físicos usan otro RP2040: `rp2040zero.py` de este repo.
6. Checklist de la sección 11.

### Qué copia y qué no

| Copia | No copia (a propósito) |
|---|---|
| Paquetes manuales (`apt-mark showmanual`) + `sources.list` + i386 | `fstab` completo (UUIDs de `/`, EFI y swap son de cada máquina) |
| Heroic (flatpak, reinstalado de Flathub); `sunshine` + `nomachine` (deshabilitados) | `ollama` |
| Cores libretro, `Skyscraper`, wrapper `emulationstation`, symlink `cemu` | `~/.cache`, shadercache de Steam |
| Líneas de `fstab` del HDD + bind mounts de `roms2` | `~/.ssh` (identidad propia de cada máquina; sí agrega tus `authorized_keys`) |
| Autologin, udev, `cpu-performance`, `x11vnc`, `sunshine` unit, `smb.conf` | Backups viejos, `~/no_usado`, `~/ES-DE`, AppImages `.OLD`, `ollama` |
| **Todo `/home/daniel`** (configs, `.wine`, Steam, Heroic, `roms2`, saves, ES-DE, `es-bgm` parcheado) | Contraseña de Samba, pairing Bluetooth |
