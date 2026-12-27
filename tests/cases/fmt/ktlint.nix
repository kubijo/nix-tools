{ toolPkgs }:
{
  jdk = toolPkgs.jdk25;
  kotlin.configFile = ../../fixtures/kotlin/.editorconfig;
}
