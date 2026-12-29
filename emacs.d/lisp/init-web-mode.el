;;; -*- lexical-binding: t; -*-

(require 'web-mode)
(add-to-list 'auto-mode-alist '("\\.phtml\\'" . web-mode))
(add-to-list 'auto-mode-alist '("\\.tpl\\.php\\'" . web-mode))
(add-to-list 'auto-mode-alist '("\\.[agj]sp\\'" . web-mode))
(add-to-list 'auto-mode-alist '("\\.as[cp]x\\'" . web-mode))
(add-to-list 'auto-mode-alist '("\\.erb\\'" . web-mode))
(add-to-list 'auto-mode-alist '("\\.mustache\\'" . web-mode))
(add-to-list 'auto-mode-alist '("\\.liquid\\'" . web-mode))
(add-to-list 'auto-mode-alist '("\\.djhtml\\'" . web-mode))
(add-to-list 'auto-mode-alist '("\\.html?\\'" . web-mode))

(setopt web-mode-enable-auto-closing t)
(setopt web-mode-markup-indent-offset 2)
(setopt web-mode-css-indent-offset 2)
(setopt web-mode-part-padding 2)
(setopt web-mode-script-padding 2)
(setopt web-mode-style-padding 2)
(setopt web-mode-code-indent-offset 2)

(provide 'init-web-mode)
