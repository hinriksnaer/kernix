# kernix

One Nix flake for every machine: NixOS hosts (`desktop`, `laptop`, `deck`) and
standalone Home Manager hosts (`remote`, `container`, `fedora`). `README.md`
has the overview; module header comments hold the details and the reasons.

## Layout

- `flake.nix` -- inputs, host builders, overlays. A new standalone Home Manager
  host must be added to `hmOnlyHostNames`, a NixOS host to
  `nixosConfigurations`.
- `hosts/<name>/default.nix` -- sets the `kernix.*` options for one machine. An
  optional `hosts/<name>/home.nix` adds host-only Home Manager config.
- `lib/kernix-options.nix` -- cross-cutting options. Feature options live in
  `system/**/options.nix`; each of those files must also be listed in
  `lib/options.nix`, the schema standalone Home Manager hosts are evaluated
  with.
- `system/` -- NixOS modules. `home/` -- Home Manager modules. Every host
  imports all of them; a module gates itself on the host options.
- `overlays/` -- nixpkgs additions and fixes, one file per package.
- `cli/` -- the `kernix` command.

## Conventions

- Home Manager modules read the host options through the `host` argument
  (`host.desktop.enable`, `host.git.name`), not through `config.kernix`.
- Packages from a flake input are `pkgs.inputs'.<input>.<package>`
  (e.g. `pkgs.inputs'.llm-agents.claude-code`).
- Secrets never go into the Nix store. Resolve them at run time, as the
  modules in `home/agents/` do with `rbw get`.
- Every module starts with a comment saying what it does and why it is built
  that way. Keep that comment true when you change the module.
- Nix is formatted with alejandra: run `nix fmt`. The pre-commit hook
  (`.githooks/pre-commit`) rejects unformatted files.
- The flake only sees files tracked by git: `git add` a new file before
  building, or the build fails as if the file did not exist.

## Applying and checking changes

- `kernix rebuild` applies the configuration to the running machine (on Home
  Manager hosts it runs `git pull --ff-only` first, then
  `home-manager switch`). Do not run it, or `kernix update`, unless the user
  asks.
- **`kernix check` verifies a change without activating anything**: it runs
  `nix fmt --check`, builds the host, and checks the syntax of the Doom elisp
  (the build never reads elisp, so a typo there only shows when Emacs
  starts). Run it before saying a change works, and say if it was not run. It
  also lists untracked files, which the flake cannot see.
- The build step alone, for a host other than this one:

  ```sh
  nix build --no-link '.#homeConfigurations."<user>@<host>".activationPackage'
  nix build --no-link '.#nixosConfigurations.<host>.config.system.build.toplevel'
  ```

## Doom Emacs (`home/terminal/emacs`)

- Emacs, Doom and every package are built by Nix. Never run `doom sync`,
  `doom upgrade` or `doom install`.
- `doom/` is DOOMDIR and is read-only once built: settings go in
  `doom/config.el`, modules in `doom/init.el`, extra packages in
  `doom/packages.el`. Rebuild to apply.
- A `package!` that is not on ELPA or MELPA needs a `:recipe` and a full-sha
  `:pin`.
- Values that already exist as host options (git identity, font) are generated
  into `kernix.el` by `default.nix`. Do not restate them in elisp.
- Programs Emacs shells out to (language servers, linters, the `claude` CLI) go
  in `extraBinPackages` in `default.nix`.
- A running Emacs keeps the build it was started from. `kernix rebuild` (and
  `kernix update`) loads the new `config.el` into every running Emacs by
  calling `+kernix/reload` (`doom/kernix-reload.el`) over its server socket, so
  a changed setting (keybinding, hook, face, variable) applies without a
  restart. It adds and overrides settings but cannot remove one, and it
  refuses, saying why, when `init.el`, `packages.el` or the programs in
  `extraBinPackages` changed: those need an Emacs restart, so tell the user
  when your change is one. An Emacs started before this existed has to be
  restarted once. To try a setting before rebuilding, load it with
  `emacsclient --eval '<the changed forms>'`.

## Driving the user's Emacs

The user works in Emacs with Claude Code as a dedicated side window on the
right, and wants to see what you do there as you do it. These rules are meant
to grow: when a session shows something that went wrong or could be smoother,
add it here.

- **Navigate to every file you edit**, right after the edit, so the user
  watches the change land. Do not tell them to open it. Run, from the shell:

  ```sh
  emacsclient -e '(+kernix/show-file "path/relative/to/repo" LINE)'
  ```

  `LINE` is optional: the first changed line. The same goes for a diff, a
  file you are explaining, or a result: show it, don't describe where it is.
  File edits made with Claude Code's edit tools are followed automatically
  (`+kernix/follow-edit` in `kernix-agent.el`, called by a Claude Code hook),
  so do not call it a second time for those. Edits made any other way -- a
  shell command, a script, a formatter, another agent -- are not, so
  navigate to those yourself.
- **Write for a narrow chat.** The chat window is about 90 columns wide, so
  a wide table overflows and cannot be read. Use bullet lists with a bold
  label per item; use a table only when it has at most three columns and
  short cells (about 25 characters), with any explanation in prose below it.
  The same goes for diffs and command output you quote: keep lines short.
- **Keep command output readable.** The user watches your shell commands
  scroll by in the agent's window; prefer one command that does the job over
  many tiny ones.
- **`+kernix/show-diff`** shows the working tree against HEAD.
  **`+kernix/ediff-changes`** reviews every modified file side by side, and
  **`+kernix/ediff-next-file`** moves to the next. They live in
  `home/terminal/emacs/doom/kernix-review.el`. Magit is stock, so its own
  keys and documentation apply; for a structural diff that understands moved
  or reformatted code, the user has `SPC g E` (difftastic, needs the `difft`
  binary from `extraBinPackages`).
- **Prefer what magit and Doom already do.** Before adding a command or
  rebinding a key, check for the stock way and tell the user about it; add
  elisp only for something the user asked for that has no stock answer. A
  new command goes in the file that matches its job (`kernix-agent.el` for
  what an agent calls to show something, `kernix-review.el` for reviewing
  changes), not into `config.el` as pasted elisp.
- **Use plain `emacsclient`.** Do not name a socket with `-s`, and never start
  another Emacs or a tmux window for it: that is how a diff once opened in the
  wrong session. A plain `emacsclient` reaches the session that hosts this
  chat because `$EMACS_SOCKET_NAME` points at it. If it reaches nothing or the
  wrong session, stop and tell the user; do not work around it by guessing a
  socket or starting a session. (`$EMACS_SOCKET_NAME` is set by `config.el`
  for everything started from that Emacs. An agent started in a terminal
  outside Emacs has no such variable and reaches the first Emacs.)
- **Leave the layout alone.** The chat is a side window; the commands above
  show things in the main area and never touch it. Do not call
  `delete-other-windows`, `set-window-buffer` or `display-buffer` on the
  frame directly.
- **Do not change the running session as a way to configure it.** Face, key or
  window tweaks made with `emacsclient --eval` are lost on restart. Put the
  setting in `home/terminal/emacs/doom/config.el` instead, and load it live
  only to try it.
- **Check the effect.** After navigating, say what the user should see; if a
  command returned an error, report it instead of continuing.

## AI agents

- `home/agents/` installs the agent CLIs and the optional EnMaaS gateway
  wiring.
- Claude Code's user settings are generated by `home/agents/claude-code.nix`
  into `~/.claude/settings.json` (read-only; edit the module). A setting
  changed from inside Claude Code lasts for that session only. Its hooks are
  declared there too; a hook's logic is a script next to the module
  (`follow-edit.sh`), so another harness can call the same script.
- Claude Code runs inside Emacs as a terminal side window (`claude-code-ide`
  in `doom/packages.el`, keys under `SPC l` in `doom/config.el`). It is the
  same CLI with the same settings as in a terminal.
