#!/usr/bin/env python3
"""
Mirrors both "Twin USB Gamepad" ports (vendor 0810:e001) into virtual
joysticks with the X/Y axes swapped and Y inverted.

Why: this specific device reports its D-pad backwards relative to the
Wii U Pro Controller / DirectInput convention (X and Y swapped, and Y
also inverted), which only actually matters for Street of Rage Remake
under Wine -- neither winecfg's Controllers tab, the classic Wine
DirectInput registry axis override (HKCU\\Software\\Wine\\DirectInput\\
Joysticks\\<name>\\Axes), nor its Game Controllers test panel (joy.cpl,
no calibration option in this Wine build) had any effect (SDL2-backed
dinput ignores the old registry override), so the fix happens one level
down: private virtual devices with the axes already corrected. Wine
(SDL2-backed dinput) can be pointed away from the real devices with
SDL_GAMECONTROLLER_IGNORE_DEVICES, but Electron/Chromium (Heroic
Games Launcher) reads raw evdev directly and ignores that env var
entirely -- with both devices present it registers both the real
(wrong-axis) and virtual (corrected) input at once, e.g. stick up
firing as "up + right" simultaneously. So this script grabs each real
device exclusively (EVIOCGRAB) while running: nothing else, including
ES-DE, sees the real device's events until this process exits -- only
the corrected virtual one is visible. That's fine in practice since
ES-DE isn't focused while a game/launcher using this script is open.

Mirrors both player 1 and player 2 ports in one process (one thread per
port) so a single background daemon + kill covers 2-player local co-op.

Usage: run in the background for the duration of the game, kill on exit.
"""
import sys
import threading
import evdev
from evdev import UInput, AbsInfo, ecodes

REAL_VENDOR = 0x0810
REAL_PRODUCT = 0xE001
VIRTUAL_VENDOR = 0x0810
# Distinct per player, and distinct from the real 0xE001, so each can be
# targeted separately if ever needed.
VIRTUAL_PRODUCTS = {
    "14.0-3/input0": 0xE0A1,  # player 1
    "14.0-4/input0": 0xE0A2,  # player 2
}


def find_real_devices():
    found = {}
    for path in evdev.list_devices():
        dev = evdev.InputDevice(path)
        if dev.info.vendor == REAL_VENDOR and dev.info.product == REAL_PRODUCT:
            for suffix in VIRTUAL_PRODUCTS:
                if dev.phys.endswith(suffix):
                    found[suffix] = dev
    return found


def mirror(real, virtual_product, label):
    caps = real.capabilities(absinfo=True)
    button_codes = caps.get(ecodes.EV_KEY, [])
    abs_caps = dict(caps.get(ecodes.EV_ABS, []))
    x_info = abs_caps[ecodes.ABS_X]
    y_info = abs_caps[ecodes.ABS_Y]

    virtual_events = {
        ecodes.EV_KEY: button_codes,
        ecodes.EV_ABS: [
            (ecodes.ABS_X, AbsInfo(value=127, min=x_info.min, max=x_info.max,
                                    fuzz=0, flat=x_info.flat, resolution=0)),
            (ecodes.ABS_Y, AbsInfo(value=127, min=y_info.min, max=y_info.max,
                                    fuzz=0, flat=y_info.flat, resolution=0)),
        ],
    }

    real.grab()

    with UInput(virtual_events, name=f"Twin USB Gamepad (axis-fixed {label})",
                vendor=VIRTUAL_VENDOR, product=virtual_product, version=0x0110) as virtual:
        print(f"twin-gamepad-axis-swap[{label}]: mirroring {real.path} -> {virtual.device.path} (grabbed)",
              file=sys.stderr)
        for event in real.read_loop():
            if event.type == ecodes.EV_ABS and event.code == ecodes.ABS_X:
                # Real X becomes virtual Y (up/down) -- inverted: up/down
                # came out backwards with a straight passthrough.
                inverted = x_info.max - (event.value - x_info.min)
                virtual.write(ecodes.EV_ABS, ecodes.ABS_Y, inverted)
            elif event.type == ecodes.EV_ABS and event.code == ecodes.ABS_Y:
                virtual.write(ecodes.EV_ABS, ecodes.ABS_X, event.value)
            elif event.type == ecodes.EV_SYN:
                virtual.syn()
            else:
                virtual.write(event.type, event.code, event.value)


def main():
    devices = find_real_devices()
    if not devices:
        print("twin-gamepad-axis-swap: no real devices found", file=sys.stderr)
        sys.exit(1)

    labels = {"14.0-3/input0": "player1", "14.0-4/input0": "player2"}
    threads = []
    for suffix, real in devices.items():
        t = threading.Thread(
            target=mirror,
            args=(real, VIRTUAL_PRODUCTS[suffix], labels[suffix]),
            daemon=True,
        )
        t.start()
        threads.append(t)

    for t in threads:
        t.join()


if __name__ == "__main__":
    main()
