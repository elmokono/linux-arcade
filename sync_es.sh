#!/bin/bash

ROM_ROOT="/mnt/hdd/roms"
ES_ROOT="$HOME/.emulationstation/ES-DE"

echo "======================================"
echo " Sync + Media + Convert JPG pipeline"
echo "======================================"

# 🔍 Check ImageMagick
if ! command -v mogrify &> /dev/null; then
    echo "❌ ImageMagick NO está instalado"
    echo "👉 Instalalo con: sudo apt install imagemagick"
    exit 1
fi

echo "✅ ImageMagick OK"

# 🚀 SYNC
echo "=== Sincronizando gamelists y media ==="

for system_path in "$ROM_ROOT"/*; do
    [ -d "$system_path" ] || continue

    system_name=$(basename "$system_path")
    echo "Procesando: $system_name"

    # ---- GAMELIST ----
    if [ -f "$system_path/gamelist.xml" ]; then
        mkdir -p "$ES_ROOT/gamelists/$system_name"
        rsync -au "$system_path/gamelist.xml" "$ES_ROOT/gamelists/$system_name/"
        echo "  ✔ gamelist.xml OK"
    fi

    # ---- MEDIA DESTINO ----
    DEST_MEDIA="$ES_ROOT/downloaded_media/$system_name"
    mkdir -p "$DEST_MEDIA"

    # ---- miximages ----
    if [ -d "$system_path/miximages" ]; then
        mkdir -p "$DEST_MEDIA/miximages"
        rsync -au "$system_path/miximages/" "$DEST_MEDIA/miximages/"
        echo "  ✔ miximages OK"
    fi

    # ---- screenshots ----
    if [ -d "$system_path/screenshots" ]; then
        mkdir -p "$DEST_MEDIA/screenshots"
        rsync -au "$system_path/screenshots/" "$DEST_MEDIA/screenshots/"
        echo "  ✔ screenshots OK"
    fi

done

# 🖼️ CONVERTIR PNG → JPG
echo "=== Convirtiendo PNG → JPG ==="

find "$ES_ROOT/downloaded_media" -type f -name "*.png" | while read -r file; do
    mogrify -format jpg -quality 85 "$file"
    echo "  ✔ Convertido: $file"
done

# 🧹 BORRAR PNG
echo "=== Eliminando PNG ==="

find "$ES_ROOT/downloaded_media" -type f -name "*.png" -delete

echo "======================================"
echo " ✅ TODO LISTO"
echo "======================================"

