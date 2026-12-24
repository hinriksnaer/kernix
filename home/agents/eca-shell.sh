# kernix-eca-shell -- the shell ECA runs its shell_command and git tools with.
#
# ECA calls it as `kernix-eca-shell -c <script>` (toolCall.shellCommand in
# eca.nix). It runs the script exactly as bash would -- same environment,
# working directory, stdin, separate stdout and stderr, same exit status -- and
# also copies everything to a log file that the user's Emacs shows live in its
# agent shell window (+kernix/shell-mirror, doom/kernix-agent.el).
#
# Showing it is a courtesy and never a dependency: when no Emacs answers, or
# it predates the mirror, the script just runs under bash.
#
# The log file lives in the runtime directory and is deleted by Emacs once it
# has read it; files that were never picked up are removed after a day.

if [[ "${1:-}" != "-c" || $# -lt 2 ]]; then
    exec bash "$@"
fi
cmd="$2"
shift 2

out=""
dir="${XDG_RUNTIME_DIR:-/tmp}/kernix-shell"
if mkdir -p "$dir" 2>/dev/null; then
    find "$dir" -type f -mmin +1440 -delete 2>/dev/null || true
    out=$(mktemp "$dir/cmd.XXXXXX" 2>/dev/null) || out=""
fi

# Hand the file to Emacs; it tails it until this process is gone.
if [[ -n "$out" ]]; then
    printf '$ %s\n' "$cmd" >"$out"
    if ! { command -v emacsclient >/dev/null 2>&1 &&
        timeout 3 emacsclient -e "(+kernix/shell-mirror \"$out\" $$)" >/dev/null 2>&1; }; then
        rm -f "$out"
        out=""
    fi
fi

if [[ -z "$out" ]]; then
    exec bash -c "$cmd" "$@"
fi

# Run it in the background so a signal from ECA (a timeout) can be passed on.
# stdin is kept explicitly: a background command would get /dev/null.
bash -c "$cmd" "$@" 0<&0 > >(tee -a "$out") 2> >(tee -a "$out" >&2) &
child=$!
trap 'kill "$child" 2>/dev/null' TERM INT HUP

rc=0
wait "$child" || rc=$?
# A trapped signal makes the first wait return early; collect the real status.
if kill -0 "$child" 2>/dev/null; then
    wait "$child" || rc=$?
fi
wait # the tee processes, so the footer below really is last

printf '\n[exit %s, %ss]\n' "$rc" "$SECONDS" >>"$out"
exit "$rc"
