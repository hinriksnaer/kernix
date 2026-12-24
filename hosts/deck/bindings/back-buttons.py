"""Back buttons in desktop mode: L4 = Super, L5 = Shift, R5 = keyboard.

Covers the Deck's own controls and a Steam Controller on Bluetooth.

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
import threading
import time

EV_SYN, EV_KEY, SYN_REPORT = 0, 1, 0
KEY_LEFTSHIFT, KEY_LEFTMETA = 42, 125
OSK_TOGGLE = ("kernix-osk-toggle",)

# One entry per controller. `match` strings must all appear in the hidraw
# device's uevent; a state report has `report_id` at byte `id_byte`.
# buttons: (byte, mask, key) held on the virtual keyboard while pressed.
# commands: (byte, mask, argv) run once per press.
CONTROLLERS = (
    {
        # Steam Deck built-in controls. Interfaces 0/1 are the lizard
        # mouse/keyboard; bit layout as in the kernel's hid-steam.c.
        "match": ("0003:000028DE:00001205", "input2"),
        "id_byte": 2,
        "report_id": 0x09,
        "buttons": (
            (13, 0x02, KEY_LEFTMETA),  # L4, upper left back button
            (9, 0x80, KEY_LEFTSHIFT),  # L5, lower left back button
        ),
        "commands": ((10, 0x01, OSK_TOGGLE),),  # R5, lower right back button
    },
    {
        # Steam Controller (2026) over Bluetooth. Bit positions recorded
        # from the controller itself; its USB reports are not mapped.
        "match": ("0005:000028DE:00001303",),
        "id_byte": 0,
        "report_id": 0x45,
        "buttons": (
            (4, 0x02, KEY_LEFTMETA),  # upper left back button
            (4, 0x04, KEY_LEFTSHIFT),  # lower left back button
        ),
        "commands": ((3, 0x01, OSK_TOGGLE),),  # lower right back button
    },
)
KEYS = (KEY_LEFTMETA, KEY_LEFTSHIFT)
UI_SET_EVBIT, UI_SET_KEYBIT = 0x40045564, 0x40045565
UI_DEV_SETUP, UI_DEV_CREATE, UI_DEV_DESTROY = 0x405C5503, 0x5501, 0x5502
BUS_VIRTUAL = 0x06


def find_controller(spec):
    for uevent in glob.glob("/sys/class/hidraw/hidraw*/device/uevent"):
        with open(uevent) as f:
            text = f.read()
        if all(part in text for part in spec["match"]):
            return "/dev/" + uevent.split("/")[4]
    return None


def create_keyboard():
    fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
    fcntl.ioctl(fd, UI_SET_EVBIT, EV_KEY)
    for key in KEYS:
        fcntl.ioctl(fd, UI_SET_KEYBIT, key)
    name = b"kernix-deck-back-buttons"
    setup = struct.pack("HHHH80sI", BUS_VIRTUAL, 0x1209, 0x0001, 1, name, 0)
    fcntl.ioctl(fd, UI_DEV_SETUP, setup)
    fcntl.ioctl(fd, UI_DEV_CREATE)
    return fd


def emit_key(fd, key, pressed):
    # One write for the key and its sync, so controller threads never interleave.
    event = struct.pack("llHHi", 0, 0, EV_KEY, key, int(pressed))
    sync = struct.pack("llHHi", 0, 0, EV_SYN, SYN_REPORT, 0)
    os.write(fd, event + sync)


def run(argv):
    try:
        subprocess.Popen(argv, stdin=subprocess.DEVNULL, start_new_session=True)
    except OSError as err:
        print(f"{argv[0]}: {err}", file=sys.stderr)


def watch(path, spec, keyboard):
    """Follow one controller until it goes away. Returns on I/O error."""
    buttons, commands = spec["buttons"], spec["commands"]
    min_len = max(entry[0] for entry in buttons + commands) + 1
    held = {key: False for _, _, key in buttons}
    down = {argv: False for _, _, argv in commands}
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
    try:
        while True:
            if not select.select([fd], [], [], 1.0)[0]:
                continue
            report = os.read(fd, 128)
            if len(report) < min_len or report[spec["id_byte"]] != spec["report_id"]:
                continue
            for byte, mask, key in buttons:
                pressed = bool(report[byte] & mask)
                if pressed != held[key]:
                    held[key] = pressed
                    emit_key(keyboard, key, pressed)
            for byte, mask, argv in commands:
                pressed = bool(report[byte] & mask)
                if pressed and not down[argv]:
                    run(argv)
                down[argv] = pressed
    finally:
        os.close(fd)
        for key, pressed in held.items():
            if pressed:
                emit_key(keyboard, key, False)


def follow(spec, keyboard):
    """Watch one kind of controller for as long as the helper runs."""
    while True:
        path = find_controller(spec)
        if path is not None:
            try:
                watch(path, spec, keyboard)
            except OSError as err:
                print(f"{path}: {err}; retrying", file=sys.stderr)
        time.sleep(2)


def main():
    keyboard = create_keyboard()
    try:
        for spec in CONTROLLERS[1:]:
            threading.Thread(target=follow, args=(spec, keyboard), daemon=True).start()
        follow(CONTROLLERS[0], keyboard)
    except KeyboardInterrupt:
        pass
    finally:
        for key in KEYS:
            emit_key(keyboard, key, False)
        fcntl.ioctl(keyboard, UI_DEV_DESTROY)
        os.close(keyboard)


if __name__ == "__main__":
    main()
