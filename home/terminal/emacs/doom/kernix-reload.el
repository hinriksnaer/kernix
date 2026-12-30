;;; kernix-reload.el -*- lexical-binding: t; -*-
;;
;; `+kernix/reload' loads a rebuilt configuration into the running Emacs, so a
;; rebuild does not mean a restart; `kernix rebuild' calls it in every live
;; Emacs (cli/kernix.sh).
;;
;; Loaded from config.el.

(require 'cl-lib)
(require 'seq)

;; A running Emacs keeps the build it started from: its DOOMDIR and package
;; paths are store paths of that generation. `kernix rebuild' calls
;; `+kernix/reload' in every live Emacs, so a changed setting (key, hook,
;; face, variable, helper) applies without a restart. What it cannot do is
;; swap packages or programs under a running Emacs, which would mix two
;; versions of the same package; it says so and leaves the session alone.

(defvar +kernix--loaded-doomdir (getenv "DOOMDIR")
  "The DOOMDIR whose configuration this Emacs has loaded.")

(defconst +kernix--wrapper "~/.nix-profile/bin/emacs"
  "The Emacs wrapper of the active Home Manager generation.")

(defun +kernix--wrapper-strings (regexp)
  "All matches of REGEXP (group 0) in the Emacs wrapper binary."
  (let ((wrapper (file-truename (expand-file-name +kernix--wrapper)))
        matches)
    (when (file-exists-p wrapper)
      (with-temp-buffer
        (set-buffer-multibyte nil)
        (insert-file-contents-literally wrapper)
        (while (re-search-forward regexp nil t)
          (push (match-string 0) matches))))
    (nreverse matches)))

(defun +kernix--profile-doomdir ()
  "DOOMDIR of the latest rebuild, read from the Emacs wrapper, or nil."
  (when-let* ((hit (car (+kernix--wrapper-strings
                         "DOOMDIR=/nix/store/[^[:space:][:cntrl:]]+"))))
    (substring hit (length "DOOMDIR="))))

(defun +kernix--profile-bin-dirs ()
  "The program directories the latest Emacs wrapper adds to PATH."
  (let ((best ""))
    (dolist (m (+kernix--wrapper-strings
                (concat "/nix/store/[^[:space:][:cntrl:]:]+/bin"
                        "\\(:/nix/store/[^[:space:][:cntrl:]:]+/bin\\)*")))
      (when (> (length m) (length best))
        (setq best m)))
    (split-string best ":" t)))

(defun +kernix--file-string (file)
  "Contents of FILE, or nil when it does not exist."
  (when (file-exists-p file)
    (with-temp-buffer
      (insert-file-contents file)
      (buffer-string))))

(defun +kernix--restart-reasons (old new)
  "Why a reload from the OLD to the NEW DOOMDIR is not enough, as strings."
  (append
   (cl-loop for f in '("init.el" "packages.el")
            unless (and old
                        (equal (+kernix--file-string (expand-file-name f old))
                               (+kernix--file-string (expand-file-name f new))))
            collect f)
   (when (seq-remove (lambda (d) (member d exec-path))
                     (+kernix--profile-bin-dirs))
     (list "programs on PATH"))))

;;;###autoload
(defun +kernix/reload ()
  "Load the configuration of the latest rebuild into this running Emacs.
Settings are added or overridden; one that was deleted from config.el stays
until a restart. When modules, packages or programs changed it does nothing
and says a restart is needed. Return a one-line status."
  (interactive)
  (let ((new (+kernix--profile-doomdir))
        (old +kernix--loaded-doomdir))
    (cond
     ((not new) "No Home Manager Emacs found; nothing reloaded")
     ((equal new old) "Already on the latest configuration")
     (t
      (let ((reasons (+kernix--restart-reasons old new)))
        (if reasons
            (format "Restart needed, not reloaded: %s changed"
                    (string-join reasons ", "))
          (condition-case err
              (progn (load (expand-file-name "config.el" new) nil t)
                     (setq +kernix--loaded-doomdir new)
                     "Reloaded the configuration")
            (error (format "Reload failed partway (%s); restart to be sure"
                           (error-message-string err))))))))))

(provide 'kernix-reload)
