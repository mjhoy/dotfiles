;;; org-query-test.el --- Tests for org-query -*- lexical-binding: t -*-

;;; Commentary:
;; Run with: emacs -batch -l ert -l org-query-test.el -f ert-run-tests-batch-and-exit

;;; Code:

(require 'ert)
(require 'org)

;; Load org-query from site-lisp directory
(add-to-list 'load-path (expand-file-name "../../site-lisp/org-query" (file-name-directory load-file-name)))
(require 'org-query)

(defvar org-query-test-fixture-dir
  (expand-file-name "fixtures" (file-name-directory load-file-name))
  "Directory containing test org files.")

(defmacro org-query-test-with-fixtures (&rest body)
  "Execute BODY with `org-agenda-files' set to test fixtures."
  `(let ((org-agenda-files (list
                            (expand-file-name "inbox.org" org-query-test-fixture-dir)
                            (expand-file-name "projects.org" org-query-test-fixture-dir)
                            (expand-file-name "agenda.org" org-query-test-fixture-dir))))
     ,@body))

(defun org-query-test-get-headings (entries)
  "Extract headings from ENTRIES."
  (mapcar (lambda (e) (plist-get e :heading)) entries))

(ert-deftest org-query-test-get-entries-returns-list ()
  "Test that org-query--get-entries returns a list."
  (org-query-test-with-fixtures
   (let ((entries (org-query--get-entries '())))
     (should (listp entries))
     ;; inbox: 3, projects: 8, agenda: 2 = 13 total
     (should (= (length entries) 13)))))

(ert-deftest org-query-test-active-filters-correctly ()
  "Test that org-query-active only returns active states."
  (org-query-test-with-fixtures
   (let ((active (org-query--get-entries (list #'org-query--active-p)))
         (active-states '("TODO" "NEXT" "DOING" "REVIEW" "DEPLOY")))
     (dolist (entry active)
       (should (member (plist-get entry :state) active-states)))
     (should (= (length active) 8)))))

(ert-deftest org-query-test-next-filters-correctly ()
  "Test that org-query--next-p only returns NEXT entries."
  (org-query-test-with-fixtures
   (let* ((entries (org-query--get-entries (list #'org-query--next-p)))
          (headings (org-query-test-get-headings entries)))
     (should (= (length entries) 2))
     (should (member "Write documentation" headings))
     (should (member "Prepare presentation" headings)))))

(ert-deftest org-query-test-sorts-by-priority ()
  "Entries sort A, B, C, then no priority, keeping file order among equals."
  (let* ((dir (make-temp-file "org-query-priority-" t))
         (file (expand-file-name "queue.org" dir))
         (org-agenda-files (list file))
         (org-todo-keywords '((sequence "TODO" "NEXT" "|" "DONE"))))
    (unwind-protect
        (progn
          (with-temp-file file
            (insert "* NEXT None first\n"
                    "* NEXT [#C] Low\n"
                    "* NEXT [#B] Middle\n"
                    "* TODO [#A] Not next\n"
                    "* NEXT None second\n"
                    "* NEXT [#A] High first\n"
                    "* NEXT [#A] High second\n"))
          (let ((entries (org-query--get-entries (list #'org-query--next-p))))
            (should (equal (org-query-test-get-headings entries)
                           '("High first" "High second" "Middle" "Low"
                             "None first" "None second")))
            (should (equal (mapcar (lambda (e) (plist-get e :priority)) entries)
                           '("A" "A" "B" "C" nil nil))))
          (let ((json (org-query-test-read-result (org-query-json! "next"))))
            (should (equal "A" (alist-get 'priority (aref json 0))))
            (should-not (assq 'priority (aref json 4)))))
      (let ((buf (get-file-buffer file)))
        (when buf (kill-buffer buf)))
      (delete-directory dir t))))

(ert-deftest org-query-test-scheduled-filters-correctly ()
  "Test that org-query--scheduled-p only returns scheduled entries."
  (org-query-test-with-fixtures
   (let* ((entries (org-query--get-entries (list #'org-query--scheduled-p)))
          (headings (org-query-test-get-headings entries)))
     (should (= (length entries) 1))
     (should (member "Morning standup" headings)))))

(ert-deftest org-query-test-deadlines-filters-correctly ()
  "Test that org-query--has-deadline-p only returns entries with deadlines."
  (org-query-test-with-fixtures
   (let* ((entries (org-query--get-entries (list #'org-query--has-deadline-p)))
          (headings (org-query-test-get-headings entries)))
     (should (= (length entries) 1))
     (should (member "Prepare presentation" headings)))))

(ert-deftest org-query-test-tags-filter ()
  "Test that org-query--tags-filter filters by tag."
  (org-query-test-with-fixtures
   (let* ((entries (org-query--get-entries (list (org-query--tags-filter '("code")))))
          (headings (org-query-test-get-headings entries)))
     (should (= (length entries) 2))
     (should (member "Add tests" headings))
     (should (member "Code review needed" headings)))))

(defvar org-query-test-dir nil
  "Temp directory holding fixture copies during write tests.")

(defmacro org-query-test-with-temp-fixtures (&rest body)
  "Run BODY with writable copies of the fixtures bound as the agenda files.
Binds `org-query-test-dir' to the temp directory; `org-default-notes-file' is its inbox.org."
  `(let* ((org-query-test-dir (file-truename (make-temp-file "org-query-test-" t)))
          (temporary-file-directory (file-name-as-directory org-query-test-dir))
          (org-agenda-files nil)
          (org-log-into-drawer "LOGBOOK")
          (org-id-track-globally nil)
          (org-default-notes-file (expand-file-name "inbox.org" org-query-test-dir)))
     (unwind-protect
         (progn
           (dolist (name '("inbox.org" "projects.org" "agenda.org"))
             (copy-file (expand-file-name name org-query-test-fixture-dir)
                        (expand-file-name name org-query-test-dir)))
           (setq org-agenda-files
                 (mapcar (lambda (name) (expand-file-name name org-query-test-dir))
                         '("inbox.org" "projects.org" "agenda.org")))
           ,@body)
       (dolist (buf (buffer-list))
         (let ((name (buffer-file-name buf)))
           (when (and name (string-prefix-p (file-truename org-query-test-dir)
                                            (file-truename name)))
             (with-current-buffer buf (set-buffer-modified-p nil))
             (kill-buffer buf))))
       (delete-directory org-query-test-dir t))))

(defun org-query-test-file-string (path)
  (with-temp-buffer
    (insert-file-contents path)
    (buffer-string)))

(defun org-query-test-read-result (path)
  "Parse JSON at PATH as an alist, then delete PATH."
  (prog1 (with-temp-buffer
           (insert-file-contents path)
           (goto-char (point-min))
           (json-read))
    (delete-file path)))

(defun org-query-test-project (name)
  (expand-file-name name org-query-test-dir))

(ert-deftest org-query-test-output-files-are-unique ()
  "Each query writes its JSON to a fresh output file."
  (org-query-test-with-temp-fixtures
   (let ((a (org-query-json! "todos"))
         (b (org-query-json! "todos")))
     (should (file-exists-p a))
     (should-not (equal a b))
     (delete-file a)
     (delete-file b))))

(ert-deftest org-query-test-set-state-logs-to-logbook ()
  "Changing state records the transition in the entry's LOGBOOK drawer."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-project "projects.org"))
          (result (org-query-test-read-result
                   (org-query-set-state! file 7 "Add tests" "REVIEW")))
          (text (org-query-test-file-string file)))
     (should (equal (alist-get 'state result) "REVIEW"))
     (should (equal (alist-get 'heading result) "Add tests"))
     (should (= (alist-get 'line result) 7))
     (should (string-match-p "^\\*\\* REVIEW Add tests" text))
     (should (string-match-p
              "^:LOGBOOK:\n- State \"REVIEW\" +from \"TODO\" +\\[[^]]+\\]\n:END:"
              text)))))

(ert-deftest org-query-test-set-state-logs-with-local-post-command-hook ()
  "A buffer-local post-command-hook neither blocks nor leaks the state log."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-project "projects.org")))
     (with-current-buffer (find-file-noselect file)
       (add-hook 'post-command-hook #'ignore nil t))
     (org-query-set-state! file 7 "Add tests" "REVIEW")
     (should (string-match-p
              "^:LOGBOOK:\n- State \"REVIEW\" +from \"TODO\" +\\[[^]]+\\]\n:END:"
              (org-query-test-file-string file)))
     (should-not (memq 'org-add-log-note (default-value 'post-command-hook))))))

(ert-deftest org-query-test-set-state-same-state-is-noop ()
  "Setting an entry to the state it already has leaves the file unchanged."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-project "projects.org"))
          (before (org-query-test-file-string file))
          (result (org-query-test-read-result
                   (org-query-set-state! file 7 "Add tests" "TODO"))))
     (should (equal (alist-get 'state result) "TODO"))
     (should (equal before (org-query-test-file-string file))))))

(ert-deftest org-query-test-set-state-leaves-windows-alone ()
  "Changing state opens no note buffer and keeps the window layout."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-project "projects.org"))
         (config (current-window-configuration)))
     (find-file-noselect file)
     (org-query-set-state! file 7 "Add tests" "REVIEW")
     (should (compare-window-configurations config (current-window-configuration)))
     (should-not (get-buffer "*Org Note*")))))

(ert-deftest org-query-test-set-state-rejects-other-states ()
  "Unsettable states, and WAIT without a reason, fail without writing."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-project "projects.org"))
          (before (org-query-test-file-string file)))
     (dolist (state '("DONE" "WAIT" "HOLD" "CANCELED" "bogus" ""))
       (should-error (org-query-set-state! file 7 "Add tests" state)))
     (should (equal before (org-query-test-file-string file))))))

(ert-deftest org-query-test-set-state-wait-needs-reason ()
  "WAIT needs a non-blank reason, which is logged as a multi-line note."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-project "projects.org"))
          (before (org-query-test-file-string file)))
     (should-error (org-query-set-state! file 7 "Add tests" "WAIT" " \n"))
     (should (equal before (org-query-test-file-string file)))
     (let ((result (org-query-test-read-result
                    (org-query-set-state! file 7 "Add tests" "WAIT"
                                          "Asked \"Sam\" about X\nsecond line"))))
       (should (equal (alist-get 'state result) "WAIT")))
     (should (string-match-p
              (concat "^\\*\\* WAIT Add tests +:code:\n:LOGBOOK:\n"
                      "- State \"WAIT\" +from \"TODO\" +\\[[^]]+\\] \\\\\\\\\n"
                      "  Asked \"Sam\" about X\n  second line\n:END:")
              (org-query-test-file-string file))))))

(ert-deftest org-query-test-set-state-optional-reason ()
  "A reason given with a state change is logged under the state item."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-project "projects.org")))
     (org-query-set-state! file 7 "Add tests" "REVIEW" "spec passes")
     (should (string-match-p
              "- State \"REVIEW\" +from \"TODO\" +\\[[^]]+\\] \\\\\\\\\n  spec passes\n:END:"
              (org-query-test-file-string file))))))

(defun org-query-test-long-lines (text)
  "Return the non-heading lines of TEXT longer than the default `fill-column'."
  (seq-filter (lambda (l) (and (> (length l) (default-value 'fill-column))
                               (not (string-prefix-p "*" l))))
              (split-string text "\n")))

(defconst org-query-test-long
  (mapconcat #'identity (make-list 30 "lorem ipsum") " "))

(ert-deftest org-query-test-fill-note-and-reason ()
  "Long notes and reasons wrap to fill-column, keeping short lines as given."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-project "projects.org")))
     (org-query-add-note! file 7 "Add tests"
                          (concat "short one\nshort two\n" org-query-test-long))
     (org-query-set-state! file 7 "Add tests" "REVIEW" org-query-test-long)
     (let ((text (org-query-test-file-string file)))
       (should-not (org-query-test-long-lines text))
       (should (string-match-p "\n  short one\n  short two\n  lorem ipsum" text))
       (should (string-match-p "ipsum\n  lorem ipsum lorem" text))
       (should (string-match-p "^\\*\\* REVIEW Code review needed" text))
       (should (= 13 (length (org-query--get-entries '()))))))))

(ert-deftest org-query-test-fill-body ()
  "Appended prose and list items wrap; tables and blocks stay as given."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file "* TODO A\nkeep\n* TODO B\n"))
          (table (concat "| " org-query-test-long " |"))
          (block (concat "#+begin_src sh\n" org-query-test-long "\n#+end_src"))
          (item (concat "- " org-query-test-long))
          (stars (concat (mapconcat #'identity (make-list 30 "*") " ")
                         " " org-query-test-long)))
     (org-query-append-body! file 1 "A"
                             (concat "one\ntwo\n" org-query-test-long "\n" item
                                     "\n" table "\n" block "\nword " stars))
     (let ((text (org-query-test-file-string file)))
       (should (string-match-p "keep\none\ntwo\nlorem ipsum" text))
       (should (string-match-p "\n- lorem ipsum[^\n]*\n  ipsum lorem" text))
       (should (string-search (concat "\n" table "\n") text))
       (should (string-search (concat "\n" block "\n") text))
       (should (equal (seq-remove (lambda (l) (string-match-p "\\`\\(| \\)?lorem" l))
                                  (org-query-test-long-lines text))
                      nil))
       (should (string-suffix-p "\n* TODO B\n" text))
       (with-current-buffer (find-file-noselect file)
         (should (= 2 (length (org-map-entries #'point)))))))))

(ert-deftest org-query-test-fill-never-starts-a-line-with-a-construct ()
  "Wrapping never breaks where the next line would start an Org construct."
  (org-query-test-with-temp-fixtures
   (dolist (marker '("*" "**" "-" "+" "1." "|" "#+title:"))
     (let ((file (org-query-test-body-file "* TODO A\nkeep\n* TODO B\n"))
           (text (concat (make-string (- (default-value 'fill-column)
                                         (length marker))
                                      ?a)
                         " " marker " tail " org-query-test-long)))
       (org-query-append-body! file 1 "A" text)
       (let ((lines (split-string (org-query-test-file-string file) "\n")))
         (should-not (seq-some (lambda (l)
                                 (string-prefix-p (concat marker " tail") l))
                               lines))
         (should (member "* TODO B" lines)))
       (with-current-buffer (find-file-noselect file)
         (should (= 2 (length (org-map-entries #'point))))
         (set-buffer-modified-p nil)
         (kill-buffer))))))

(ert-deftest org-query-test-fill-add-todo-and-replace ()
  "New TODO bodies and replacement text wrap long lines too."
  (org-query-test-with-temp-fixtures
   (org-query-add-todo! "Filled" nil (concat "a\nb\n" org-query-test-long))
   (let ((text (org-query-test-file-string org-default-notes-file)))
     (should-not (org-query-test-long-lines text))
     (should (string-match-p "\na\nb\nlorem ipsum" text)))
   (let ((file (org-query-test-body-file "* TODO A\nbefore X after\nnext line\n")))
     (org-query-replace-body! file 1 "A" "X" org-query-test-long)
     (let ((text (org-query-test-file-string file)))
       (should-not (org-query-test-long-lines text))
       (should (string-match-p "\\`\\* TODO A\nbefore lorem ipsum" text))
       (should (string-suffix-p " after\nnext line\n" text))))))

(ert-deftest org-query-test-set-state-from-claims-once ()
  "A change guarded by a FROM state fails once the entry has left it."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-project "projects.org")))
     (should-error (org-query-set-state! file 7 "Add tests" "DOING" nil "NEXT"))
     (let ((result (org-query-test-read-result
                    (org-query-set-state! file 6 "Write documentation"
                                          "DOING" nil "NEXT"))))
       (should (equal (alist-get 'state result) "DOING")))
     (let ((before (org-query-test-file-string file))
           (err (should-error
                 (org-query-set-state! file 6 "Write documentation"
                                       "DOING" nil "NEXT"))))
       (should (string-match-p "Entry is DOING, not NEXT" (cadr err)))
       (should (equal before (org-query-test-file-string file))))
     (should (member "Write documentation"
                     (org-query-test-get-headings
                      (org-query--get-entries (list #'org-query--active-p))))))))

(ert-deftest org-query-test-set-state-heading-mismatch ()
  "A heading or line that does not match fails, asking to re-query."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-project "projects.org"))
          (before (org-query-test-file-string file)))
     (let ((err (should-error (org-query-set-state! file 7 "Wrong" "NEXT"))))
       (should (string-match-p "re-query" (cadr err))))
     (should-error (org-query-set-state! file 4 "Add tests" "NEXT"))
     (should-error (org-query-set-state! file 999 "Add tests" "NEXT"))
     (should (equal before (org-query-test-file-string file))))))

(ert-deftest org-query-test-write-rejects-non-agenda-file ()
  "Writes to a file outside the agenda files fail and leave it unchanged."
  (org-query-test-with-temp-fixtures
   (let ((other (expand-file-name "other.org" org-query-test-dir)))
     (with-temp-file other (insert "* TODO Sneaky\n"))
     (should-error (org-query-set-state! other 1 "Sneaky" "NEXT"))
     (should-error (org-query-add-note! other 1 "Sneaky" "hi"))
     (should-error (org-query-add-todo! "x" nil nil other))
     (should (equal "* TODO Sneaky\n" (org-query-test-file-string other))))))

(ert-deftest org-query-test-agenda-file-compared-by-truename ()
  "A symlink to an agenda file is accepted as that agenda file."
  (org-query-test-with-temp-fixtures
   (let ((link (expand-file-name "link.org" org-query-test-dir)))
     (make-symbolic-link (org-query-test-project "projects.org") link)
     (should (org-query-test-read-result
              (org-query-set-state! link 7 "Add tests" "NEXT"))))))

(ert-deftest org-query-test-add-note-new-logbook ()
  "Adding a note creates a LOGBOOK drawer when the entry has none."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-project "projects.org"))
          (result (org-query-test-read-result
                   (org-query-add-note! file 7 "Add tests" "hello")))
          (text (org-query-test-file-string file)))
     (should (equal (alist-get 'state result) "TODO"))
     (should (string-match-p
              (concat "^\\*\\* TODO Add tests[^\n]*\n:LOGBOOK:\n"
                      "- Note taken on \\[[^]]+\\] \\\\\\\\\n  hello\n:END:\n")
              text)))))

(ert-deftest org-query-test-add-note-existing-logbook ()
  "A note goes at the top of an existing LOGBOOK, not in a new drawer."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-project "projects.org")))
     (org-query-set-state! file 7 "Add tests" "NEXT")
     (org-query-add-note! file 7 "Add tests" "second")
     (let ((text (org-query-test-file-string file)))
       (should (= 1 (with-temp-buffer
                      (insert text)
                      (how-many "^:LOGBOOK:" (point-min) (point-max)))))
       (should (string-match-p
                (concat ":LOGBOOK:\n- Note taken on [^\n]*\n  second\n"
                        "- State \"NEXT\"")
                text))))))

(ert-deftest org-query-test-add-note-multiline-and-quotes ()
  "Note text keeps quotes, backslashes and blank lines and adds no headings."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-project "projects.org"))
          (note "line \"one\"\n\nback\\slash \\\\ end\n* not a heading\n")
          (_ (org-query-add-note! file 7 "Add tests" note))
          (text (org-query-test-file-string file)))
     (should (string-match-p
              (concat "\\\\\\\\\n  line \"one\"\n\n  back\\\\slash \\\\\\\\ end\n"
                      "  \\* not a heading\n:END:")
              text))
     (with-current-buffer (find-file-noselect file)
       (should (= 11 (length (org-map-entries #'point)))))
     (should (= 13 (length (org-query--get-entries '())))))))

(ert-deftest org-query-test-add-todo-bare ()
  "A new TODO goes at the end of the default notes file with an ID."
  (org-query-test-with-temp-fixtures
   (let* ((result (org-query-test-read-result (org-query-add-todo! "New thing")))
          (text (org-query-test-file-string org-default-notes-file)))
     (should (equal (alist-get 'heading result) "New thing"))
     (should (equal (alist-get 'state result) "TODO"))
     (should (= (alist-get 'line result) 8))
     (should (alist-get 'id result))
     (should (string-suffix-p
              (format "* DONE Already completed task\n* TODO New thing\n:PROPERTIES:\n:ID:       %s\n:END:\n"
                      (alist-get 'id result))
              (replace-regexp-in-string
               "\n\\[[^]]+\\]\n\\'" "\n" text))))))

(ert-deftest org-query-test-add-todo-tags-body-and-file ()
  "A new TODO in a given file carries its tags and escaped body text."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-project "projects.org"))
          (result (org-query-test-read-result
                   (org-query-add-todo! "Say \"hi\" \\ there" "work, urgent"
                                        "body one\n* sneaky\nbody \\ two\n"
                                        file)))
          (text (org-query-test-file-string file)))
     (should (equal (alist-get 'heading result) "Say \"hi\" \\ there"))
     (should (equal (append (alist-get 'tags result) nil) '("work" "urgent")))
     (should (string-match-p
              (concat "\n\\* TODO Say \"hi\" \\\\ there +:work:urgent:\n"
                      ":PROPERTIES:\n:ID: +[^\n]+\n:END:\n"
                      "\\[[^]]+\\]\nbody one\n,\\* sneaky\nbody \\\\ two\n\\'")
              text))
     (should (= 14 (length (org-query--get-entries '())))))))

(ert-deftest org-query-test-add-todo-missing-trailing-newline ()
  "A new TODO starts on its own line when the file lacks a final newline."
  (org-query-test-with-temp-fixtures
   (with-temp-file org-default-notes-file (insert "* TODO Last"))
   (org-query-test-read-result (org-query-add-todo! "Next"))
   (should (string-match-p "\\`\\* TODO Last\n\\* TODO Next\n"
                           (org-query-test-file-string org-default-notes-file)))))

(ert-deftest org-query-test-add-todo-rejects-bad-input ()
  "An empty or multi-line heading, or a tag with a space, is refused."
  (org-query-test-with-temp-fixtures
   (should-error (org-query-add-todo! ""))
   (should-error (org-query-add-todo! "a\nb"))
   (should-error (org-query-add-todo! "x" "bad tag"))))

(defconst org-query-test-body-content
  (concat "* TODO Rich\n"
          "SCHEDULED: <2026-01-02 Fri>\n"
          ":PROPERTIES:\n:ID: abc\n:END:\n"
          ":LOGBOOK:\n- Note taken on [2026-01-01 Thu 10:00] \\\\\n  secret log\n:END:\n"
          "first line\nsecond line\n\n"
          "** TODO Kid\nkid body\n"
          "* TODO Bare\n"
          "* TODO Last"))

(defun org-query-test-body-file (&optional content)
  "Write CONTENT (default `org-query-test-body-content') to an agenda file."
  (let ((file (expand-file-name "body.org" org-query-test-dir)))
    (with-temp-file file (insert (or content org-query-test-body-content)))
    (push file org-agenda-files)
    file))

(defun org-query-test-body (fn file line heading &rest args)
  (alist-get 'body (org-query-test-read-result (apply fn file line heading args))))

(ert-deftest org-query-test-show-returns-only-body ()
  "Show returns the body without planning, drawers or child entries."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file))
          (before (org-query-test-file-string file))
          (result (org-query-test-read-result (org-query-show! file 1 "Rich"))))
     (should (equal (alist-get 'body result) "first line\nsecond line"))
     (should (equal (alist-get 'heading result) "Rich"))
     (should (equal (alist-get 'id result) "abc"))
     (should (equal before (org-query-test-file-string file))))))

(ert-deftest org-query-test-show-empty-body-has-key ()
  "Show includes an empty body key for entries with no body text."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file))
          (bare (org-query-test-read-result (org-query-show! file 15 "Bare")))
          (last (org-query-test-read-result (org-query-show! file 16 "Last"))))
     (should (equal (alist-get 'body bare) ""))
     (should (equal (alist-get 'body last) ""))
     (should (assq 'body bare))
     (should (equal (alist-get 'body
                               (org-query-test-read-result
                                (org-query-show! file 13 "Kid")))
                    "kid body")))))

(ert-deftest org-query-test-show-does-not-modify-or-save ()
  "Show neither modifies the buffer nor saves its unsaved changes."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file))
          (before (org-query-test-file-string file))
          (buf (find-file-noselect file))
          (tick (with-current-buffer buf (buffer-modified-tick))))
     (org-query-test-read-result (org-query-show! file 1 "Rich"))
     (with-current-buffer buf
       (should (= tick (buffer-modified-tick)))
       (should-not (buffer-modified-p)))
     (with-current-buffer buf
       (goto-char (point-max))
       (insert "unsaved\n"))
     (org-query-test-read-result (org-query-show! file 1 "Rich"))
     (should (equal before (org-query-test-file-string file)))
     (with-current-buffer buf (should (buffer-modified-p))))))

(ert-deftest org-query-test-show-body-is-raw ()
  "Show returns the body as written, dropping only surrounding blank lines."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file "* TODO A\n\n  indented \"q\" \\ x\n,* esc\n\n\n")))
     (should (equal (org-query-test-body #'org-query-show! file 1 "A")
                    "  indented \"q\" \\ x\n,* esc")))))

(ert-deftest org-query-test-append-body-empty-body ()
  "Appending to an entry with no body makes the text its body."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file)))
     (should (equal (org-query-test-body #'org-query-append-body! file 15 "Bare" "hello")
                    "hello"))
     (should (string-match-p "\\* TODO Bare\nhello\n\\* TODO Last"
                             (org-query-test-file-string file))))))

(ert-deftest org-query-test-append-body-after-drawers-only ()
  "Appended text goes after the planning line and drawers."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file
                "* TODO A\nSCHEDULED: <2026-01-02 Fri>\n:LOGBOOK:\n- x\n:END:\n* TODO B\n")))
     (org-query-append-body! file 1 "A" "new")
     (should (equal (org-query-test-file-string file)
                    "* TODO A\nSCHEDULED: <2026-01-02 Fri>\n:LOGBOOK:\n- x\n:END:\nnew\n* TODO B\n")))))

(ert-deftest org-query-test-append-body-existing-body-with-children ()
  "Appended text follows the existing body, before any child entries."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file))
          (body (org-query-test-body #'org-query-append-body! file 1 "Rich"
                                     "third line\nfourth line\n\n"))
          (text (org-query-test-file-string file)))
     (should (equal body "first line\nsecond line\nthird line\nfourth line"))
     (should (string-match-p
              (concat "^:END:\nfirst line\nsecond line\nthird line\nfourth line\n\n"
                      "\\*\\* TODO Kid\nkid body\n\\* TODO Bare")
              text))
     (should (string-match-p "secret log\n:END:\nfirst" text))
     (with-current-buffer (find-file-noselect file)
       (save-excursion
         (goto-char (point-min))
         (search-forward "** TODO Kid")
         (beginning-of-line)
         (should (= 2 (org-current-level)))
         (should (equal "Rich" (progn (org-up-heading-safe)
                                      (org-get-heading t t t t)))))))))

(ert-deftest org-query-test-append-body-keeps-blank-separation ()
  "Appended text goes before the blank lines that end the body."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file "* TODO A\nx\n\n\n* TODO B\n")))
     (org-query-append-body! file 1 "A" "y")
     (should (equal (org-query-test-file-string file) "* TODO A\nx\ny\n\n\n* TODO B\n")))))

(ert-deftest org-query-test-append-body-last-entry-no-trailing-newline ()
  "Appending under a final heading with no newline puts the text below it."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file)))
     (should (equal (org-query-test-body #'org-query-append-body! file 16 "Last" "tail")
                    "tail"))
     (should (string-suffix-p "* TODO Last\ntail\n" (org-query-test-file-string file))))))

(ert-deftest org-query-test-append-body-last-body-no-trailing-newline ()
  "Appending after a final body line with no newline starts a new line."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file "* TODO A\nbody")))
     (org-query-append-body! file 1 "A" "more")
     (should (equal (org-query-test-file-string file) "* TODO A\nbody\nmore\n")))))

(ert-deftest org-query-test-append-body-escapes-headings ()
  "Appended lines that look like headings are escaped with a comma."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file)))
     (org-query-append-body! file 15 "Bare" "a\n* not heading\n** nor this")
     (should (string-match-p "\\* TODO Bare\na\n,\\* not heading\n,\\*\\* nor this\n"
                             (org-query-test-file-string file)))
     (with-current-buffer (find-file-noselect file)
       (should (= 4 (length (org-map-entries #'point))))))))

(ert-deftest org-query-test-append-body-rejects-blank ()
  "Appending empty or whitespace-only text fails without writing."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file))
          (before (org-query-test-file-string file)))
     (dolist (text '("" "  " "\n\n" " \t\n"))
       (should-error (org-query-append-body! file 1 "Rich" text)))
     (should (equal before (org-query-test-file-string file))))))

(ert-deftest org-query-test-replace-body-happy-path ()
  "Replacing unique body text changes it and returns the new body."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file))
          (body (org-query-test-body #'org-query-replace-body! file 1 "Rich"
                                     "second" "2nd"))
          (text (org-query-test-file-string file)))
     (should (equal body "first line\n2nd line"))
     (should (string-match-p "^first line\n2nd line\n\n\\*\\* TODO Kid" text))
     (should (string-match-p "secret log" text)))))

(ert-deftest org-query-test-replace-body-not-found-and-multiple ()
  "Missing, repeated or wrong-case text fails and points back to show."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file))
          (before (org-query-test-file-string file)))
     (let ((err (should-error (org-query-replace-body! file 1 "Rich" "nope" "x"))))
       (should (string-match-p "not found" (cadr err)))
       (should (string-match-p "show" (cadr err))))
     (let ((err (should-error (org-query-replace-body! file 1 "Rich" "line" "x"))))
       (should (string-match-p "found 2 times" (cadr err)))
       (should (string-match-p "show" (cadr err))))
     (should-error (org-query-replace-body! file 1 "Rich" "First" "x"))
     (should (equal before (org-query-test-file-string file))))))

(ert-deftest org-query-test-replace-body-counts-overlapping ()
  "Overlapping matches count as repeats, so the replacement fails."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file "* TODO A\naaa\n")))
     (should-error (org-query-replace-body! file 1 "A" "aa" "b"))
     (should (equal "* TODO A\naaa\n" (org-query-test-file-string file))))))

(ert-deftest org-query-test-replace-body-confined-to-body ()
  "Text in drawers, the planning line or child entries cannot be replaced."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file))
          (before (org-query-test-file-string file)))
     (dolist (old '("secret log" "Note taken" "SCHEDULED" "abc" "Kid" "kid body" "PROPERTIES"))
       (should-error (org-query-replace-body! file 1 "Rich" old "x")))
     (should (equal before (org-query-test-file-string file))))))

(ert-deftest org-query-test-replace-body-rejects-empty-old ()
  "Replacing empty text fails without writing."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file))
          (before (org-query-test-file-string file)))
     (should-error (org-query-replace-body! file 1 "Rich" "" "x"))
     (should (equal before (org-query-test-file-string file))))))

(ert-deftest org-query-test-replace-body-empty-new-deletes ()
  "Replacing with empty text deletes the matched passage."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file)))
     (should (equal (org-query-test-body #'org-query-replace-body! file 1 "Rich"
                                         "second line" "")
                    "first line"))
     (should (string-match-p ":END:\nfirst line\n\n\n\\*\\* TODO Kid"
                             (org-query-test-file-string file))))))

(ert-deftest org-query-test-replace-body-cannot-expose-heading ()
  "An edit that would expose a heading fails, leaving file and buffer alone."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file "* TODO A\nx* one\n,* two\nkeep\n"))
          (before (org-query-test-file-string file)))
     (should-error (org-query-replace-body! file 1 "A" "x" ""))
     (should-error (org-query-replace-body! file 1 "A" "," ""))
     (should (equal before (org-query-test-file-string file)))
     (with-current-buffer (find-file-noselect file)
       (should (equal before (buffer-string)))))))

(ert-deftest org-query-test-replace-body-is-literal ()
  "Old and new text are taken literally and matched case-sensitively."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file "* TODO A\nfoo a.b*c [x] ^$ \\1 end\n"))
          (new "\"q\" \\& \\\\ \\1 \\N FOO $1"))
     (should (equal (org-query-test-body #'org-query-replace-body! file 1 "A"
                                         "a.b*c [x] ^$ \\1" new)
                    (concat "foo " new " end")))
     (should (equal (org-query-test-file-string file)
                    (concat "* TODO A\nfoo " new " end\n")))
     (should-error (org-query-replace-body! file 1 "A" "Foo" "x"))
     (should-error (org-query-replace-body! file 1 "A" "fo.*" "x")))))

(ert-deftest org-query-test-replace-body-escapes-headings ()
  "Replacement text that would start a line as a heading is escaped."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file "* TODO A\nline one\nline two\n")))
     (org-query-replace-body! file 1 "A" "line two" "* sneaky")
     (org-query-replace-body! file 1 "A" "line one" "x\n* sneaky two")
     (should (equal (org-query-test-file-string file)
                    "* TODO A\nx\n,* sneaky two\n,* sneaky\n"))
     (org-query-replace-body! file 1 "A" "x" "mid star")
     (org-query-replace-body! file 1 "A" "star" "* s")
     (should (string-prefix-p "* TODO A\nmid * s\n"
                              (org-query-test-file-string file))))))

(ert-deftest org-query-test-replace-body-keeps-next-heading ()
  "Replacing the body's final newline does not join it to the next heading."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file "* TODO A\nfoo\n** TODO Child\nbar\n")))
     (org-query-replace-body! file 1 "A" "foo\n" "baz")
     (should (equal (org-query-test-file-string file)
                    "* TODO A\nbaz\n** TODO Child\nbar\n")))))

(ert-deftest org-query-test-replace-body-leaves-rest-of-line ()
  "Replacing part of a long line does not rewrap or respace the rest of it."
  (org-query-test-with-temp-fixtures
   (let* ((line (concat "keep  two  spaces " org-query-test-long " old  end"))
          (file (org-query-test-body-file (concat "* TODO A\n" line "\n"))))
     (org-query-replace-body! file 1 "A" "old" "new")
     (org-query-replace-body! file 1 "A" "keep" "held")
     (should (equal (org-query-test-file-string file)
                    (concat "* TODO A\n"
                            (string-replace "keep" "held" (string-replace "old" "new" line))
                            "\n"))))))

(defun org-query-test-change-on-disk (file content)
  (with-temp-file file (insert content))
  (set-file-times file (time-add (current-time) 10)))

(ert-deftest org-query-test-write-reverts-stale-unmodified-buffer ()
  "A write to a file changed on disk reverts its unmodified buffer first."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file "* TODO A\nold\n")))
     (find-file-noselect file)
     (org-query-test-change-on-disk file "* TODO A\nnew\n")
     (org-query-append-body! file 1 "A" "more")
     (should (equal (org-query-test-file-string file) "* TODO A\nnew\nmore\n"))
     (org-query-test-change-on-disk org-default-notes-file "* TODO Fresh\n")
     (org-query-add-todo! "Added")
     (should (string-prefix-p "* TODO Fresh\n* TODO Added"
                              (org-query-test-file-string org-default-notes-file))))))

(ert-deftest org-query-test-write-rejects-stale-modified-buffer ()
  "A write to a file changed on disk fails if its buffer has unsaved changes."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file "* TODO A\nold\n")))
     (with-current-buffer (find-file-noselect file)
       (goto-char (point-max))
       (insert "unsaved\n"))
     (org-query-test-change-on-disk file "* TODO A\nnew\n")
     (should-error (org-query-append-body! file 1 "A" "more"))
     (should (equal (org-query-test-file-string file) "* TODO A\nnew\n"))
     (with-current-buffer (find-file-noselect org-default-notes-file)
       (goto-char (point-max))
       (insert "unsaved\n"))
     (org-query-test-change-on-disk org-default-notes-file "* TODO Fresh\n")
     (should-error (org-query-add-todo! "Added"))
     (should (equal (org-query-test-file-string org-default-notes-file)
                    "* TODO Fresh\n")))))

(ert-deftest org-query-test-query-reverts-stale-unmodified-buffer ()
  "A query sees the contents on disk when an unmodified buffer is stale."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-body-file "* TODO A\nold\n")))
     (find-file-noselect file)
     (org-query-test-change-on-disk file "* TODO Renamed\n")
     (let ((headings (mapcar (lambda (e) (plist-get e :heading))
                             (org-query--get-entries nil))))
       (should (member "Renamed" headings))
       (should-not (member "A" headings))))))

(ert-deftest org-query-test-body-commands-reject-bad-targets ()
  "Show, append and replace fail on a wrong heading, line or file."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file))
          (other (expand-file-name "other.org" org-query-test-dir))
          (before (org-query-test-file-string file)))
     (with-temp-file other (insert "* TODO Sneaky\nbody\n"))
     (dolist (call (list (lambda (f l h) (org-query-show! f l h))
                         (lambda (f l h) (org-query-append-body! f l h "x"))
                         (lambda (f l h) (org-query-replace-body! f l h "first" "x"))))
       (let ((err (should-error (funcall call file 1 "Wrong"))))
         (should (string-match-p "re-query" (cadr err))))
       (should-error (funcall call file 2 "Rich"))
       (should-error (funcall call file 999 "Rich"))
       (should-error (funcall call other 1 "Sneaky")))
     (should (equal before (org-query-test-file-string file)))
     (should (equal "* TODO Sneaky\nbody\n" (org-query-test-file-string other))))))

(ert-deftest org-query-test-fixtures-untouched ()
  "Writes in the temp fixture copies leave the original fixtures unchanged."
  (org-query-test-with-temp-fixtures
   (org-query-set-state! (org-query-test-project "projects.org") 7 "Add tests" "NEXT"))
  (should (equal "* TODO Add tests"
                 (with-temp-buffer
                   (insert-file-contents
                    (expand-file-name "projects.org" org-query-test-fixture-dir))
                   (goto-char (point-min))
                   (re-search-forward "^\\*\\* \\(TODO Add tests\\)")
                   (concat "* " (match-string 1))))))

(ert-deftest org-query-test-replace-body-inside-existing-block ()
  "Text replaced inside a source block is not wrapped."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file
                 "* TODO A\n#+begin_src sh\necho short\n#+end_src\n"))
          (cmd (concat "echo " (make-string 100 ?x) " " (make-string 20 ?y)))
          (body (org-query-test-body #'org-query-replace-body! file 1 "A"
                                     "echo short" cmd)))
     (should (equal body (concat "#+begin_src sh\n" cmd "\n#+end_src"))))))

(ert-deftest org-query-test-replace-body-after-closed-block-still-fills ()
  "Text replaced after a closed block is wrapped as usual."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-body-file
                 "* TODO A\n#+begin_src sh\nx\n#+end_src\nplain\n"))
          (body (org-query-test-body #'org-query-replace-body! file 1 "A"
                                     "plain" org-query-test-long)))
     (should-not (org-query-test-long-lines body)))))

(ert-deftest org-query-test-note-rejects-end-line ()
  "A note or reason with a line that is only :END: is refused."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-project "projects.org"))
          (before (org-query-test-file-string file)))
     (dolist (text '("a\n:END:\nb" "a\n  :end:  " ":END:"))
       (should-error (org-query-add-note! file 7 "Add tests" text)
                     :type 'user-error)
       (should-error (org-query-set-state! file 7 "Add tests" "REVIEW" text)
                     :type 'user-error))
     (should (equal before (org-query-test-file-string file))))))

(ert-deftest org-query-test-note-allows-inline-end ()
  "A note may contain :END: within a line of other text."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-project "projects.org")))
     (org-query-test-read-result
      (org-query-add-note! file 7 "Add tests" "see :END: marker"))
     (should (string-match-p "see :END: marker"
                             (org-query-test-file-string file))))))

(ert-deftest org-query-test-entry-line-is-absolute-when-narrowed ()
  "Queries see the whole file and count lines from its start when narrowed."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-project "projects.org"))
          (buf (find-file-noselect file)))
     (with-current-buffer buf
       (goto-char (point-min))
       (re-search-forward "^\\*\\* NEXT Write documentation")
       (beginning-of-line)
       (org-narrow-to-subtree))
     (let ((entries (org-query--get-entries '())))
       (should (= 13 (length entries)))
       (should (= 6 (plist-get
                     (seq-find (lambda (e)
                                 (equal (plist-get e :heading)
                                        "Write documentation"))
                               entries)
                     :line))))
     (with-current-buffer buf (widen))
     (should (= 6 (alist-get 'line
                             (org-query-test-read-result
                              (org-query-show! file 6 "Write documentation"))))))))

(ert-deftest org-query-test-set-state-same-state-with-reason-adds-note ()
  "Setting the current state with a reason logs only a note."
  (org-query-test-with-temp-fixtures
   (let ((file (org-query-test-project "projects.org")))
     (org-query-set-state! file 7 "Add tests" "TODO" "still on it")
     (let ((text (org-query-test-file-string file)))
       (should (string-match-p
                "- Note taken on \\[[^]]+\\] \\\\\\\\\n  still on it\n:END:" text))
       (should-not (string-match-p "State \"TODO\"" text))
       (should (string-match-p "^\\*\\* TODO Add tests" text))))))

(ert-deftest org-query-test-set-state-same-state-blank-reason-is-noop ()
  "Setting the current state with a blank reason leaves the file unchanged."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-project "projects.org"))
          (before (org-query-test-file-string file)))
     (org-query-set-state! file 7 "Add tests" "TODO" "  ")
     (should (equal before (org-query-test-file-string file))))))

(ert-deftest org-query-test-add-note-rejects-blank ()
  "Adding an empty or whitespace-only note fails without writing."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-project "projects.org"))
          (before (org-query-test-file-string file)))
     (dolist (text '("" "  " "\n\n" " \t\n"))
       (should-error (org-query-add-note! file 7 "Add tests" text)))
     (should (equal before (org-query-test-file-string file))))))

(ert-deftest org-query-test-rejects-line-below-one ()
  "A line number below one is refused without writing."
  (org-query-test-with-temp-fixtures
   (let* ((file (org-query-test-project "projects.org"))
          (before (org-query-test-file-string file)))
     (dolist (line '(0 -1))
       (should-error (org-query-show! file line "Project Alpha"))
       (should-error (org-query-add-note! file line "Project Alpha" "x")))
     (should (equal before (org-query-test-file-string file))))))

(ert-deftest org-query-test-add-todo-is-atomic ()
  "A failure partway through adding a TODO leaves the buffer unchanged."
  (org-query-test-with-temp-fixtures
   (let ((before (org-query-test-file-string org-default-notes-file)))
     (cl-letf (((symbol-function 'org-id-get-create)
                (lambda (&rest _) (error "boom"))))
       (should-error (org-query-add-todo! "Half built" "work" "body")))
     (should (equal before
                    (with-current-buffer (find-file-noselect org-default-notes-file)
                      (save-restriction
                        (widen)
                        (buffer-substring-no-properties (point-min) (point-max)))))))))

(provide 'org-query-test)
;;; org-query-test.el ends here
