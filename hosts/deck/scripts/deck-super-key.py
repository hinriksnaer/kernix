"""Hold the Steam Deck's L4 back button to hold Super.

In desktop mode the kernel's hid-steam driver runs the Deck in "lizard
mode": the firmware turns the right trackpad and triggers into a mouse, and
every other control -- the back buttons included -- produces no input events
at all. This reads the controller's raw HID reports and presses Left Super on
a virtual keyboard while L4 is held, so Hyprland's Super binds are reachable
without a physical keyboard.

It only reads from hidraw and never sends the controller a command, so lizard
mode (and with it the trackpad mouse) stays on. Packaged by ../home.nix and
started from ../hyprland.lua; stdlib only.
"""

import fcntl
import glob
import os
import select
import struct
import sys
import time

VALVE_DECK_HID_ID = "0003:000028DE:00001205"
CONTROLLER_INTERFACE = "input2"  # interface 0/1 are the lizard mouse/keyboard
DECK_STATE_REPORT = 0x09
# Button bitfield starts at byte 8 of the report; L4 is bit 1 of byte 13.
L4_BYTE, L4_MASK = 13, 0x02

EV_SYN, EV_KEY, SYN_REPORT, KEY_LEFTMETA = 0, 1, 0, 125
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
    fcntl.ioctl(fd, UI_SET_KEYBIT, KEY_LEFTMETA)
    name = b"kernix-deck-super-key"
    setup = struct.pack("HHHH80sI", BUS_VIRTUAL, 0x1209, 0x0001, 1, name, 0)
    fcntl.ioctl(fd, UI_DEV_SETUP, setup)
    fcntl.ioctl(fd, UI_DEV_CREATE)
    return fd


def emit_key(fd, pressed):
    for etype, code, value in (
        (EV_KEY, KEY_LEFTMETA, int(pressed)),
        (EV_SYN, SYN_REPORT, 0),
    ):
        os.write(fd, struct.pack("llHHi", 0, 0, etype, code, value))


def watch(path, keyboard):
    """Follow one controller until it goes away. Returns on I/O error."""
    held = False
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
    try:
        while True:
            if not select.select([fd], [], [], 1.0)[0]:
                continue
            report = os.read(fd, 64)
            if len(report) <= L4_BYTE or report[2] != DECK_STATE_REPORT:
                continue
            pressed = bool(report[L4_BYTE] & L4_MASK)
            if pressed != held:
                held = pressed
                emit_key(keyboard, held)
    finally:
        os.close(fd)
        if held:
            emit_key(keyboard, False)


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
        emit_key(keyboard, False)
        fcntl.ioctl(keyboard, UI_DEV_DESTROY)
        os.close(keyboard)


if __name__ == "__main__":
    main()
