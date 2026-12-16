{
  ignoreFile = {
    files = [
      ".ignore"
      "search/.rgignore"
      "search/.fdignore"
      ".prettierignore"
      "containers/.containerignore"
    ];
    patterns = [
      "**/.gitignore"
      "**/.dockerignore"
      "containers/*.Dockerfile.dockerignore"
      "packages/*/.npmignore"
    ];
  };
}
