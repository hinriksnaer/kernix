"""Point Steam's Desktop Layout at the layout kept in this repo.

Steam Input stores, per controller type, which layout each app uses in
"configset" files; the desktop itself is app 413080. This installs the repo's
layout as a Steam template and selects it for the Deck's own controls
(neptune) and the Steam Controller (triton), which share one layout format.
Run before Steam starts (see kernix-steam-desktop in ../home.nix): Steam
rewrites these files while it runs. stdlib only.

usage: apply.py LAYOUT.vdf
"""

import glob
import os
import re
import shutil
import sys

DESKTOP_APP = "413080"
TEMPLATE_NAME = "kernix_desktop.vdf"
CONTROLLER_TYPES = ("neptune", "triton")
TOKEN = re.compile(r'"((?:[^"\\]|\\.)*)"|([{}])')


def parse(text):
    """Parse VDF text into nested dicts (keys are unique in configsets)."""
    tokens = [m.group(2) or ("s", m.group(1)) for m in TOKEN.finditer(text)]
    pos = 0

    def block():
        nonlocal pos
        out = {}
        while pos < len(tokens) and tokens[pos] != "}":
            key = tokens[pos][1]
            pos += 1
            if tokens[pos] == "{":
                pos += 1
                out[key] = block()
                pos += 1  # closing brace
            else:
                out[key] = tokens[pos][1]
                pos += 1
        return out

    return block()


def dump(node, depth=0):
    tabs = "\t" * depth
    lines = []
    for key, value in node.items():
        if isinstance(value, dict):
            lines += [f'{tabs}"{key}"', tabs + "{", *dump(value, depth + 1), tabs + "}"]
        else:
            lines.append(f'{tabs}"{key}"\t\t"{value}"')
    return lines


def select_template(path):
    try:
        with open(path, encoding="utf-8") as f:
            data = parse(f.read())
    except FileNotFoundError:
        data = {}
    config = data.setdefault("controller_config", {})
    wanted = {"template": TEMPLATE_NAME}
    if config.get(DESKTOP_APP) == wanted:
        return False
    config[DESKTOP_APP] = wanted
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(dump(data)) + "\n")
    return True


def main():
    layout = sys.argv[1]
    steam = os.path.expanduser("~/.local/share/Steam")
    templates = os.path.join(steam, "controller_base", "templates")
    if not os.path.isdir(templates):
        return  # Steam has not been set up for this user yet
    target = os.path.join(templates, TEMPLATE_NAME)
    shutil.copyfile(layout, target)
    os.chmod(target, 0o644)
    pattern = os.path.join(steam, "steamapps", "common", "Steam Controller Configs", "*", "config")
    for config_dir in glob.glob(pattern):
        for kind in CONTROLLER_TYPES:
            path = os.path.join(config_dir, f"configset_controller_{kind}.vdf")
            if select_template(path):
                print(f"selected {TEMPLATE_NAME} in {path}")


if __name__ == "__main__":
    main()
