;; Preserve strings, vectors, and quoting.
(define sample-data '(alpha (beta gamma) "λ; (literal)" #(1 2)))
(define (sample-label name)
  (let ((prefix "hello "))
    ;; Nested body.
    (string-append prefix (if name
                            name
                            "world"))))
(define (sample-record value)
  `((value . ,value) (items ,@(list 'a 'b))))
