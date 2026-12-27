#!/usr/bin/env python3
# Overlay de progreso del clonado encima de ES-DE. Ventana POPUP (override-redirect): el window
# manager no la gestiona, así que queda arriba de la ventana fullscreen y no roba foco ni input.
# Lee /tmp/clone-status (línea 1: porcentaje, línea 2: texto) que escribe clone-osd.sh.
import gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gtk, GLib, Gdk

STATUS = "/tmp/clone-status"
W, H = 1000, 74

css = b"""
window { background-color: rgba(10,10,20,0.88); border: 2px solid #7c5cff; border-radius: 10px; }
label { color: #ffffff; font-size: 17px; font-weight: bold; }
progressbar trough { min-height: 14px; background-color: #333344; border-radius: 7px; }
progressbar progress { min-height: 14px; background-color: #7c5cff; border-radius: 7px; }
"""
prov = Gtk.CssProvider(); prov.load_from_data(css)
Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), prov,
                                         Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

win = Gtk.Window(type=Gtk.WindowType.POPUP)
win.set_default_size(W, H)
scr = Gdk.Screen.get_default()
win.move((scr.get_width() - W) // 2, 12)
box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
box.set_margin_top(10); box.set_margin_bottom(12); box.set_margin_start(16); box.set_margin_end(16)
lbl = Gtk.Label(label="Clonando a ARCADE2..."); lbl.set_xalign(0)
bar = Gtk.ProgressBar()
box.pack_start(lbl, False, False, 0); box.pack_start(bar, False, False, 0)
win.add(box)
win.show_all()

def tick():
    try:
        with open(STATUS) as f:
            lines = f.read().splitlines()
        pct = float(lines[0]) if lines and lines[0].strip() else 0.0
        txt = lines[1] if len(lines) > 1 else ""
        bar.set_fraction(max(0.0, min(1.0, pct / 100)))
        lbl.set_text(txt)
        if txt.startswith("DONE"):
            lbl.set_text(txt[4:].strip())
            GLib.timeout_add_seconds(120, Gtk.main_quit)
    except Exception:
        pass
    gw = win.get_window()
    if gw:
        gw.raise_()   # por si ES-DE se re-apila encima
    return True

GLib.timeout_add_seconds(2, tick)
tick()
Gtk.main()
