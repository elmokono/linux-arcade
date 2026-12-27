#!/bin/bash
# Muestra el progreso del clonado ARCADE -> ARCADE2 en la pantalla del arcade (encima de ES-DE).
# Lee el log del script en arcade2 por SSH cada 5 s y escribe /tmp/clone-status, que muestra
# tools/clone-osd-gtk.py (ventana POPUP encima de ES-DE; yad --on-top queda DEBAJO del fullscreen).
# Uso en el arcade: setsid nohup ~/clone-osd.sh & DISPLAY=:0 setsid nohup python3 ~/clone-osd-gtk.py &
# TOTAL hay que recalcularlo si cambian las exclusiones del paso home.
export DISPLAY=:0 XAUTHORITY=/home/daniel/.Xauthority
A2=daniel@192.168.0.180
TOTAL=59890000000   # bytes a copiar del home (calculado con las mismas exclusiones del script)

out() { printf "%s\n%s\n" "$1" "$2" > /tmp/clone-status.tmp && mv /tmp/clone-status.tmp /tmp/clone-status; }
human() { awk -v b="$1" 'BEGIN{ if(b>=1e9) printf "%.1f GB", b/1e9; else printf "%.0f MB", b/1e6 }'; }
hms() { local s=$1; printf "%dh %02dm" $((s/3600)) $(((s%3600)/60)); }

feed() {
    while true; do
        log=$(ssh -o BatchMode=yes -o ConnectTimeout=5 "$A2" 'grep -a "==> " ~/clone.log | tail -1; tail -c 3000 ~/clone.log' 2>/dev/null \
              | tr '\r' '\n' | sed 's/\x1b\[[0-9;]*m//g')
        if [ -z "$log" ]; then out 0 "Clonado: sin conexión con ARCADE2, reintentando..."; sleep 5; continue; fi
        step=$(printf '%s\n' "$log" | grep '^==> ' | tail -1 | sed 's/^==> //')
        prog=$(printf '%s\n' "$log" | grep -E '^ *[0-9,]+ +[0-9]+% ' | tail -1)
        if printf '%s\n' "$log" | grep -q '^==> Listo:'; then
            out 100 "DONE✔ Clonado ARCADE → ARCADE2 terminado"; exit 0
        fi
        case "$step" in
            rsync\ de\ /home*)
                bytes=$(echo "$prog" | awk '{gsub(",","",$1); print $1+0}')
                speed=$(echo "$prog" | awk '{print $3}')
                pct=$(awk -v b="$bytes" -v t="$TOTAL" 'BEGIN{p=int(b*100/t); if(p>99)p=99; print p}')
                bps=$(echo "$speed" | awk '/kB\/s/{print $1*1e3} /MB\/s/{print $1*1e6} /GB\/s/{print $1*1e9}')
                eta=""
                if [ -n "$bps" ] && awk -v x="$bps" 'BEGIN{exit !(x>0)}'; then
                    rem=$(awk -v b="$bytes" -v t="$TOTAL" -v s="$bps" 'BEGIN{r=(t-b)/s; if(r<0)r=0; print int(r)}')
                    eta=" · faltan ~$(hms "$rem")"
                fi
                P=$pct
                out "$P" "Clonando a ARCADE2 — copiando home: $(human "$bytes") de $(human $TOTAL) ($pct%) · $speed$eta"
                ;;
            "")
                out 0 "Clonando a ARCADE2 — iniciando..." ;;
            *)
                p=$(echo "$prog" | awk '{gsub("%","",$2); print $2+0}')
                :
                if [ -n "$prog" ] && [[ "$step" == Cores* ]]; then
                    out 0 "Clonando a ARCADE2 — preparando: $step ($p%) · después: copia del home (~60 GB)"
                else
                    out 0 "Clonando a ARCADE2 — preparando: $step · después: copia del home (~60 GB)"
                fi ;;
        esac
        sleep 5
    done
}

feed
