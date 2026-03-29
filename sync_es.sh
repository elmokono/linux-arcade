#!/bin/bash

ROM_ROOT="/mnt/hdd/roms"
ES_ROOT="$HOME/.emulationstation/ES-DE"

echo "=== Migrando gamelists y media (sin carpeta media) ==="

for system_path in "$ROM_ROOT"/*; do
    [ -d "$system_path" ] || continue

    system_name=$(basename "$system_path")
    echo "Procesando: $system_name"

    # ---- GAMELIST ----
    if [ -f "$system_path/gamelist.xml" ]; then
        mkdir -p "$ES_ROOT/gamelists/$system_name"
        cp "$system_path/gamelist.xml" "$ES_ROOT/gamelists/$system_name/"
        echo "  ✔ gamelist.xml copiado"
    fi

    # ---- MEDIA DESTINO ----
    DEST_MEDIA="$ES_ROOT/downloaded_media/$system_name"
    mkdir -p "$DEST_MEDIA"

    # ---- miximages ----
    if [ -d "$system_path/miximages" ]; then
        mkdir -p "$DEST_MEDIA/miximages"
        cp -r "$system_path/miximages/"* "$DEST_MEDIA/miximages/" 2>/dev/null
        echo "  ✔ miximages copiadas"
    fi

    # ---- screenshots ----
    if [ -d "$system_path/screenshots" ]; then
        mkdir -p "$DEST_MEDIA/screenshots"
        cp -r "$system_path/screenshots/"* "$DEST_MEDIA/screenshots/" 2>/dev/null
        echo "  ✔ screenshots copiadas"
    fi

done

echo "=== Listo ==="
