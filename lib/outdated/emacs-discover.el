;;; emacs-discover.el --- Export dependency metadata without activating it -*- lexical-binding: t; -*-
;; URL: https://github.com/kubijo/nix-tools

;;; Commentary:
;; Discover declared Emacs dependencies and installed package versions for audits.

;;; Code:
(require 'json)
(require 'package)
(require 'cl-lib)

(defun nix-tools-emacs-name (name)
  (if (symbolp name) name (intern name)))

(let* ((json-object-type 'alist) (json-key-type 'symbol) (json-array-type 'list)
       (json-null nil) (json-false nil)
       (settings (json-read-file (getenv "NIX_TOOLS_EMACS_CONFIG")))
       (manager (alist-get 'manager settings))
       (package-user-dir (or (alist-get 'packageDir settings) package-user-dir))
       (package-directory-list nil)
       (package-alist nil)
       (unsupported (alist-get 'unsupported settings))
       (requested nil) (seen nil) (rows nil))
  (package-load-all-descriptors)
  (cond
    ((equal manager "eask")
     (dolist (entry (append eask-depends-on eask-depends-on-dev))
       (let ((name (nix-tools-emacs-name (car entry))))
         (push name requested)
         (when (keywordp (cadr entry))
           (push (cons name (if (plist-get (cdr entry) :file) "skipped" "unknown")) unsupported)))))
    ((equal manager "eldev")
     (setq requested (mapcar #'car (package-desc-reqs (eldev-package-descriptor))))
     (dolist (group eldev--extra-dependencies)
       (dolist (dependency (cdr group))
         (push (plist-get dependency :package) requested)))
     (dolist (entry eldev--vc-repositories)
       (push (cons (car entry) (if (plist-get (cdr entry) :commit) "pinned" "unknown")) unsupported))
     (dolist (entry eldev--local-sources)
       (push (car entry) requested)
       (push (cons (car entry) "skipped") unsupported)))
    ((equal manager "packageEl") (setq requested (mapcar #'car package-alist)))
    (t (error "Unsupported manager")))
  (while requested
    (let* ((name (nix-tools-emacs-name (pop requested)))
           (descriptor (cadr (assq name package-alist)))
           (kind (cdr (assq name unsupported)))
           (builtin (and (not descriptor) (package-built-in-p name)))
           (state (or kind (and builtin "skipped") (and (not descriptor) "unknown") "")))
      (unless (or (memq name seen) (eq name 'emacs))
        (push name seen)
        (when descriptor
          (setq requested (append requested (mapcar #'car (package-desc-reqs descriptor)))))
        (push `((name . ,(symbol-name name))
                (current . ,(if descriptor (package-version-join (package-desc-version descriptor)) ""))
                (state . ,state)
                (detail . ,(cond (kind "Non-archive source requires an explicit release policy")
                                 (builtin "Provided by the configured Emacs runtime")
                                 ((not descriptor) "No installed version; requirements are minimums")
                                 (t "")))) rows))))
  (let ((json-encoding-pretty-print nil))
    (with-temp-file (alist-get 'output settings)
      (insert (json-encode
               `((packages . ,(vconcat (nreverse rows)))
                 (archives . ,(or package-archives (make-hash-table)))
                 (archivePriorities . ,(or package-archive-priorities (make-hash-table)))
                 (pins . ,(or package-pinned-packages (make-hash-table)))))))))
