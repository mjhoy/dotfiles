;;; org-query.el --- Query org agenda from shell -*- lexical-binding: t -*-

;;; Code:

(require 'org)
(require 'org-id)
(require 'json)

(defun org-query--plist-to-alist (plist)
  "Convert PLIST to alist for JSON encoding."
  (let ((alist nil))
    (while plist
      (let* ((key (pop plist))
             (val (pop plist))
             (sym (intern (substring (symbol-name key) 1)))) ; strip leading :
        (when val
          (push (cons sym (if (listp val)
                              (vconcat val) ; convert list to vector for JSON array
                            val))
                alist))))
    (nreverse alist)))

(defun org-query--entries-to-json (entries)
  "Convert ENTRIES to JSON string. Special handling for empty list."
  (if entries
      (json-encode (mapcar #'org-query--plist-to-alist entries))
    "[]"))

(defun org-query--format-timestamp (ts)
  "Format org timestamp TS as ISO date."
  (when ts
    (format-time-string "%Y-%m-%d" (org-timestamp-to-time ts))))

(defun org-query--entry-at-point (file)
  "Return plist describing the heading at point, which lives in FILE."
  (let* ((state (org-get-todo-state))
         (heading (substring-no-properties (org-get-heading t t t t)))
         (line (line-number-at-pos nil t))
         (tags (org-get-tags))
         (scheduled (org-get-scheduled-time (point)))
         (deadline (org-get-deadline-time (point)))
         (id (org-entry-get nil "ID"))
         (priority (nth 3 (org-heading-components)))
         (entry (list :heading heading
                      :state state
                      :file file
                      :line line
                      :tags tags)))
    (when id
      (setq entry (plist-put entry :id id)))
    (when priority
      (setq entry (plist-put entry :priority (char-to-string priority))))
    (when scheduled
      (setq entry (plist-put entry :scheduled
                             (format-time-string "%Y-%m-%d" scheduled))))
    (when deadline
      (setq entry (plist-put entry :deadline
                             (format-time-string "%Y-%m-%d" deadline))))
    entry))

(defun org-query--priority-rank (entry)
  (let ((priority (plist-get entry :priority)))
    (if priority (aref priority 0) most-positive-fixnum)))

(defun org-query--sort-by-priority (entries)
  "Sort ENTRIES by priority, highest first, keeping the order of equals.
Entries without a priority sort last."
  (sort entries (lambda (a b)
                  (< (org-query--priority-rank a)
                     (org-query--priority-rank b)))))

(defun org-query--get-entries (filters)
  "Return list of plists for all entries with a TODO state in org agenda files.
FILTERS is a list of predicate functions.  Entries are sorted by priority,
then by their order in the files."
  (let ((entries nil))
    (dolist (file (org-agenda-files))
      (with-current-buffer (org-query--current-buffer file)
        (org-with-wide-buffer
         (org-map-entries
          (lambda ()
            (let ((entry (org-query--entry-at-point file)))
              (when (and (plist-get entry :state)
                         (cl-every (lambda (pred) (funcall pred entry)) filters))
                (push entry entries))))
          nil nil))))
    (org-query--sort-by-priority (nreverse entries))))

;; Filters

(defun org-query--tags-filter (tags)
  (if (null tags)
      (lambda (entry) t)
    (lambda (entry)
      (seq-some (lambda (tag)
                  (member tag (plist-get entry :tags)))
                tags))))

(defun org-query--active-p (entry)
  (let ((active-states '("TODO" "NEXT" "DOING" "REVIEW" "DEPLOY")))
    (member (plist-get entry :state) active-states)))

(defun org-query--next-p (entry)
  (equal (plist-get entry :state) "NEXT"))

(defun org-query--scheduled-p (entry)
  (plist-get entry :scheduled))

(defun org-query--has-deadline-p (entry)
  (plist-get entry :deadline))

;; There is some weirdness with using emacsclient to call the above functions directly and
;; print their output to stdout -- I am getting weird async errors interleaved. Claude suggests
;; it is some issue with buffering, in any case I couldn't figure it out. For now, we're
;; going to write the output to a file, which avoids this error issue.

(defun org-query--write-json (json-string)
  "Write JSON-STRING to a fresh temporary file and return the path."
  (let ((file (make-temp-file "org-query-" nil ".json"))
        (coding-system-for-write 'utf-8-unix))
    (with-temp-file file
      (insert json-string))
    file))

(defun org-query-json! (query-type &optional tags-string)
  "Write query results as JSON to file, return path.
QUERY-TYPE is one of: todos, active, next, scheduled, deadlines.
TAGS-STRING is an optional comma-separated list of tags to filter by."
  (let* ((tags (when tags-string
                 (split-string tags-string "," t "[ \t]+")))
         (tags-filter (org-query--tags-filter tags))
         (base-filter (pcase query-type
                        ("todos" (lambda (entry) t))
                        ("active" #'org-query--active-p)
                        ("next" #'org-query--next-p)
                        ("scheduled" #'org-query--scheduled-p)
                        ("deadlines" #'org-query--has-deadline-p)
                        (_ (error "Unknown query type: %s" query-type))))
         (filtered (org-query--get-entries (list tags-filter base-filter))))
    (org-query--write-json (org-query--entries-to-json filtered))))

(defconst org-query--settable-states '("TODO" "NEXT" "DOING" "REVIEW" "DEPLOY" "WAIT")
  "States `org-query-set-state!' accepts.")

(defconst org-query--reason-states '("WAIT")
  "States `org-query-set-state!' only accepts with a reason.")

(defun org-query--current-buffer (file)
  "Return a buffer visiting FILE that matches the file on disk.
Revert a stale unmodified buffer; signal an error if a stale buffer has
unsaved changes."
  (let ((buf (find-buffer-visiting file)))
    (if (not buf)
        (find-file-noselect file)
      (with-current-buffer buf
        (unless (verify-visited-file-modtime buf)
          (when (buffer-modified-p)
            (error "%s changed on disk and has unsaved changes in Emacs" file))
          (revert-buffer t t t)))
      buf)))

(defun org-query--agenda-buffer (file)
  "Return buffer visiting FILE, which must be one of `org-agenda-files'."
  (let ((truename (file-truename file)))
    (unless (seq-some (lambda (f) (equal (file-truename f) truename))
                      (org-agenda-files))
      (error "Not an org agenda file: %s" file))
    (org-query--current-buffer truename)))

(defun org-query--write-entry (entry)
  "Write ENTRY, a plist, as a JSON object and return the path."
  (org-query--write-json (json-encode (org-query--plist-to-alist entry))))

(defun org-query--with-entry (file line heading fn &optional readonly extra-fn)
  "Call FN at the heading on LINE of FILE, save, and write the entry as JSON.
Signal an error unless the heading there has text HEADING. If READONLY is
non-nil, do not save. If EXTRA-FN is given, call it at the heading after FN
and add the plist it returns to the entry."
  (unless (and (integerp line) (>= line 1))
    (error "Line must be a positive integer: %S" line))
  (with-current-buffer (org-query--agenda-buffer file)
    (let (entry)
      (save-excursion
        (save-restriction
          (widen)
          (goto-char (point-min))
          (forward-line (1- line))
          (unless (and (org-at-heading-p)
                       (equal (substring-no-properties (org-get-heading t t t t))
                              heading))
            (error "No heading %S at %s:%d; the entry moved, re-query"
                   heading file line))
          (let ((pos (point-marker)))
            (atomic-change-group (funcall fn))
            (goto-char pos)
            (setq entry (org-query--entry-at-point file))
            (when extra-fn
              (goto-char pos)
              (setq entry (append entry (funcall extra-fn)))))))
      (unless readonly (save-buffer))
      (org-query--write-entry entry))))

(defun org-query--body-bounds ()
  "Return (START . END) of the body of the entry at point.
The body follows the planning line and drawers and ends at the next heading."
  (save-excursion
    (org-back-to-heading t)
    (let ((end (org-entry-end-position)))
      (org-end-of-meta-data t)
      (cons (min (point) end) end))))

(defun org-query--body-string ()
  "Return the raw body of the entry at point without trailing blank lines."
  (let* ((bounds (org-query--body-bounds))
         (text (buffer-substring-no-properties (car bounds) (cdr bounds))))
    (if (string-blank-p text)
        ""
      (replace-regexp-in-string "\n[ \t\n]*\\'" "" text))))

(defun org-query--body-plist ()
  (list :body (org-query--body-string)))

(defun org-query--escape-headings (text)
  "Return TEXT with a comma before each line that would be a heading."
  (replace-regexp-in-string "^\\*+ " ",\\&" text))

(defun org-query--escape-at-point (text)
  "Return TEXT escaped so that inserting it at point cannot create a heading."
  (if (bolp)
      (org-query--escape-headings text)
    (substring (org-query--escape-headings (concat "a" text)) 1)))

(defun org-query--edit-body (fn)
  "Call FN with the start and end of the body of the entry at point.
Keep the body ending at a line start, and signal an error if the body
contains a heading afterwards."
  (let* ((bounds (org-query--body-bounds))
         (start (copy-marker (car bounds)))
         (end (copy-marker (cdr bounds) t)))
    (funcall fn (car bounds) (cdr bounds))
    (goto-char end)
    (unless (bolp) (insert "\n"))
    (goto-char start)
    (when (re-search-forward org-outline-regexp-bol end t)
      (error "Edit would create a heading at line %d"
             (line-number-at-pos (match-beginning 0))))))

(defun org-query-show! (file line heading)
  "Return JSON path for the entry at LINE in FILE, including its body.
HEADING must match the heading at LINE. Does not modify or save the buffer."
  (org-query--with-entry file line heading #'ignore t #'org-query--body-plist))

(defun org-query-append-body! (file line heading text)
  "Append TEXT to the body of the entry at LINE in FILE; return JSON path.
HEADING must match the heading at LINE."
  (when (string-empty-p (string-trim text))
    (error "Text must not be empty"))
  (org-query--with-entry
   file line heading
   (lambda ()
     (org-query--edit-body
      (lambda (start end)
        (let ((text (org-query--escape-headings
                     (string-trim-right text "[\n]+"))))
          (goto-char end)
          (skip-chars-backward " \t\n" start)
          (if (= (point) start)
              (unless (bolp) (insert "\n"))
            (end-of-line)
            (insert "\n"))
          (let ((beg (point)))
            (insert text)
            (let ((after (point-marker)))
              (when (or (eobp) (not (eolp)))
                (insert "\n"))
              (org-query--fill-lines beg after)
              (set-marker after nil)))))))
   nil #'org-query--body-plist))

(defun org-query-replace-body! (file line heading old new)
  "Replace the one occurrence of OLD in the body of the entry at LINE in FILE.
HEADING must match the heading at LINE. OLD is matched literally and must
occur exactly once; NEW replaces it. Return JSON path."
  (when (string-empty-p old)
    (error "Old text must not be empty"))
  (org-query--with-entry
   file line heading
   (lambda ()
     (org-query--edit-body
      (lambda (start end)
        (let ((case-fold-search nil)
              (count 0)
              first)
          (goto-char start)
          (while (search-forward old end t)
            (setq count (1+ count))
            (unless first (setq first (match-beginning 0)))
            (goto-char (1+ (match-beginning 0))))
          (cond
           ((= count 0)
            (error "Text not found in body; run show again and retry"))
           ((> count 1)
            (error "Text found %d times in body; run show again and use a longer, unique passage"
                   count)))
          (goto-char first)
          (delete-region first (+ first (length old)))
          (insert (org-query--escape-at-point new))
          (org-query--fill-lines first (point))))))
   nil #'org-query--body-plist))

(defun org-query-set-state! (file line heading state &optional reason from)
  "Set the state of the entry at LINE in FILE to STATE; return JSON path.
HEADING must match the heading at LINE. STATE must be one of
`org-query--settable-states'. REASON, if given, is logged with the state
change; states in `org-query--reason-states' require it. FROM, if given, is
the state the entry must currently be in."
  (unless (member state org-query--settable-states)
    (error "Cannot set state %S; allowed: %s" state
           (string-join org-query--settable-states ", ")))
  (when (and reason (string-empty-p (string-trim reason)))
    (setq reason nil))
  (when (and (member state org-query--reason-states) (not reason))
    (error "State %S needs a reason" state))
  (org-query--with-entry
   file line heading
   (lambda ()
     (let ((old (org-get-todo-state)))
       (when (and from (not (equal old from)))
         (error "Entry is %s, not %s; re-query" (or old "stateless") from))
       (if (equal old state)
           (when reason
             (org-query--insert-log 'note nil reason))
         (let ((org-inhibit-logging t))
           (org-todo state))
         (org-query--insert-log
          'state
          (list (cons "%s" (format "\"%s\"" state))
                (cons "%S" (if old (format "\"%s\"" old) "")))
          reason))))))

(defun org-query--fill-nobreak-p ()
  "Return non-nil if a line break at point would start an Org construct."
  (save-excursion
    (skip-chars-forward " \t")
    (looking-at-p
     "\\(?:\\*+\\|[-+]\\|[0-9]+[.)]\\)\\(?:[ \t]\\|$\\)\\|#\\+\\||\\|:[[:alnum:]_]+:")))

(defun org-query--fill-lines (beg end)
  "Break the lines between BEG and END that are longer than `fill-column'.
Only text between BEG and END changes, and only where it starts before
`fill-column' and reaches past it. Lines are never joined. Tables, keyword
lines, drawer lines and blocks are left alone."
  (let ((end (copy-marker end))
        (fill-nobreak-predicate
         (cons #'org-query--fill-nobreak-p fill-nobreak-predicate))
        (case-fold-search t)
        in-block)
    (goto-char beg)
    (beginning-of-line)
    (let ((limit (save-excursion
                   (if (re-search-backward org-outline-regexp-bol nil t)
                       (point)
                     (point-min)))))
      (save-excursion
        (when (re-search-backward "^[ \t]*#\\+\\(begin\\|end\\)_" limit t)
          (setq in-block (equal (downcase (match-string 1)) "begin")))))
    (while (< (point) end)
      (cond
       ((looking-at-p "[ \t]*#\\+begin_") (setq in-block t))
       ((looking-at-p "[ \t]*#\\+end_") (setq in-block nil))
       ((or in-block (looking-at-p "[ \t]*\\(?:|\\|#\\+\\|:[[:alnum:]_]+:\\)")))
       (t
        (let ((from (max beg (line-beginning-position)))
              (eol (copy-marker (line-end-position))))
          (when (and (> (- (min end eol) (line-beginning-position)) fill-column)
                     (< (- from (line-beginning-position)) fill-column))
            (fill-region-as-paragraph from (min end eol))
            (goto-char eol))
          (set-marker eol nil))))
      (forward-line 1))
    (set-marker end nil)))

(defun org-query--insert-log (purpose escapes &optional text)
  "Insert a log item for PURPOSE at the top of the entry's log.
The item heading is the PURPOSE format in `org-log-note-headings', filled
in from ESCAPES plus %t. TEXT, if given, becomes the item's body."
  (when (and text
             (let ((case-fold-search t))
               (seq-some (lambda (l) (string-match-p "^[ \t]*:END:[ \t]*$" l))
                         (split-string text "\n"))))
    (user-error "Text must not contain a line that is only :END:"))
  (goto-char (org-log-beginning t))
  (unless (bolp) (insert "\n"))
  (let ((base (make-string (save-excursion
                             (forward-line -1)
                             (current-indentation))
                           ?\s))
        (head (org-replace-escapes
               (cdr (assq purpose org-log-note-headings))
               (cons (cons "%t" (format-time-string
                                 (org-time-stamp-format t t)))
                     escapes))))
    (insert base "- " head (if text " \\\\\n" "\n"))
    (when text
      (let ((beg (point)))
        (dolist (l (split-string (string-trim-right text "[\n]+") "\n"))
          (insert (if (string-empty-p l) "" (concat base "  " l)) "\n"))
        (org-query--fill-lines beg (point))))))

(defun org-query-add-note! (file line heading text)
  "Add note TEXT to the logbook of the entry at LINE in FILE; return JSON path.
HEADING must match the heading at LINE."
  (when (string-empty-p (string-trim text))
    (error "Text must not be empty"))
  (org-query--with-entry
   file line heading
   (lambda ()
     (org-query--insert-log 'note nil text))))

(defun org-query-add-todo! (heading &optional tags-string body file)
  "Append a top-level TODO entry to FILE; return JSON path.
FILE defaults to `org-default-notes-file'. TAGS-STRING is comma-separated.
BODY is optional text placed under the heading."
  (when (or (string-empty-p (string-trim heading))
            (string-match-p "\n" heading))
    (error "Heading must be a single non-empty line"))
  (let ((tags (when tags-string
                (split-string tags-string "," t "[ \t]+")))
        (file (or file org-default-notes-file))
        entry)
    (dolist (tag tags)
      (unless (string-match-p "\\`[[:alnum:]_@#%]+\\'" tag)
        (error "Invalid tag: %S" tag)))
    (with-current-buffer (org-query--agenda-buffer file)
      (save-excursion
        (save-restriction
          (widen)
          (goto-char (point-max))
          (unless (or (bobp) (bolp)) (insert "\n"))
          (atomic-change-group
            (let ((pos (point)))
              (insert "* TODO " heading "\n"
                      (format-time-string (org-time-stamp-format t t)) "\n")
              (when (and body (not (string-empty-p (string-trim body))))
                (let ((beg (point)))
                  (insert (org-query--escape-headings
                           (string-trim-right body "[\n]+"))
                          "\n")
                  (org-query--fill-lines beg (point))))
              (goto-char pos)
              (when tags (org-set-tags tags))
              (org-id-get-create)
              (setq entry (org-query--entry-at-point file))))))
      (save-buffer))
    (org-query--write-entry entry)))

(provide 'org-query)
;;; org-query.el ends here
