{ toolPkgs }:
{
  emacs = toolPkgs.emacs-nox;
  elisp.backend = "elisp-autofmt";
}
