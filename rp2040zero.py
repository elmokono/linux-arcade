import time
import board
import digitalio
import usb_hid
import neopixel

from adafruit_hid.keyboard import Keyboard
from adafruit_hid.keycode import Keycode
from adafruit_hid.consumer_control import ConsumerControl
from adafruit_hid.consumer_control_code import ConsumerControlCode

# HID
kbd = Keyboard(usb_hid.devices)
cc = ConsumerControl(usb_hid.devices)

# LED (WS2812 en GP16 normalmente)
pixel = neopixel.NeoPixel(board.GP16, 1)
pixel.brightness = 0.2

def set_color(r, g, b):
    pixel[0] = (r, g, b)

# botones
def make_btn(pin):
    b = digitalio.DigitalInOut(pin)
    b.switch_to_input(pull=digitalio.Pull.UP)
    return b

btn_exit = make_btn(board.GP0)
btn_reset = make_btn(board.GP2)
btn_pause = make_btn(board.GP4)
btn_vol_up = make_btn(board.GP6)
btn_vol_down = make_btn(board.GP8)

prev = {
    "exit": True,
    "reset": True,
    "pause": True,
    "vol_up": True,
    "vol_down": True
}

# color idle
set_color(0, 0, 0)

while True:

    # EXIT → rojo
    if not btn_exit.value and prev["exit"]:
        set_color(255, 0, 0)
        kbd.send(Keycode.SCROLL_LOCK)
        prev["exit"] = False
    elif btn_exit.value:
        prev["exit"] = True

    # RESET → amarillo
    if not btn_reset.value and prev["reset"]:
        set_color(255, 150, 0)
        kbd.send(Keycode.END)
        prev["reset"] = False
    elif btn_reset.value:
        prev["reset"] = True

    # PAUSE → azul
    if not btn_pause.value and prev["pause"]:
        set_color(0, 0, 255)
        kbd.send(Keycode.PAUSE)
        prev["pause"] = False
    elif btn_pause.value:
        prev["pause"] = True

    # VOL+ → verde
    if not btn_vol_up.value and prev["vol_up"]:
        set_color(0, 255, 0)
        cc.send(ConsumerControlCode.VOLUME_INCREMENT)
        prev["vol_up"] = False
    elif btn_vol_up.value:
        prev["vol_up"] = True

    # VOL- → violeta
    if not btn_vol_down.value and prev["vol_down"]:
        set_color(180, 0, 255)
        cc.send(ConsumerControlCode.VOLUME_DECREMENT)
        prev["vol_down"] = False
    elif btn_vol_down.value:
        prev["vol_down"] = True

    # volver a apagado cuando nada está presionado
    if (btn_exit.value and btn_reset.value and btn_pause.value
        and btn_vol_up.value and btn_vol_down.value):
        set_color(0, 0, 0)

    time.sleep(0.01)