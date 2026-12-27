{ toolPkgs }:
{
  kotlin = {
    tool = "ktfmt";
    package = toolPkgs.ktfmt;
    extraOptions = [ "--kotlinlang-style" ];
  };
}
