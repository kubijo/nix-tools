;;; elisp.el --- Batch formatting defaults -*- lexical-binding: t; -*-
;; URL: https://github.com/kubijo/nix-tools

;;; Commentary:
;; Shared defaults for the isolated elisp-autofmt formatter.

;;; Code:
(setq-default indent-tabs-mode nil
              fill-column 80)
(setq elisp-autofmt-format-quoted nil)
