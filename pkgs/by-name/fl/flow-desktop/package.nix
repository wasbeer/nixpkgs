{
  lib,
  rustPlatform,
  fetchFromGitHub,
  fetchPnpmDeps,
  aws-lc,
  cargo-tauri,
  dbus,
  glib-networking,
  gst_all_1,
  gtk3,
  libayatana-appindicator,
  nodejs,
  nodejs-slim,
  pkg-config,
  pnpm_11,
  pnpmConfigHook,
  sqlite,
  webkitgtk_4_1,
  wrapGAppsHook3,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  # `flow` is already taken in nixpkgs by Facebook's type checker.
  pname = "flow-desktop";
  version = "0.1.0-beta4";

  src = fetchFromGitHub {
    owner = "Flow-Tube";
    repo = "Flow-Desktop";
    tag = "v${finalAttrs.version}";
    hash = "sha256-pC7eWBxsDpLUSQPjs7xd0uZHJ+ozGUxXM9NwpsjAUOU=";
  };

  cargoRoot = "src-tauri";
  buildAndTestSubdir = finalAttrs.cargoRoot;
  cargoHash = "sha256-Y/dF8kFjC4q3jqk936top0Hhpz4d8cB2cWF5IK/IMhc=";

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    pnpm = pnpm_11;
    fetcherVersion = 5;
    hash = "sha256-89GJAS9uWHzgMN76uKgIAKGKEKkgBED4U4q2LtKQahY=";
  };

  nativeBuildInputs = [
    cargo-tauri.hook
    nodejs
    pkg-config
    pnpm_11
    pnpmConfigHook
    wrapGAppsHook3
  ];

  buildInputs = [
    aws-lc
    dbus
    glib-networking
    gst_all_1.gst-libav
    gst_all_1.gst-plugins-bad
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gstreamer
    gtk3
    libayatana-appindicator
    sqlite
    webkitgtk_4_1
  ];

  # Set in src-tauri/.cargo/config.toml, but cargo ignores `build.rustflags`
  # there because cargoSetupHook sets `target.<triple>.rustflags`.
  env.RUSTFLAGS = "--cfg reqwest_unstable";

  tauriBuildFlags = [
    # No updater artifacts, which would need upstream's signing key.
    "--config"
    "tauri.local.conf.json"
  ]
  # Upstream builds betas and release candidates as "Flow Beta", which keeps
  # its data apart from the stable app.
  ++ lib.optionals (lib.hasInfix "-" finalAttrs.version) [
    "--config"
    "tauri.prerelease.conf.json"
  ];

  # The release profile uses fat LTO, which would be repeated for each of the
  # many integration test binaries.
  doCheck = false;

  postInstall = ''
    # Tells Flow that a package manager owns its updates, which turns off the
    # in-app updater and the user-level flow:// handler.
    for sidecar in $out/lib/*/sidecar; do
      touch "$(dirname "$sidecar")/distro-managed"
    done
  '';

  preFixup = ''
    gappsWrapperArgs+=(
      # The tray library is loaded with dlopen.
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ libayatana-appindicator ]}
      # Probes the video decoders at startup with gst-inspect-1.0.
      --prefix PATH : ${lib.makeBinPath [ gst_all_1.gstreamer ]}
      # Runs the fallback for YouTube's bot check.
      --set-default FLOW_NODE ${lib.getExe nodejs-slim}
    )
  '';

  meta = {
    description = "Privacy-first YouTube and YouTube Music client with local recommendations";
    homepage = "https://github.com/Flow-Tube/Flow-Desktop";
    changelog = "https://github.com/Flow-Tube/Flow-Desktop/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.gpl3Only;
    maintainers = [ ];
    mainProgram = "flow-desktop";
    platforms = lib.platforms.linux;
  };
})
