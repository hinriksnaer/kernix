;;; packages.el -*- lexical-binding: t; no-byte-compile: t; -*-
;;
;; Extra packages beyond what the modules in init.el pull in. Rebuild to
;; apply (`kernix rebuild`). Packages on ELPA/MELPA need nothing more:
;;
;;   (package! some-package)
;;
;; Anything else needs a `:recipe' and a `:pin' so Nix can fetch it
;; deterministically -- see ../default.nix:
;;
;;   (package! some-package
;;     :recipe (:host github :repo "user/repo")
;;     :pin "<full commit sha>")

;; Claude Code inside Emacs: the real `claude' CLI in a terminal side window,
;; connected to this Emacs the way it connects to VS Code -- diffs open in
;; Ediff, it sees the current file and selection, and it can ask for
;; diagnostics and xref. Not on MELPA, hence the recipe and pin. Needs a
;; terminal: `:term vterm' in init.el. Setup and keys: config.el.
(package! claude-code-ide
  :recipe (:host github :repo "manzaltu/claude-code-ide.el")
  :pin "3e742ae7da47ef61091cc45d0f9e11172c376431")

;; Structure-aware diffs inside magit (`difft' from ../default.nix): a moved
;; or reformatted function shows as that, not as a block of deletions and
;; additions. Complements Ediff, which compares lines. Keys: config.el.
(package! difftastic)

;; Magit's diffs rendered side by side by difftastic (`difft', from
;; ../default.nix), with staging still done in magit. Requires the difftastic
;; package above. Setup and keys: config.el.
(package! magit-difftastic)
