;;; lisp-native.el --- Isolated batch checks and formatting -*- lexical-binding: t; -*-
;; URL: https://github.com/kubijo/nix-tools

;;; Commentary:
;; Run native Emacs checks and formatting with isolated package and cache state.

;;; Code:
(require 'json)
(require 'bytecomp)
(require 'cl-lib)
(require 'package)

(let* ((json-object-type 'alist)
       (json-key-type 'symbol)
       (json-array-type 'list)
       (json-false nil)
       (settings (json-read-file (getenv "NIX_TOOLS_ELISP_CONFIG")))
       (temporary (alist-get 'temporary settings))
       (user-emacs-directory (file-name-as-directory temporary))
       (package-user-dir (expand-file-name "elpa" temporary))
       (package-directory-list nil)
       (enable-local-variables nil)
       (enable-local-eval nil)
       (make-backup-files nil)
       (native-comp-jit-compilation nil)
       (native-comp-deferred-compilation nil)
       (checks (alist-get 'native settings))
       (failed nil))
  (dolist (directory (reverse (alist-get 'loadPath settings)))
    (add-to-list 'load-path (expand-file-name directory (alist-get 'root settings))))
  (when (equal (alist-get 'backend settings) "elisp-autofmt")
    (require 'elisp-autofmt)
    (setq elisp-autofmt-python-bin (alist-get 'python settings)
          elisp-autofmt-cache-directory (expand-file-name "autofmt" temporary))
    (load (alist-get 'configFile settings) nil t))
  (dolist (file (alist-get 'files settings))
    (condition-case error-data
      (with-temp-buffer
        (insert-file-contents file t)
        (delay-mode-hooks (emacs-lisp-mode))
        (check-parens)
        (when (equal (alist-get 'backend settings) "elisp-autofmt")
          (let ((original (buffer-string)))
            (unless (elisp-autofmt-buffer)
              (error "Formatter failed"))
            (delete-trailing-whitespace)
            (unless (or (= (point-min) (point-max)) (eq (char-before (point-max)) ?\n))
              (goto-char (point-max)) (insert "\n"))
            (unless (equal original (buffer-string))
              (write-region (point-min) (point-max) file nil 'silent))))
        (dolist (check '(byteCompile checkdoc packageLint))
          (when (alist-get check checks)
            (condition-case error-data
              (pcase check
                     ('byteCompile
                      (let ((byte-compile-error-on-warn t)
                            (byte-compile-dest-file-function
                             (lambda (source)
                               (expand-file-name (concat (secure-hash 'sha256 source) ".elc") temporary))))
                        (unless (byte-compile-file file) (error "Byte compilation failed"))))
                     ('checkdoc
                      (require 'checkdoc)
                      (let ((diagnostics nil))
                        (cl-letf (((symbol-function 'checkdoc-error)
                                   (lambda (_point text) (push text diagnostics))))
                          (checkdoc-current-buffer t))
                        (when diagnostics (error "%s" (mapconcat #'identity (reverse diagnostics) "; ")))))
                     ('packageLint
                      (require 'package-lint)
                      (let ((diagnostics (package-lint-buffer)))
                        (when diagnostics (error "Package metadata: %S" diagnostics)))))
              (error
                (setq failed t)
                (message "%s [%s]: %s" file check (error-message-string error-data)))))))
      (error
        (setq failed t)
        (message "%s: %s" file (error-message-string error-data)))))
  (kill-emacs (if failed 1 0)))
