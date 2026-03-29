# 🎮 Arcade Setup - Documentación Completa

## 🧠 Arquitectura General

```
ROMs → Scraper → XML + media → ES-DE → RetroArch → Core → Juego
```

---

## 📁 1. ROMS

**Ubicación principal:**

```
/mnt/hdd/roms/
```

**Estructura:**

```
/mnt/hdd/roms/ps2
/mnt/hdd/roms/psx
/mnt/hdd/roms/megadrive
...
```

✔ Contiene todos los juegos
✔ Fuente de datos para el scraper

---

## 🎮 2. EMULATIONSTATION (ES-DE)

### ❌ Instalación NO utilizada

```
~/ES-DE/
```

### ✔ Instalación activa

```
~/.emulationstation/ES-DE/
```

---

### 📂 Estructura importante

#### 🎯 Gamelists

```
~/.emulationstation/ES-DE/gamelists/<sistema>/gamelist.xml
```

Ejemplo:

```
gamelists/ps2/gamelist.xml
```

✔ Contiene metadata de juegos
✔ ES-DE SIEMPRE lee desde acá

---

#### 🖼️ Media

```
~/.emulationstation/ES-DE/downloaded_media/<sistema>/
```

Ejemplo:

```
downloaded_media/ps2/
 ├── miximages/
 └── screenshots/
```

✔ ES-DE usa `miximages` para mostrar imágenes

---

### 💣 Regla clave

```
ES-DE IGNORA:
❌ gamelist dentro de ROMs
❌ media fuera de downloaded_media
```

✔ Solo usa:

```
~/.emulationstation/ES-DE/
```

---

## ⚙️ 3. Script de sincronización

**Archivo:**

```
~/sync_es.sh
```

### 🧠 Función

Mueve automáticamente:

- gamelist.xml
- miximages
- screenshots

Desde:

```
/mnt/hdd/roms/<sistema>/
```

Hacia:

```
~/.emulationstation/ES-DE/
```

### 💥 Rol

```
Skyscraper → genera en ROMs
sync_es.sh → adapta a ES-DE
```

✔ Es el "pegamento" del sistema

---

## 🧰 4. Skyscraper

**Ubicación:**

```
~/skysource/skyscraper-3.7.7/
```

---

### 🔄 Flujo de uso

#### Scrape (descarga metadata)

```
Skyscraper -p ps2 -s screenscraper -i /mnt/hdd/roms/ps2
```

#### Generación (XML + media)

```
Skyscraper -p ps2 -i /mnt/hdd/roms/ps2
```

---

### 📦 Cache

```
~/.skyscraper/cache/<sistema>
```

✔ Acelera futuras ejecuciones

---

## 🎯 5. RetroArch

**Instalación:**

```
/usr/bin/retroarch
```

✔ Instalado vía APT (no Flatpak)

---

### 🧠 Cores

```
Descargados de https://buildbot.libretro.com/stable/1.22.2/linux/x86_64/ y copiados a /usr/lib/x86_64-linux-gnu/libretro/
```

Ejemplo:

```
genesisplusgx_libretro.so
```

---

### 💥 Compatibilidad

Se creó un symlink para compatibilidad con ES-DE:

```
genesis_plus_gx_libretro.so → genesisplusgx_libretro.so
```

---

## 🎮 6. Flujo de ejecución

Cuando se lanza un juego:

```
ES-DE
 → lee gamelist.xml
 → muestra miximage
 → ejecuta RetroArch
 → carga core
 → abre ROM
```

---

## 🎛️ 7. Controles e Input

### 🎮 Gamepads

- Twin USB Gamepad
- Usando SDL / evdev

---

### 🧠 Script Python

✔ Escucha botones
✔ Mata emuladores
✔ Devuelve foco a ES-DE

---

### 🤖 Hardware adicional

**RP2040 Zero**

Botones físicos:

- RESET
- EXIT
- PAUSE
- VOL+
- VOL-

✔ Emula teclado
✔ Envía teclas especiales (F13, Pause, End, etc.)

---

## 🧠 8. Problemas resueltos

✔ Conflicto evdev vs SDL
✔ ES-DE AppImage ignorando configs
✔ Doble instalación de ES
✔ Media no visible → uso de miximages
✔ gamelist mal ubicado
✔ cores no encontrados (Flatpak)
✔ incompatibilidad de nombres de cores

---

## 💣 Estado actual

```
✔ Sistema funcional
✔ Scraping operativo
✔ Media visible en ES-DE
✔ RetroArch correctamente configurado
✔ Controles físicos integrados
```

---

## 🚀 Flujo completo

```
[ROMS]
   ↓
[Skyscraper]
   ↓
[gamelist + media]
   ↓
[sync_es.sh]
   ↓
[ES-DE]
   ↓
[RetroArch]
   ↓
[Core]
   ↓
[Juego]
```

---

## 😏 Próximos pasos (opcional)

- Autostart del scraper (cron)
- Scraping paralelo (multi-thread real)
- Boot directo a ES-DE (modo consola)
- Watchdog de emuladores
- Shaders automáticos
- Estadísticas de uso

---

## 🏁 Conclusión

Este sistema funciona como una alternativa personalizada a soluciones tipo Batocera:

✔ Más control
✔ Más flexible
✔ Totalmente modular

---

🔥 Setup listo para evolucionar.
