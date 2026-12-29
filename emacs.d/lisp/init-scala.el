;;; -*- lexical-binding: t; -*-

(require 'scala-ts-mode)
(require 'sbt-mode)
(require 'init-eglot)

;; sbt-supershell kills sbt-mode:  https://github.com/hvesalai/emacs-sbt-mode/issues/152
(setopt sbt:program-options '("-Dsbt.supershell=false"))

(add-to-list 'eglot-server-programs
             '((scala-ts-mode) "env" "JAVA_TOOL_OPTIONS=-Xmx12g" "metals"
               :initializationOptions (:isHttpEnabled t)))

;; TODO: Check if this fixed upstream in Metals, or file a bug report.
(defun mjhoy/eglot-scala-drop-semantic-tokens-refresh (original server)
  "Do not advertise semantic tokens refresh support to Metals.
With it, Metals 2.0.0-RC1 never answers onTypeFormatting, which
eglot sends synchronously on every newline."
  (let ((capabilities (funcall original server)))
    (when (memq 'scala-ts-mode (eglot--major-modes server))
      (cl-remf (plist-get capabilities :workspace) :semanticTokens))
    capabilities))

(advice-add 'eglot-client-capabilities :around
            #'mjhoy/eglot-scala-drop-semantic-tokens-refresh)

(defun mjhoy/eglot-format-buffer-maybe ()
  "Format via Metals, setting a reasonable timeout."
  (when (and (bound-and-true-p eglot--managed-mode)
             (eglot-current-server)
             (eglot-server-capable :documentFormattingProvider))
    (let ((jsonrpc-default-request-timeout 3))
      (condition-case err
          (eglot-format-buffer)
        (error
         (message "eglot: skipped format on save (%s)"
                  (error-message-string err)))))))

(defun mjhoy/setup-scala-ts-mode ()
  "My setup for scala-ts-mode."
  ;; (eglot-ensure)
  ;; (add-hook 'before-save-hook #'mjhoy/eglot-format-buffer-maybe nil t)
  ;; (add-hook 'before-save-hook #'mjhoy/eglot-organize-imports 5 t)
  )

(add-hook 'scala-ts-mode-hook 'mjhoy/setup-scala-ts-mode)

(provide 'init-scala)
