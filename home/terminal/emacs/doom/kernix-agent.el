;;; kernix-agent.el -*- lexical-binding: t; -*-
;;
;; Commands for showing things to the user from outside Emacs, in the session
;; that hosts the agent. An agent, or a hook of its harness, calls them
;; through `emacsclient --eval', so one short, stable call replaces a
;; window-juggling one-liner, and the layout rules live here instead of in
;; every call. Nothing here depends on which harness is calling.
;;
;; The layout they keep: the agent (Claude Code) is a dedicated side window
;; on the right (config.el), and everything shown here goes into the main
;; area on its left. They never touch the agent's window. By default they
;; move the cursor to what they show, because the caller is navigating the
;; user there; pass KEEP-FOCUS to leave the cursor where it is.
;;
;; `+kernix/show-file' shows a file, optionally at a line, so the user can
;; follow an edit as it is made. `+kernix/follow-edit' is what a harness
;; calls after each edit: Claude Code does, from a hook
;; (home/agents/follow-edit.sh). It also refreshes magit, which would
;; otherwise show the state from before the edit.
;;
;; Loaded from config.el. kernix-review.el uses the window helpers here.

(require 'cl-lib)
(require 'pulse)
(require 'seq)

(defun +kernix--root ()
  "Project root of the current buffer, or its directory."
  (or (and (fboundp 'doom-project-root) (doom-project-root))
      default-directory))

(defun +kernix--main-window ()
  "A window of the main area, never a side window such as the agent's."
  (or (seq-find (lambda (w)
                  (and (not (window-parameter w 'window-side))
                       (not (window-minibuffer-p w))))
                (window-list))
      (user-error "No main window to show anything in")))

(defun +kernix--show (buffer &optional keep-focus)
  "Show BUFFER in the main area and return its window.
Select the window unless KEEP-FOCUS."
  (let ((win (or (get-buffer-window buffer)
                 (+kernix--main-window))))
    (set-window-buffer win buffer)
    (unless keep-focus
      (select-window win))
    win))

;;;###autoload
(defun +kernix/show-file (file &optional line keep-focus count)
  "Show FILE in the main area, at LINE (1-based) when given.
The COUNT lines from LINE (default 1) flash briefly, so the eye finds the
change. FILE is relative to the project root, or absolute. This is how an
agent lets the user watch a file it has just edited."
  (interactive "fFile: ")
  (let* ((path (expand-file-name file (+kernix--root)))
         ;; An open buffer is reused as it is: `find-file-noselect' would ask
         ;; "changed on disk; reread?" in the minibuffer, and a caller on the
         ;; other end of `emacsclient' cannot answer that.
         (buffer (or (find-buffer-visiting path)
                     (find-file-noselect path)))
         (win (progn
                ;; A file just edited on disk: show the new content, but never
                ;; throw away unsaved changes.
                (with-current-buffer buffer
                  (when (and (not (buffer-modified-p))
                             (not (verify-visited-file-modtime buffer)))
                    (revert-buffer 'ignore-auto 'dont-ask 'preserve-modes)))
                (+kernix--show buffer keep-focus))))
    (when line
      (with-selected-window win
        (goto-char (point-min))
        (forward-line (1- line))
        (recenter)
        ;; Built-in, so nothing to install: a fading highlight, not a mark
        ;; that stays behind.
        (let ((pulse-delay 0.05)
              (pulse-iterations 20))
          (pulse-momentary-highlight-region
           (line-beginning-position)
           (save-excursion (forward-line (max 1 (or count 1))) (point))))))
    (buffer-name buffer)))

;;; Following an agent's edits

(defvar +kernix-follow-edits 'show
  "What happens in the main area when an agent edits a file.
nil leaves it alone; `show' displays the file at the change without moving
the cursor; `jump' also moves the cursor there.")

;;;###autoload
(defun +kernix/follow-edit (file &optional line count)
  "Show FILE, which an agent has just edited, per `+kernix-follow-edits'.
LINE is the first changed line and COUNT how many lines to flash there.
This is the one entry point for every harness, so the user's choice in
`+kernix-follow-edits' holds for all of them. Open magit buffers are
refreshed either way, except while one is being read: the agent changes
files behind magit's back. Returns nil when nothing was shown."
  (when (file-exists-p file)
    ;; Never let a display problem reach the agent; the edit already happened.
    (with-demoted-errors "kernix follow edit: %S"
      (when (and (featurep 'magit)
                 (not (with-current-buffer (window-buffer)
                        (derived-mode-p 'magit-mode))))
        (let ((default-directory (file-name-directory (expand-file-name file))))
          (magit-refresh-all)))
      (when +kernix-follow-edits
        (+kernix/show-file file line
                           (not (eq +kernix-follow-edits 'jump))
                           count)))))

(provide 'kernix-agent)
