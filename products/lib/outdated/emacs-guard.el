;;; emacs-guard.el --- Prevent dependency installation during reports -*- lexical-binding: t; -*-
;; URL: https://github.com/kubijo/nix-tools

;;; Commentary:
;; Guard package operations while dependency reports inspect project metadata.

;;; Code:
(defun nix-tools-outdated-no-install (&rest _args)
  (error "Dependency installation is disabled during outdated reports"))
(dolist (function '(package-install package-install-file package-install-from-buffer
                                    package-vc-install package-delete package-upgrade package-upgrade-all))
  (advice-add function :override #'nix-tools-outdated-no-install))

(defvar eask-depends-on)
(defun nix-tools-outdated-eask-recipe (function package &rest args)
  "Record non-archive recipes without bootstrapping Eask's build helpers."
  (if (keywordp (car args))
    (let ((recipe (cons (if (symbolp package) package (intern package)) args)))
      (push recipe eask-depends-on)
      recipe)
    (apply function package args)))
(advice-add 'eask-f-depends-on :around #'nix-tools-outdated-eask-recipe)
