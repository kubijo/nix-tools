#lang racket
;; Preserve bracket forms, strings, vectors, and quoting.
(define sample-data '#(alpha (beta gamma) "λ; (literal)"))
(define (sample-label name)
  (let ([prefix "hello "])
    ;; Nested body.
    (cond [name (string-append prefix name)]
          [else "world"])))
(define (sample-record value)
  `((value . ,value) (items ,@(list 'a 'b))))
