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

;; ECA (Editor Code Assistant) -- AI pair programming, start with `SPC e e'
;; (keys and first-time login: config.el). The server binary comes from Nix
;; (../default.nix), not ECA's downloader.
(package! eca)

;; Structure-aware diffs inside magit (`difft' from ../default.nix): a moved
;; or reformatted function shows as that, not as a block of deletions and
;; additions. Complements Ediff, which compares lines. Keys: config.el.
(package! difftastic)

;; Magit's diffs rendered side by side by difftastic (`difft', from
;; ../default.nix), with staging still done in magit. Requires the difftastic
;; package above. Setup and keys: config.el.
(package! magit-difftastic)
