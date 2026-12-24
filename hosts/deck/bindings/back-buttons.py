"""Steam Deck back buttons in desktop mode: L4 = Super, L5 = Shift, R5 = keyboard.

In desktop mode the kernel's hid-steam driver runs the Deck in "lizard
mode": the firmware turns the right trackpad and triggers into a mouse, and
every other control -- the back buttons included -- produces no input events
at all. This reads the controller's raw HID reports and holds Left Super (L4) or Left
Shift (L5) on a virtual keyboard while the button is held, so Hyprland's
Super and Super+Shift binds are reachable without a physical keyboard.
Pressing R5 toggles the on-screen keyboard (kernix-osk-toggle, on PATH from
../home.nix).

It only reads from hidraw and never sends the controller a command, so lizard
mode (and with it the trackpad mouse) stays on. Packaged by ./default.nix and
started from ../hyprland.lua; stdlib only.
"""

import fcntl
import glob
import os
import select
import struct
import subprocess
import sys
import time

VALVE_DECK_HID_ID = "0003:000028DE:00001205"
CONTROLLER_INTERFACE = "input2"  # interface 0/1 are the lizard mouse/keyboard
DECK_STATE_REPORT = 0x09

EV_SYN, EV_KEY, SYN_REPORT = 0, 1, 0
KEY_LEFTSHIFT, KEY_LEFTMETA = 42, 125
# Button bitfield starts at byte 8 of the report (layout as in the kernel's
# hid-steam.c): (byte, mask, key).
BUTTONS = (
    (13, 0x02, KEY_LEFTMETA),  # L4, upper left back button
    (9, 0x80, KEY_LEFTSHIFT),  # L5, lower left back button
)
# Buttons that run a command once per press: (byte, mask, argv).
COMMANDS = (
    (10, 0x01, ("kernix-osk-toggle",)),  # R5, lower right back button
)
MIN_REPORT_LEN = max(entry[0] for entry in BUTTONS + COMMANDS) + 1
UI_SET_EVBIT, UI_SET_KEYBIT = 0x40045564, 0x40045565
UI_DEV_SETUP, UI_DEV_CREATE, UI_DEV_DESTROY = 0x405C5503, 0x5501, 0x5502
BUS_VIRTUAL = 0x06


def find_controller():
    for uevent in glob.glob("/sys/class/hidraw/hidraw*/device/uevent"):
        with open(uevent) as f:
            text = f.read()
        if VALVE_DECK_HID_ID in text and CONTROLLER_INTERFACE in text:
            return "/dev/" + uevent.split("/")[4]
    return None


def create_keyboard():
    fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
    fcntl.ioctl(fd, UI_SET_EVBIT, EV_KEY)
    for _, _, key in BUTTONS:
        fcntl.ioctl(fd, UI_SET_KEYBIT, key)
    name = b"kernix-deck-back-buttons"
    setup = struct.pack("HHHH80sI", BUS_VIRTUAL, 0x1209, 0x0001, 1, name, 0)
    fcntl.ioctl(fd, UI_DEV_SETUP, setup)
    fcntl.ioctl(fd, UI_DEV_CREATE)
    return fd


def emit_key(fd, key, pressed):
    for etype, code, value in (
        (EV_KEY, key, int(pressed)),
        (EV_SYN, SYN_REPORT, 0),
    ):
        os.write(fd, struct.pack("llHHi", 0, 0, etype, code, value))


def run(argv):
    try:
        subprocess.Popen(argv, stdin=subprocess.DEVNULL, start_new_session=True)
    except OSError as err:
        print(f"{argv[0]}: {err}", file=sys.stderr)


def watch(path, keyboard):
    """Follow one controller until it goes away. Returns on I/O error."""
    held = {key: False for _, _, key in BUTTONS}
    down = {argv: False for _, _, argv in COMMANDS}
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
    try:
        while True:
            if not select.select([fd], [], [], 1.0)[0]:
                continue
            report = os.read(fd, 64)
            if len(report) < MIN_REPORT_LEN or report[2] != DECK_STATE_REPORT:
                continue
            for byte, mask, key in BUTTONS:
                pressed = bool(report[byte] & mask)
                if pressed != held[key]:
                    held[key] = pressed
                    emit_key(keyboard, key, pressed)
            for byte, mask, argv in COMMANDS:
                pressed = bool(report[byte] & mask)
                if pressed and not down[argv]:
                    run(argv)
                down[argv] = pressed
    finally:
        os.close(fd)
        for key, pressed in held.items():
            if pressed:
                emit_key(keyboard, key, False)


def main():
    keyboard = create_keyboard()
    try:
        while True:
            path = find_controller()
            if path is not None:
                try:
                    watch(path, keyboard)
                except OSError as err:
                    print(f"{path}: {err}; retrying", file=sys.stderr)
            time.sleep(2)
    except KeyboardInterrupt:
        pass
    finally:
        for _, _, key in BUTTONS:
            emit_key(keyboard, key, False)
        fcntl.ioctl(keyboard, UI_DEV_DESTROY)
        os.close(keyboard)


if __name__ == "__main__":
    main()
