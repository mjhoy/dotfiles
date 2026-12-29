;;; -*- lexical-binding: t; -*-

(require 'flymake)

(define-key flymake-mode-map (kbd "M-n") 'flymake-goto-next-error)
(define-key flymake-mode-map (kbd "M-p") 'flymake-goto-prev-error)

(provide 'init-flymake)
