;;; emacs-report.el --- Compare archive versions in a clean Emacs -*- lexical-binding: t; -*-
;; URL: https://github.com/kubijo/nix-tools

;;; Commentary:
;; Compare installed Emacs packages with archive versions without installing them.

;;; Code:
(require 'json)
(require 'package)
(require 'url)
(require 'cl-lib)

(defun nix-tools-elpa-archive (base timeout)
  "Read BASE's archive index without installing or activating packages."
  (let ((url (concat (file-name-as-directory base) "archive-contents")))
    (with-temp-buffer
      (if (string-match-p "\\`https?://" url)
        (let ((response (url-retrieve-synchronously url t t timeout)))
          (unless response (error "Archive unavailable"))
          (unwind-protect
            (insert (with-current-buffer response
                      (unless (and (boundp 'url-http-response-status)
                                   (= url-http-response-status 200))
                        (error "Archive unavailable"))
                      (buffer-substring-no-properties url-http-end-of-headers (point-max))))
            (kill-buffer response)))
        (unless (file-name-absolute-p url) (error "Expected an HTTP(S) archive or absolute directory"))
        (insert-file-contents url))
      (goto-char (point-min))
      (let ((contents (read (current-buffer))))
        (unless (and (listp contents) (= (car contents) 1)) (error "Invalid archive index"))
        (cdr contents)))))

(defun nix-tools-elpa-compare (current latest)
  "Compare CURRENT and LATEST using Emacs version semantics."
  (condition-case nil
    (let ((before (version-to-list current)) (after (version-to-list latest)))
      (cond
        ;; MELPA timestamps and release versions are different channels.
        ((not (eq (>= (car before) 19000000) (>= (car after) 19000000))) "unknown")
        ((version-list-< before after) "outdated")
        ((version-list-< after before) "ahead")
        (t "up-to-date")))
    (error "unknown")))

(let* ((json-object-type 'alist) (json-key-type 'symbol) (json-array-type 'list)
       (json-null nil) (json-false nil)
       (settings (json-read-file (getenv "NIX_TOOLS_EMACS_CONFIG")))
       (archives (alist-get 'archives settings))
       (priorities (alist-get 'archivePriorities settings))
       (pins (alist-get 'pins settings))
       (timeout (alist-get 'timeout settings))
       (cache (make-hash-table :test 'equal))
       (rows nil))
  (dolist (package (alist-get 'packages settings))
    (let* ((name (alist-get 'name package)) (symbol (intern name))
           (current (alist-get 'current package))
           (state (alist-get 'state package)) (detail (alist-get 'detail package))
           (pin (alist-get symbol pins)) (latest "") (source "")
           (best-priority nil) (failed nil))
      (when (equal state "")
        (if (equal current "")
          (setq state "unknown" detail "No installed version; requirements are minimums")
          (dolist (archive archives)
            (let* ((archive-name (symbol-name (car archive)))
                   (priority (or (alist-get (car archive) priorities) 0)))
              (when (or (not pin) (equal pin archive-name))
                (unless (gethash archive-name cache)
                  (puthash archive-name
                           (condition-case nil
                             (cons 'ok (nix-tools-elpa-archive (cdr archive) timeout))
                             (error '(error))) cache))
                (let ((index (gethash archive-name cache)))
                  (if (eq (car index) 'error)
                    (setq failed t)
                    (dolist (entry (cdr index))
                      (when (eq (car-safe entry) symbol)
                        (condition-case nil
                          (let ((version (package-version-join (aref (cdr entry) 0))))
                            (when (or (null best-priority) (> priority best-priority)
                                      (and (= priority best-priority) (version< latest version)))
                              (setq best-priority priority latest version source archive-name)))
                          (error (setq failed t))))))))))
          (cond (failed (setq state "error" detail "Archive refresh failed; no cached version was used"))
                ((equal latest "") (setq state "unknown" detail "Package absent from the configured archives or pin"))
                (t (setq state (nix-tools-elpa-compare current latest))
                  (when (equal state "unknown")
                    (setq detail "Versions use incompatible channels or unreadable version syntax"))))))
      (push `((name . ,name) (state . ,state) (current . ,current)
              (latest . ,latest) (detail . ,detail) (source . ,source)) rows)))
  (unless rows
    (setq rows '(((name . "environment") (state . "skipped")
                  (detail . "No external dependencies in this environment")))))
  (with-temp-file (alist-get 'output settings)
    (insert (json-encode `((schemaVersion . 1) (results . ,(vconcat (nreverse rows))))))))
