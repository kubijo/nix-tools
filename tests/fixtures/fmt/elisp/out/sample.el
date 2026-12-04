;;; sample.el --- Fixture -*- lexical-binding: t; -*-
;; Keep Unicode and reader syntax.
(defvar sample-data '(alpha (beta gamma) "λ; (literal)" [1 2]))
(defun sample-label (name)
  "Build a label for NAME."
  (let ((prefix "hello\n"))
    ;; Nested body.
    (concat prefix (if name
                     (format "%s" name)
                     "world"))))
(defun sample-record (value)
  `((value . ,value) (quoted . 'symbol)))
