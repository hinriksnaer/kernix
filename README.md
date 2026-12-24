# kernix

One Nix flake for every machine. Desktop, laptop, server, container -- same repo, same modules, one rebuild.

## Why

Maintaining separate configs per machine drifts fast. Kernix keeps everything in a single flake so every host is composed from the same module library. Type-checked options catch misconfigurations at eval time, not after a broken boot.

## Hosts

| Host | Platform | Layer | Notes |
|---|---|---|---|
| `desktop` | NixOS x86_64 | NixOS + Home Manager | NVIDIA, multi-monitor workstation |
| `laptop` | NixOS x86_64 | NixOS + Home Manager | Intel GPU, power management |
| `deck` | NixOS x86_64 | NixOS + Home Manager | Steam Deck via Jovian NixOS; game mode + Hyprland desktop (prototype) |
| `remote` | Linux | Home Manager only | Headless server |
| `container` | Linux | Home Manager only | OCI pods + flake-built image, CUDA dev |
| `fedora` | Fedora Linux | Home Manager only | Hyprland via Nix on Fedora |

Full hosts get OS-level config (boot, GPU drivers, networking). Headless hosts get user-level tooling only, portable to any Linux with Nix.

## Key Features

**Layered composition** -- `system/` handles OS-level modules (hardware, boot, GPU drivers, services), `home/` handles user-level modules (terminal, desktop, apps, themes). Each host picks what it needs. Adding a machine is a thin config file.

**Type-checked settings** -- All per-host options (GPU, monitors, git identity, CUDA config) are validated by typed NixOS modules. Bad config fails at eval, not at runtime.

**Runtime theme switching** -- 11+ themes that propagate across Hyprland, Ghostty, Neovim, btop, Waybar, mako, rofi, and hyprlock with no rebuild. `Super+T` to pick, `Super+Shift+T` to cycle.

**CUDA dev shells** -- Owned by the checkout that needs one: a project ships its
`devshell/` flake and its own `.envrc`, and direnv activates it on entry. Kernix
supplies the driver and the toolkit, not the project environment.

**Gaming** -- Steam with Proton, Gamescope sessions, Sunshine remote play, couch mode with TV output.

**Steam Deck** -- `hosts/deck` layers [Jovian NixOS](https://github.com/Jovian-Experiments/Jovian-NixOS) on the same modules: it boots into the Steam Deck UI, and "Switch to Desktop" opens the regular Hyprland session. Everything Deck-specific stays in `hosts/deck`: it switches off the shared pieces that do not fit (kernix's own gamescope via `kernix.gaming.gamescope.enable`, the couch session, the lock screen) and overrides the few settings Jovian also defines. With a TV or dock connected, that display is used alone and the built-in panel turns off. Jovian's kernel, Mesa and gamescope have no binary cache, so build on the desktop and push with `nixos-rebuild switch --flake .#deck --target-host <user>@kernix-deck --sudo`. `hosts/deck/hardware-configuration.nix` is a placeholder until generated on the device.

**Terminal stack** -- Zsh with vi-mode, tmux with sesh session management, Neovim with tree-sitter/LSP/Copilot, lazygit, yazi, fzf, zoxide, starship, and more.

**Editors** -- Visual Studio Code as the GUI counterpart to the terminal stack. Ships as the FHS build (marketplace extensions with prebuilt binaries work out of the box); hosts with sssd/LDAP accounts set `kernix.apps.vscodeFhs = false`, because the FHS chroot hides `/usr/lib64` and its baked-in nix openssh cannot resolve those uids. Settings and extensions are managed by VS Code itself, not by Nix.

## Quick Start

```sh
git clone git@github.com:hinriksnaer/kernix.git ~/kernix
# Edit hosts/<hostname>/ -- set username, git identity, GPU, monitors
kernix rebuild
```

### In a container

From a machine with nix, `hosts/container/bootstrap.sh <ssh-host>` sets up
the whole dev container on a remote podman host over ssh (see
[`hosts/container/README.md`](hosts/container/README.md)). Underneath, the
flake is the interface: every profile is runnable as an app, and
`nix build .#container-image` builds the bootstrap image
(`hosts/container/image.nix`) for hosts that have nix -- otherwise the stock
nixos/nix image works the same:

```sh
nix run <flake>#<user>@<host>          # e.g. nix run .#root@container
```

That is equivalent to `home-manager switch --flake <flake>#<user>@<host>`
(Home Manager is referenced by the app, so there is no second flake URL). It
must run as the profile's user: Home Manager sanity-checks `$USER`, `$HOME`
and uid against the configuration.

Bootstrapping the stock image (runs as root, so the profile is
`root@container`, home `/root`):

```sh
podman run -d --restart=always --name kernix \
  -e NIX_CONFIG='experimental-features = nix-command flakes' \
  docker.io/nixos/nix:2.35.3

# copy the working tree in -- no mounts, ~1MB -- then apply it
tar -c --exclude=.git --exclude=result -C ~ kernix \
  | ssh <user>@<remote> 'podman exec -i kernix tar -x -C /root'
podman exec -it -w /root kernix sh -l
nix run /root/kernix#root@container
```

Once the flake is pushed, the copy is unnecessary:
`nix run github:hinriksnaer/kernix#root@container`.

No volume over `/nix`: state lives in the container's writable layer and
survives stop/start/reboot. Consuming the working tree means uncommitted
edits apply.

The root profile is a deliberate choice: under rootless podman
container-root is the host uid, not host root. For a rootful or shared host,
set `kernix.username` in `hosts/container/default.nix` to a uid-1000 user
instead and run the container as that user.

### GPU passthrough (NVIDIA)

See [`hosts/container/README.md`](hosts/container/README.md) for the exact
`podman run` invocation: why it mounts the host's `/lib64` and `/usr/lib64`
rather than using CDI, the two first-run shims the stock image needs, the
`--security-opt label=disable` workaround for `xserver_misc_device_t`, and the
verification commands.

Short version of the reasoning: the container must run *prebuilt* FHS binaries
(the VS Code server's node, `nvidia-smi`) as well as nix binaries. The former
need a real loader and glibc on the standard paths, so the host's `/lib64` and
`/usr/lib64` are mounted read-only; the latter resolve everything through
RPATHs and must **not** get an `LD_LIBRARY_PATH`, which makes them load a
different glibc build and fail with `GLIBC_PRIVATE` symbol errors.

## CLI

```
kernix rebuild       rebuild and switch (default)
kernix boot          rebuild for next boot (NixOS only)
kernix test          activate without adding to boot menu (NixOS only)
kernix update        update flake inputs + rebuild
kernix cleanup [N]   remove old generations (keep N, default 5)
kernix list-gens     list generations
```

## Structure

```
flake.nix          host definitions, overlays, dev shells
hosts/             per-machine entry points
system/            OS-level modules (hardware, boot, GPU, desktop, services)
home/              user-level modules (terminal, desktop, apps)
overlays/          nixpkgs patches
cli/               rebuild scripts
lib/               shared options and helpers
```

The runtime theme engine and theme pack live in the separate
[kernix-theme](https://github.com/hinriksnaer/kernix-theme) flake, consumed here
as an ordinary `github:` flake input pinned by `flake.lock`. They used to be git submodules; the `github:` fetcher does not
populate submodules, which made the flake unevaluatable for any consumer
(`error: path '.../submodules/kernix-theme/flake.nix' does not exist`), so
they are plain inputs now. To iterate on one locally, override it:
`nix develop --override-input kernix-theme ../kernix-theme`. Theme wiring:
`home/theme/default.nix` (`kernix-theme.homeManagerModules.theme`).
