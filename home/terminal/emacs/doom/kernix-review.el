;;; kernix-review.el -*- lexical-binding: t; -*-
;;
;; Commands for reviewing uncommitted changes, on top of magit and Ediff:
;; `+kernix/show-diff' shows the working tree against HEAD as one magit
;; diff, and `+kernix/ediff-changes' walks every modified file side by side,
;; one Ediff session after the other (`+kernix/ediff-next-file' moves on).
;; They exist because an agent can call them through `emacsclient --eval' to
;; put a review in front of the user; the keys are in config.el (`SPC g').
;;
;; Everything is shown in the main area, never in the agent's side window:
;; the window helpers come from kernix-agent.el, which config.el loads first.

(require 'seq)

(defvar +kernix--ediff-queue nil
  "Files still to review in the running `+kernix/ediff-changes' walk.")

(defvar +kernix--ediff-total 0
  "Number of files in the running `+kernix/ediff-changes' walk.")

(defvar +kernix--ediff-root nil
  "Repository root of the running `+kernix/ediff-changes' walk.")

;;;###autoload
(defun +kernix/show-diff (&optional keep-focus)
  "Show the unified diff of the working tree against HEAD in the main area."
  (interactive)
  (let ((default-directory (+kernix--root))
        (magit-display-buffer-function
         (lambda (buffer) (+kernix--show buffer keep-focus))))
    (magit-diff-working-tree "HEAD")
    (buffer-name)))

;;;###autoload
(defun +kernix/ediff-file (file &optional root)
  "Show FILE side by side: HEAD on the left, the working tree on the right.
FILE is relative to ROOT (default: the project root), or absolute."
  (interactive (list (read-file-name "Ediff changes in: " (+kernix--root))))
  (let* ((root (or root (+kernix--root)))
         (default-directory root))
    ;; Ediff lays itself out from the selected window, so make that a main
    ;; window, never the chat.
    (select-window (+kernix--main-window))
    ;; magit marks the command interactive-only, but it takes plain
    ;; arguments: revision A, revision B (nil = working tree), file A, file B.
    (let ((file (file-relative-name file root)))
      (with-suppressed-warnings ((interactive-only magit-ediff-compare))
        (magit-ediff-compare "HEAD" nil file file)))))

(defun +kernix--changed-files (root)
  "Files under ROOT that are modified against HEAD and so have two sides."
  (let ((default-directory root))
    (split-string
     (shell-command-to-string "git diff --name-only --diff-filter=M HEAD")
     "\n" t)))

(defun +kernix--ediff-open-next ()
  "Open the next file of the walk in Ediff."
  (let ((file (pop +kernix--ediff-queue)))
    (message "Ediff %d of %d: %s"
             (- +kernix--ediff-total (length +kernix--ediff-queue))
             +kernix--ediff-total file)
    (+kernix/ediff-file file +kernix--ediff-root)))

;;;###autoload
(defun +kernix/ediff-changes ()
  "Review every modified file side by side, one Ediff session after another.
`+kernix/ediff-next-file' quits the current session and opens the next. Files
that are new or deleted have no second side and are skipped."
  (interactive)
  (let ((root (+kernix--root)))
    (setq +kernix--ediff-root root
          +kernix--ediff-queue (+kernix--changed-files root)
          +kernix--ediff-total (length +kernix--ediff-queue))
    (unless +kernix--ediff-queue
      (user-error "No modified files to compare"))
    (+kernix--ediff-open-next)))

(defun +kernix--ediff-control-buffer ()
  "The control buffer of the running Ediff session, or nil."
  (seq-find (lambda (b)
              (provided-mode-derived-p
               (buffer-local-value 'major-mode b) 'ediff-mode))
            (buffer-list)))

;;;###autoload
(defun +kernix/ediff-next-file ()
  "Quit the running Ediff session and open the next file of the walk."
  (interactive)
  (unless +kernix--ediff-queue
    (user-error "No more modified files"))
  (when-let* ((control (+kernix--ediff-control-buffer)))
    (with-current-buffer control
      (ediff-really-quit nil)))
  (+kernix--ediff-open-next))

(provide 'kernix-review)
