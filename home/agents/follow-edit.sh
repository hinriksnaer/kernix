# kernix-agent-follow-edit -- show the file an agent has just edited in the
# user's Emacs, scrolled to the change.
#
# It is an agent hook: Claude Code runs it after every file edit (PostToolUse
# in claude-code.nix) and passes the tool call as JSON on stdin. The script
# only finds the file and the changed lines; how it is shown -- or whether it
# is shown at all -- is decided in Emacs (`+kernix/follow-edit',
# doom/kernix-agent.el), so the agent does not have to remember to navigate
# there and another harness can call the same script.
#
# Showing it is a courtesy and never a dependency: with no Emacs, an Emacs
# that predates `+kernix/follow-edit', or input it does not understand, the
# script exits 0 and says nothing. A plain `emacsclient' reaches the Emacs the
# agent was started from ($EMACS_SOCKET_NAME, doom/config.el), or the first
# one when it was started elsewhere.

input=$(cat)

file=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<<"$input" 2>/dev/null) || exit 0
[[ -n "$file" && -f "$file" ]] || exit 0
command -v emacsclient >/dev/null 2>&1 || exit 0

# First changed line of the new file and how many lines were added there,
# from the patch Claude Code reports with the result. Prints "LINE COUNT",
# or nothing when there is no patch (a new file).
change=$(jq -r '
  ((.tool_response.structuredPatch? // []) | if type == "array" then .[0] else null end) as $h
  | if ($h | type) != "object" or (($h.lines? // []) | length) == 0 then empty
    else
      ($h.lines | map(.[0:1])) as $m
      | ($m | map(. == "+" or . == "-") | index(true)) as $i
      | if $i == null then empty
        else
          # Lines of the new file before the change: context, not removals.
          ($h.newStart + ($m[0:$i] | map(select(. != "-")) | length)) as $line
          # The change ends at the next context line.
          | ([range($i; $m | length) | select($m[.] == " ")][0] // ($m | length)) as $end
          | ($m[$i:$end] | map(select(. == "+")) | length) as $added
          | "\($line) \([$added, 1] | max)"
        end
    end' <<<"$input" 2>/dev/null) || change=""

line=nil
count=nil
if [[ "$change" =~ ^([0-9]+)\ ([0-9]+)$ ]]; then
    line=${BASH_REMATCH[1]}
    count=${BASH_REMATCH[2]}
fi

# A JSON string is a valid elisp string, so jq does the quoting.
elfile=$(jq -n --arg f "$file" '$f')

timeout 3 emacsclient -e "(+kernix/follow-edit $elfile $line $count)" >/dev/null 2>&1 || true
