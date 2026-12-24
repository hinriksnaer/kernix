;;; kernix-agent.el -*- lexical-binding: t; -*-
;;
;; Commands for showing things to the user from outside Emacs, in the session
;; that hosts the ECA chat. An agent calls them through `emacsclient --eval',
;; so one short, stable call replaces a window-juggling one-liner, and the
;; layout rules live here instead of in every call.
;;
;; The layout they keep: the ECA chat is a dedicated side window on the right
;; (config.el), and everything shown here goes into the main area on its left.
;; They never touch the chat window. By default they move the cursor to what
;; they show, because the caller is navigating the user there; pass KEEP-FOCUS
;; to leave the cursor where it is.
;;
;; `+kernix/show-file' shows a file, optionally at a line, so the user can
;; follow an edit as it is made. `+kernix/show-diff' shows the working tree
;; against HEAD. Side by side is Ediff: magit has no such mode.
;; `+kernix/ediff-changes' walks every modified file, one Ediff session after
;; the other.
;;
;; `+kernix/shell-mirror' shows every shell and git command ECA runs, live, in
;; a window at the bottom of the main area.
;;
;; `+kernix/reload' loads a rebuilt configuration into the running Emacs, so a
;; rebuild does not mean a restart; `kernix rebuild' calls it.
;;
;; Loaded from config.el.

(require 'cl-lib)
(require 'pulse)
(require 'seq)

(defvar +kernix--ediff-queue nil
  "Files still to review in the running `+kernix/ediff-changes' walk.")

(defvar +kernix--ediff-total 0
  "Number of files in the running `+kernix/ediff-changes' walk.")

(defvar +kernix--ediff-root nil
  "Repository root of the running `+kernix/ediff-changes' walk.")

(defun +kernix--root ()
  "Project root of the current buffer, or its directory."
  (or (and (fboundp 'doom-project-root) (doom-project-root))
      default-directory))

(defun +kernix--main-window ()
  "A window of the main area, never a side window such as the ECA chat."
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
  (let* ((buffer (find-file-noselect (expand-file-name file (+kernix--root))))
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

;;; Following ECA's edits

(defvar +kernix-follow-edits 'show
  "What happens in the main area when ECA edits a file.
nil leaves it alone; `show' displays the file at the change without moving
the cursor; `jump' also moves the cursor there.")

(defun +kernix--first-change (diff)
  "First change in the unified DIFF as (LINE . COUNT), or nil.
LINE is where it starts in the new file and COUNT how many lines were added
there (at least 1, so a pure deletion still marks its place)."
  (when (and (stringp diff)
             (string-match "^@@ -[0-9,]+ \\+\\([0-9]+\\)" diff))
    (let ((line (string-to-number (match-string 1 diff)))
          (rest (cdr (split-string (substring diff (match-end 0)) "\n")))
          start (added 0))
      ;; Skip context to the first added or removed line, then count the
      ;; added lines until context or the next hunk ends the change.
      (catch 'done
        (dolist (l rest)
          (cond ((string-prefix-p "@@" l) (throw 'done nil))
                ((string-prefix-p "+" l)
                 (unless start (setq start line))
                 (cl-incf added) (cl-incf line))
                ((string-prefix-p "-" l)
                 (unless start (setq start line)))
                (start (throw 'done nil))
                (t (cl-incf line)))))
      (when start
        (cons start (max 1 added))))))

(defun +kernix--follow-edit-h (_session content)
  "Show the file ECA has just edited, per `+kernix-follow-edits'.
For `eca-chat-tool-call-functions'; CONTENT is the tool call."
  (let ((details (plist-get content :details)))
    (when (and +kernix-follow-edits
               (equal (plist-get content :type) "toolCalled")
               (equal (plist-get details :type) "fileChange")
               (plist-get details :path)
               (file-exists-p (plist-get details :path)))
      ;; Never let a display problem interrupt ECA; the edit already happened.
      (with-demoted-errors "kernix follow edit: %S"
        (let ((change (+kernix--first-change (plist-get details :diff))))
          (+kernix/show-file (plist-get details :path)
                             (car change)
                             (not (eq +kernix-follow-edits 'jump))
                             (cdr change)))))))

;;; The agent shell: every command ECA runs, live

;; ECA runs its shell and git commands through `kernix-eca-shell'
;; (home/agents/eca-shell.sh), which runs them as bash would and copies the
;; output to a file. It calls `+kernix/shell-mirror' with that file, and a
;; `tail' process feeds it into one read-only buffer, shown in a window at
;; the bottom of the main area. The command is not run by Emacs, so its
;; environment, exit status and timeout are exactly what ECA expects; this
;; only lets the user watch. The window opens with the first command and
;; closes `+kernix-shell-linger' seconds after the last one has finished,
;; unless the user opened it themselves; `SPC e c' hides and shows it.

(defvar +kernix-shell-mirror t
  "Non-nil: show the commands ECA runs in the agent shell window.")

(defconst +kernix-shell-buffer "*kernix-shell*"
  "Buffer holding the log of the commands an agent ran.")

(defvar +kernix-shell-max-size 200000
  "Characters the agent shell keeps; when over, the older half is dropped.")

(defvar +kernix--shell-keywords
  '(("^\\$ .*" . 'bold)
    ("^\\[exit 0,.*\\]$" . 'success)
    ("^\\[exit [1-9].*\\]$" . 'error))
  "Font-lock keywords of `+kernix-shell-mode'.")

(define-derived-mode +kernix-shell-mode special-mode "Agent-shell"
  "Read-only log of the commands an agent runs, with their output."
  (setq-local font-lock-defaults '((+kernix--shell-keywords) t)))

(defun +kernix--shell-buffer ()
  "The agent shell buffer, in its mode."
  (let ((buffer (get-buffer-create +kernix-shell-buffer)))
    (with-current-buffer buffer
      (unless (derived-mode-p '+kernix-shell-mode)
        (+kernix-shell-mode)))
    buffer))

(defun +kernix--shell-display (buffer)
  "Show BUFFER in a bottom side window, without selecting it."
  (or (get-buffer-window buffer t)
      (display-buffer-in-side-window
       buffer '((side . bottom)
                (slot . 0)
                (window-height . 12)
                (dedicated . side)
                (window-parameters . ((no-delete-other-windows . t)))))))

(defun +kernix--shell-filter (proc string)
  "Append STRING from PROC to the agent shell, following it where it ends."
  (let ((buffer (process-buffer proc)))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (let ((inhibit-read-only t)
              (following (seq-filter
                          (lambda (w) (= (window-point w) (point-max)))
                          (get-buffer-window-list buffer nil t))))
          (save-excursion
            (goto-char (point-max))
            (insert (ansi-color-apply string)))
          (dolist (w following)
            (set-window-point w (point-max)))
          (when (> (buffer-size) +kernix-shell-max-size)
            (delete-region (point-min)
                           (- (point-max) (/ +kernix-shell-max-size 2)))))))))

(defvar +kernix-shell-linger 5
  "Seconds the agent shell window stays after the last command has finished.
It only closes itself when a command opened it; a window the user opened with
`+kernix/shell-toggle' stays. nil keeps it open.")

(defvar +kernix--shell-auto nil
  "Non-nil when the agent shell window was opened by a command, not the user.")

(defvar +kernix--shell-timer nil
  "Timer that closes the agent shell window after `+kernix-shell-linger'.")

(defun +kernix--shell-running-p ()
  "Non-nil while a command is still being mirrored."
  (seq-some (lambda (p)
              (and (process-live-p p)
                   (string-prefix-p "kernix-shell" (process-name p))))
            (process-list)))

(defun +kernix--shell-close ()
  "Close the agent shell window if a command opened it and none is running."
  (setq +kernix--shell-timer nil)
  (if (+kernix--shell-running-p)
      (+kernix--shell-schedule-close)
    (when +kernix--shell-auto
      (setq +kernix--shell-auto nil)
      (when-let* ((win (get-buffer-window +kernix-shell-buffer)))
        (ignore-errors (delete-window win))))))

(defun +kernix--shell-schedule-close ()
  "Close the agent shell window `+kernix-shell-linger' seconds from now."
  (when (timerp +kernix--shell-timer)
    (cancel-timer +kernix--shell-timer))
  (setq +kernix--shell-timer nil)
  (when (and +kernix-shell-linger +kernix--shell-auto)
    (setq +kernix--shell-timer
          (run-with-timer +kernix-shell-linger nil #'+kernix--shell-close))))

(defun +kernix--shell-sentinel (proc _event)
  "Delete the log file of PROC once its `tail' has finished reading it.
Then, when it was the last command, start the countdown to closing."
  (unless (process-live-p proc)
    (when-let* ((file (process-get proc 'file)))
      (ignore-errors (delete-file file)))
    (unless (+kernix--shell-running-p)
      (+kernix--shell-schedule-close))))

;;;###autoload
(defun +kernix/shell-mirror (file pid)
  "Show FILE, which the process PID is still writing, in the agent shell.
Called by `kernix-eca-shell' over `emacsclient'. Signals an error when the
mirror is off, which makes the wrapper just run the command."
  (unless +kernix-shell-mirror
    (user-error "The agent shell is off"))
  (let ((buffer (+kernix--shell-buffer)))
    ;; A new command: keep the window, and own it only if we open it here.
    (when (timerp +kernix--shell-timer)
      (cancel-timer +kernix--shell-timer)
      (setq +kernix--shell-timer nil))
    (unless (get-buffer-window buffer t)
      (setq +kernix--shell-auto t))
    (+kernix--shell-display buffer)
    (let ((proc (make-process
                 :name "kernix-shell"
                 :buffer buffer
                 :command (list "tail" "-n" "+1" "-s" "0.2" "-f"
                                "--pid" (number-to-string pid) file)
                 :connection-type 'pipe
                 :noquery t
                 :filter #'+kernix--shell-filter
                 :sentinel #'+kernix--shell-sentinel)))
      (process-put proc 'file file)
      "mirrored")))

;;;###autoload
(defun +kernix/shell-toggle ()
  "Show or hide the agent shell window."
  (interactive)
  (let ((buffer (+kernix--shell-buffer)))
    (if-let* ((win (get-buffer-window buffer)))
        (delete-window win)
      ;; Opened by the user: it stays until they close it.
      (setq +kernix--shell-auto nil)
      (+kernix--shell-display buffer))))

;;; Reloading after a rebuild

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

(provide 'kernix-agent)
