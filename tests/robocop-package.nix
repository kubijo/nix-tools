# The consumer supplies Robocop. Build the fixture's executable from its published wheel.
{ python3Packages, fetchPypi }:
python3Packages.buildPythonApplication (final: {
  pname = "robotframework-robocop";
  version = "9.5.0";
  format = "wheel";
  src = fetchPypi {
    inherit (final) version;
    format = "wheel";
    pname = "robotframework_robocop";
    dist = "py3";
    python = "py3";
    hash = "sha256-rT7hM2ikuDtXJWqEUgIojuU+RpbROdHmm8Ok+6scCZo=";
  };
  dependencies = with python3Packages; [
    jinja2
    msgpack
    pathspec
    platformdirs
    rich
    robotframework
    tomli-w
    typer
    typing-extensions
  ];
})
