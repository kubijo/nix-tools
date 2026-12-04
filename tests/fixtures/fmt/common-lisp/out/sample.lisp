;; Preserve strings, vectors, quoting, and function references.
(defparameter *sample-data* '(alpha (beta gamma) "λ; (literal)" #(1 2)))
(defun sample-label (name)
  "Build a label for NAME."
  (let ((prefix "hello "))
    ;; Nested body.
    (concatenate 'string prefix (if name
                                  (string-upcase name)
                                  "world"))))
(defun sample-record (value)
  `((value . ,value) (items . ,(mapcar #'identity '(a b)))))
