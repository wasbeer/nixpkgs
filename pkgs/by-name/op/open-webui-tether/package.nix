{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
  makeWrapper,
  makeDesktopItem,
  copyDesktopItems,
  electron_45,
  python3,
  commandLineArgs ? "",
}:

let
  electron = electron_45;
  # Open Terminal runs in a per-user venv created from this interpreter;
  # `python -m uv` must resolve to nixpkgs' uv (see postPatch).
  pythonEnv = python3.withPackages (ps: [ ps.uv ]);
in
buildNpmPackage (finalAttrs: {
  # `tether` is already taken in nixpkgs by an unrelated iPhone continuity tool.
  pname = "open-webui-tether";
  version = "0.1.16";

  src = fetchFromGitHub {
    owner = "open-webui";
    repo = "tether";
    tag = "v${finalAttrs.version}";
    hash = "sha256-lEPEviiMB2F3hwXX0igwZ6VfDjLHfd3rr973pTjhGJw=";
  };

  npmDepsHash = "sha256-3TWbVnfg4FpuNJ3Mo6Fkg1w3nxP8e8lAjwSdY4SDZDA=";
  makeCacheWritable = true;

  env.ELECTRON_SKIP_BINARY_DOWNLOAD = "1";

  # postinstall runs electron-builder install-app-deps, which needs the
  # electron headers; native modules are rebuilt in preBuild instead.
  npmFlags = [ "--ignore-scripts" ];

  nativeBuildInputs = [
    makeWrapper
    copyDesktopItems
  ];

  postPatch = ''
    # The app downloads a python-build-standalone CPython (an FHS binary that
    # cannot run on NixOS) to host Open Terminal. Build the runtime as a venv
    # on top of nixpkgs Python + uv instead; a stale/broken runtime dir fails
    # the `--version` probe above this point and gets recreated.
    substituteInPlace src/main/runtime.ts \
      --replace-fail "    const arch = { arm64: 'aarch64', x64: 'x86_64' }[process.arch]" \
        "    if (process.platform === 'linux') {
          await mkdir(this.root, { recursive: true })
          await rm(this.directory, { recursive: true, force: true })
          await execute('${lib.getExe pythonEnv}', ['-m', 'venv', '--system-site-packages', this.directory])
          await this.execute(['--version'])
          await writeFile(join(this.directory, '.complete'), ''', { mode: 0o600 })
          return
        }
        const arch = { arm64: 'aarch64', x64: 'x86_64' }[process.arch]"
  '';

  preBuild = ''
    cp -r ${electron.dist} electron-dist
    chmod -R u+w electron-dist

    export npm_config_nodedir=${electron.headers}
    export npm_config_build_from_source=true
    npm rebuild --no-progress
  '';

  # `npm run build` also typechecks; only the bundle is needed.
  buildPhase = ''
    runHook preBuild

    npx electron-vite build
    npx electron-builder --linux --dir --publish never \
      -c.electronDist=electron-dist \
      -c.electronVersion=${electron.version} \
      -c.npmRebuild=false

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    # Only the app is needed; the electron runtime comes from nixpkgs.
    mkdir -p $out/opt/open-webui-tether/resources
    cp -r dist/linux-unpacked/resources/{app.asar,app.asar.unpacked,CHANGELOG.md} \
      $out/opt/open-webui-tether/resources/

    install -Dm444 build/icon.png $out/share/icons/hicolor/512x512/apps/open-webui-tether.png

    makeWrapper ${lib.getExe electron} $out/bin/open-webui-tether \
      --add-flags $out/opt/open-webui-tether/resources/app.asar \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations --enable-wayland-ime=true}}" \
      --add-flags ${lib.escapeShellArg commandLineArgs}

    runHook postInstall
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "open-webui-tether";
      desktopName = "Open WebUI Tether";
      comment = finalAttrs.meta.description;
      exec = "open-webui-tether %U";
      icon = "open-webui-tether";
      categories = [ "Utility" ];
      startupWMClass = "Open WebUI Tether";
    })
  ];

  meta = {
    description = "Desktop companion for Open WebUI";
    homepage = "https://github.com/open-webui/tether";
    changelog = "https://github.com/open-webui/tether/blob/${finalAttrs.src.tag}/CHANGELOG.md";
    # Open WebUI Enterprise License: free for personal non-production use only.
    license = lib.licenses.unfree;
    mainProgram = "open-webui-tether";
    platforms = electron.meta.platforms;
  };
})
