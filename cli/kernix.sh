# kernix - unified configuration manager
#
# Subcommands:
#   rebuild      Rebuild and switch (default); then reload running Emacsen
#   check        Verify the working tree without activating anything
#   boot         Rebuild for next boot (NixOS only)
#   test         Rebuild and activate without adding to boot menu (NixOS only)
#   update       Update flake inputs and rebuild
#   cleanup [N]  Remove old generations (keep N, default 5)
#   list-gens    List generations
#
# Extra arguments are forwarded to the underlying tool.
# Notifications are sent when the terminal loses focus during a build.
#
# Variables injected by Nix (prepended to this script):
#   HOST_TYPE   - "nixos" or "hm"
#   HM_PROFILE  - homeConfigurations key (e.g. "hgudmund@remote"), empty on NixOS
#   KERNIX_ROOT - path to the kernix repo

# ── Notification wrapper ──
# Tracks hyprland window focus. Only notifies if user switched away.
run_with_notify() {
    local cmd_label="$1"
    shift

    # Capture originating window (skip if hyprctl unavailable)
    local origin_addr=""
    if command -v hyprctl &>/dev/null; then
        origin_addr=$(hyprctl activewindow -j 2>/dev/null | jq -r '.address // empty' 2>/dev/null) || true
    fi

    local start_time
    start_time=$(date +%s)

    # Run the actual command
    local exit_code=0
    "$@" || exit_code=$?

    local end_time
    end_time=$(date +%s)
    local duration=$(( end_time - start_time ))
    local duration_fmt
    duration_fmt="$(( duration / 60 ))m $(printf "%02d" $(( duration % 60 )))s"

    # Only notify if we have hyprctl and user switched away
    if [[ -n "$origin_addr" ]] && command -v notify-send &>/dev/null; then
        local current_addr
        current_addr=$(hyprctl activewindow -j 2>/dev/null | jq -r '.address // empty' 2>/dev/null) || true

        if [[ "$current_addr" != "$origin_addr" ]]; then
            if [[ $exit_code -ne 0 ]]; then
                notify-send -u critical "kernix" \
                    "${cmd_label} failed after ${duration_fmt}" -t 10000
            else
                notify-send -u normal "kernix" \
                    "${cmd_label} succeeded in ${duration_fmt}" -t 5000
            fi
        fi
    fi

    return $exit_code
}

# ── NixOS: derive config name from hostname ──
CONF=""
if [[ "$HOST_TYPE" == "nixos" ]]; then
    HOST=$(hostname)
    if [[ "${HOST}" == kernix-* ]]; then
        CONF="${HOST#kernix-}"
    else
        echo "Error: hostname '${HOST}' doesn't match kernix-<config> pattern" >&2
        echo "Expected a hostname like 'kernix-desktop' or 'kernix-laptop'" >&2
        exit 1
    fi
fi

# ── HM: pull latest before rebuild ──
hm_pull() {
    echo ":: pulling latest config"
    git -C "$KERNIX_ROOT" pull --ff-only
}

# ── check: verify a change without activating it ──
# What a change must pass before it is committed or rebuilt, in one place so a
# person and an agent run the same thing: formatting (what the pre-commit hook
# enforces), the host build, and the syntax of the Doom elisp -- the build
# does not read elisp, so a typo there only shows when Emacs starts.
check_elisp() {
    if ! command -v emacs &>/dev/null; then
        echo ":: emacs not on PATH, skipping the elisp syntax check"
        return 0
    fi
    local f status=0
    for f in "$KERNIX_ROOT"/home/terminal/emacs/doom/*.el; do
        # Read every form: unbalanced parens or bad syntax raise an error.
        KERNIX_EL="$f" emacs -Q --batch --eval '
          (with-temp-buffer
            (insert-file-contents (getenv "KERNIX_EL"))
            (emacs-lisp-mode)
            (goto-char (point-min))
            (condition-case err
                (while (progn (forward-comment (buffer-size)) (not (eobp)))
                  (read (current-buffer)))
              (error
               (message "%s:%d: %S" (getenv "KERNIX_EL")
                        (line-number-at-pos) err)
               (kill-emacs 1))))' || status=1
    done
    return $status
}

run_check() {
    local status=0 attr untracked
    untracked=$(git -C "$KERNIX_ROOT" ls-files --others --exclude-standard)
    if [[ -n "$untracked" ]]; then
        echo ":: untracked files, which the flake does not see (git add them):"
        while IFS= read -r path; do
            echo "     ${path}"
        done <<<"$untracked"
    fi

    echo ":: formatting (nix fmt --check)"
    (cd "$KERNIX_ROOT" && nix fmt . -- --check) || status=1

    if [[ "$HOST_TYPE" == "nixos" ]]; then
        attr="nixosConfigurations.${CONF}.config.system.build.toplevel"
    else
        attr="homeConfigurations.\"${HM_PROFILE}\".activationPackage"
    fi
    echo ":: building ${attr} (not activated)"
    nix build --no-link "$KERNIX_ROOT#${attr}" || status=1

    echo ":: elisp syntax (home/terminal/emacs/doom)"
    check_elisp || status=1

    if [[ $status -eq 0 ]]; then
        echo ":: check passed"
    else
        echo ":: check FAILED" >&2
    fi
    return $status
}

# ── Emacs: apply the new configuration without a restart ──
# Every running Emacs has a server socket; ask each to load the configuration
# that was just built (+kernix/reload, in doom/kernix-reload.el). It refuses,
# and says why, when a restart is the only way (modules, packages, programs).
# Never fails the rebuild: this is a convenience on top of it.
reload_emacs() {
    command -v emacsclient &>/dev/null || return 0
    local dir sock out
    dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/emacs"
    [[ -d "$dir" ]] || return 0
    for sock in "$dir"/*; do
        [[ -S "$sock" ]] || continue
        if out=$(timeout 15 emacsclient -s "$sock" -e '(+kernix/reload)' 2>&1); then
            echo ":: emacs ${sock##*/}: ${out//\"/}"
        elif [[ "$out" == *"void"* ]]; then
            echo ":: emacs ${sock##*/}: predates +kernix/reload, restart it once"
        else
            echo ":: emacs ${sock##*/}: not reloaded (${out%%$'\n'*})"
        fi
    done
    return 0
}

# ── Subcommands ──
subcmd="${1:-rebuild}"
shift 2>/dev/null || true

case "$subcmd" in
    rebuild)
        if [[ "$HOST_TYPE" == "nixos" ]]; then
            echo "==> Rebuilding ${HOST} (${CONF})..."
            run_with_notify "rebuild" nh os switch --hostname "${CONF}" "$@"
        else
            hm_pull
            echo ":: applying Home Manager (${HM_PROFILE})"
            run_with_notify "rebuild" home-manager switch --flake "$KERNIX_ROOT#${HM_PROFILE}" "$@"
        fi
        reload_emacs
        ;;
    check)
        run_check
        ;;
    boot)
        if [[ "$HOST_TYPE" != "nixos" ]]; then
            echo "Error: 'boot' is only supported on NixOS hosts" >&2
            exit 1
        fi
        echo "==> Rebuilding ${HOST} (${CONF}) for next boot..."
        run_with_notify "rebuild-boot" nh os boot --hostname "${CONF}" "$@"
        ;;
    test)
        if [[ "$HOST_TYPE" != "nixos" ]]; then
            echo "Error: 'test' is only supported on NixOS hosts" >&2
            exit 1
        fi
        echo "==> Test-activating ${HOST} (${CONF})..."
        run_with_notify "test" nh os test --hostname "${CONF}" "$@"
        ;;
    update)
        if [[ "$HOST_TYPE" == "nixos" ]]; then
            echo "==> Updating flake inputs and rebuilding ${HOST} (${CONF})..."
            run_with_notify "update" nh os switch --hostname "${CONF}" --update "$@"
        else
            hm_pull
            echo ":: updating flake inputs"
            nix flake update --flake "$KERNIX_ROOT"
            echo ":: applying Home Manager (${HM_PROFILE})"
            run_with_notify "update" home-manager switch --flake "$KERNIX_ROOT#${HM_PROFILE}" "$@"
        fi
        reload_emacs
        ;;
    cleanup)
        keep="${1:-5}"
        if [[ ! "$keep" =~ ^[0-9]+$ ]]; then
            echo "Error: cleanup expects a generation count, got '${keep}'" >&2
            exit 1
        fi
        if [[ "$HOST_TYPE" == "nixos" ]]; then
            echo "==> Cleaning up old generations (keeping ${keep})..."
            nh clean all --keep "$keep"
        else
            echo "==> Cleaning up old Home Manager generations (keeping ${keep})..."
            # `home-manager generations` lists newest first, so keep the head and
            # remove the rest by id. `expire-generations` is time-based and cannot
            # express "keep N"; and neither path collects garbage, so without the
            # GC below nothing is actually freed from the store.
            drop=$(home-manager generations 2>/dev/null \
                | sed -n 's/.*: id \([0-9]\+\) ->.*/\1/p' \
                | tail -n +"$((keep + 1))" \
                | tr '\n' ' ')
            if [ -n "${drop// /}" ]; then
                echo ":: removing generations: ${drop}"
                # SC2086: word splitting is intended -- each id is an argument.
                home-manager remove-generations $drop
            else
                echo ":: no generations to remove"
            fi
            echo ":: collecting garbage"
            nix-collect-garbage 2>&1 | tail -1
        fi
        ;;
    list-gens)
        if [[ "$HOST_TYPE" == "nixos" ]]; then
            echo "==> System generations:"
            nix profile history --profile /nix/var/nix/profiles/system
        else
            echo "==> Home Manager generations:"
            home-manager generations
        fi
        ;;
    -h|--help|help)
        echo "Usage: kernix [command] [options]"
        echo ""
        echo "Commands:"
        echo "  rebuild      Rebuild and switch (default)"
        echo "  check        Format check + build + elisp syntax, nothing activated"
        if [[ "$HOST_TYPE" == "nixos" ]]; then
            echo "  boot         Rebuild for next boot"
            echo "  test         Activate without adding to boot menu"
        fi
        echo "  update       Update flake inputs + rebuild"
        echo "  cleanup [N]  Remove old generations (keep N, default 5)"
        echo "  list-gens    List generations"
        echo ""
        echo "Extra options are forwarded to the underlying tool."
        ;;
    *)
        echo "Error: unknown command '${subcmd}'" >&2
        echo "Run 'kernix help' for usage" >&2
        exit 1
        ;;
esac
