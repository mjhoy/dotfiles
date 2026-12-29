;;; -*- lexical-binding: t; -*-

(require 'init-basic)

;; needs to be set before org is loaded.
(setopt org-export-backends '(ascii html md latex odt))

;; Fix for a strange font-face race condition that seems to cause an intermittent crash.
;; If these are not set, org-agenda will make some `char-displayable-p` calls which runs
;; some C functions around font lookups that cause segfaults.
;; https://debbugs.gnu.org/cgi/bugreport.cgi?bug=82169
;; TODO: remove once on Emacs 31.2, which has the fix.
(setopt org-agenda-block-separator ?─)
(setopt org-agenda-time-grid
        '((daily today require-timed)
          (800 1000 1200 1400 1600 1800 2000)
          " ┄┄┄┄┄ "
          "┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄"))
(setopt org-agenda-current-time-string
        "← now ───────────────────────────────────────────────")

(require 'org)
(require 'org-id)
(require 'org-clock)
(require 'org-habit)

;; Personal library to query my org todos.
(require 'org-query)

(setopt org-id-link-to-org-use-id 'use-existing)

(setopt org-startup-indented t)

(defvar mjhoy/personal-org-directory "~/org/")

(setopt org-directory
        (if (file-directory-p "~/work-org/")
            "~/work-org/"
          mjhoy/personal-org-directory))

(defvar mjhoy/work-org-p
  (not (equal org-directory mjhoy/personal-org-directory)))

(when mjhoy/work-org-p
  (setopt org-id-extra-files
          (list (concat mjhoy/personal-org-directory "projects.org")
                (concat mjhoy/personal-org-directory "inbox.org"))))

(setopt org-default-notes-file (concat org-directory "inbox.org"))

(setopt org-imenu-depth 5)

(setopt org-list-allow-alphabetical t)

(add-hook 'org-store-link-functions 'org-eww-store-link)
(defun org-eww-store-link ()
  "Store a link to the url of a eww buffer."
  (when (eq major-mode 'eww-mode)
    (org-store-link-props
     :type "eww"
     :link (if (< emacs-major-version 25)
               eww-current-url
             (eww-current-url))
     :url (url-view-url t)
     :description (if (< emacs-major-version 25)
                      (or eww-current-title eww-current-url)
                    (or (plist-get eww-data :title)
                        (eww-current-url))))))

;; add a "digression" and "aside" template for writing
(add-to-list 'org-structure-template-alist
             '("d" . "digression"))
(add-to-list 'org-structure-template-alist
             '("as" . "aside"))

;; Makes an entry for an invoice with some basic info filled in.
(defun mjhoy/org-generate-invoice-item ()
  "Inserts an invoice headline."
  (interactive)
  (progn
    (org-insert-heading)
    (insert "Invoice #")
    (insert (format-time-string "%Y%m%d01"))
    (org-id-get-create)
    (org-insert-heading-respect-content)
    (org-demote)
    (insert "Timesheet")
    ))

;; abbrevs
(define-abbrev org-mode-abbrev-table "\l" "\lambda")
(define-abbrev org-mode-abbrev-table "\lra" "\leftrightarrow")

;; e.g., archive/inbox.org_2022_archive
(setopt org-archive-location
      (format "archive/%%s_%s_archive::" (format-time-string "%Y")))

;; org-mode hook
(defun mjhoy/org-mode-hook ()
  "My org-mode-hook function."
  (auto-fill-mode 1))

(add-hook 'org-mode-hook 'mjhoy/org-mode-hook)

(require 'init-org/agenda)
(require 'init-org/shortcuts)
(require 'init-org/todo)
(require 'init-org/code)
(require 'init-org/captures)
(require 'init-org/bindings)

(provide 'init-org)
