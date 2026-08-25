#!/bin/bash

KEY="$1"

echo "$(date) KEY: $KEY" >> ~/arcade.log

# detectar qué está corriendo
if pgrep -f retroarch > /dev/null; then
    EMU="retroarch"
elif pgrep -f pcsx > /dev/null; then
    EMU="pcsx2"
elif pgrep -f cemu > /dev/null; then
    EMU="cemu"
elif pgrep -f biginstinct > /dev/null; then
    EMU="biginstinct"
elif pgrep -f oriwotw > /dev/null; then
    EMU="oriwotw"
elif pgrep -f heroic > /dev/null; then
    EMU="heroic"
else
    EMU="none"
fi

echo "EMU: $EMU" >> ~/arcade.log

case "$KEY" in

    EXIT)
        pkill -9 -f retroarch
        pkill -9 -f pcsx
        pkill -9 -f cemu
        pkill -9 -f steam
        pkill -9 -f biginstinct
        pkill -9 -f oriwotw
        pkill -9 -f heroic

        # Ask wineserver to tear down the whole Windows session cleanly
        # (game exe + services.exe/explorer.exe/svchost.exe/etc all at
        # once) instead of SIGKILLing wineserver directly, which leaves
        # those helper processes orphaned and can freeze the screen.
        timeout 3 wineserver -k -w 2>/dev/null

        pkill -9 wineserver
        pkill -9 -f wine64-preloader
        pkill -9 -f wine-preloader
        pkill -9 wine
        pkill -9 -f services.exe
        pkill -9 -f explorer.exe
        pkill -9 -f svchost.exe
        pkill -9 -f plugplay.exe
        pkill -9 -f rpcss.exe
        pkill -9 -f winedevice.exe

        sleep 1

        if ! pgrep -f "ES-DE_x64.AppImage" > /dev/null; then
            /home/daniel/Applications/ES-DE_x64.AppImage --home /home/daniel/.emulationstation &
            sleep 2
        fi

        wmctrl -a "ES-DE" 2>/dev/null
        ;;

    RESET)
        case "$EMU" in
            retroarch)
                xdotool key F1
                ;;
            pcsx2)
                xdotool key F9
                ;;
            cemu)
                xdotool key Ctrl+r
                ;;
        esac
        ;;

    PAUSE)
        case "$EMU" in
            retroarch)
                xdotool key p
                ;;
            pcsx2)
                xdotool key Pause
                ;;
            cemu)
                xdotool key Pause
                ;;
        esac
        ;;

esac
