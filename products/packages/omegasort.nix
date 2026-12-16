{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:
rustPlatform.buildRustPackage (final: {
  pname = "omegasort";
  version = "0.3.0";
  src = fetchFromGitHub {
    owner = "houseabsolute";
    repo = "omegasort";
    tag = "v${final.version}";
    hash = "sha256-fcSFAUZX7Tv/gQJibLp8gxDb5Ej9mZO86S+wWlXKmCI=";
  };
  cargoHash = "sha256-cQA9lEmVDvkhoAa5rvH1r0l3h77PG+sebIzTrqV+Sco=";
  meta = {
    description = "Sort line-oriented text files including Git ignore patterns";
    homepage = "https://github.com/houseabsolute/omegasort";
    license = with lib.licenses; [
      mit
      asl20
    ];
    mainProgram = "omegasort";
  };
})
