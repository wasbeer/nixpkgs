{
  lib,
  stdenv,
  alsa-lib,
  appstream,
  blueprint-compiler,
  cargo,
  desktop-file-utils,
  fetchFromGitHub,
  fetchurl,
  gettext,
  glib,
  gst_all_1,
  gtk4,
  jre_headless,
  libadwaita,
  libpulseaudio,
  meson,
  ninja,
  openssl,
  pipewire,
  pkg-config,
  rustPlatform,
  rustc,
  wrapGAppsHook4,
}:

let
  # Upstream generates the `spotify-api` workspace crate from the checked-in
  # OpenAPI spec at build time. The generator version is pinned upstream
  # (scripts/api/generate-spotify-api.sh); output from other versions does not
  # match Cargo.lock.
  openapiGeneratorJar = fetchurl {
    url = "https://repo1.maven.org/maven2/org/openapitools/openapi-generator-cli/7.12.0/openapi-generator-cli-7.12.0.jar";
    hash = "sha256-M+ffp6HwTVhAXuEq4Z4sb8KpFJfPLlb6aPGHWpXL8iA=";
  };
in
stdenv.mkDerivation (finalAttrs: {
  # `riff` is already taken in nixpkgs by DeterminateSystems' riff.
  pname = "riff-client";
  version = "26.10-unstable-2026-11-28";

  src = fetchFromGitHub {
    owner = "Riff-Developers";
    repo = "riff";
    tag = "snapshot-205";
    hash = "sha256-qBQ/CWCRODBpfRqZdbF8R1YNGSUjsN7zzQAjX/S5axg=";
  };

  cargoDeps = rustPlatform.fetchCargoVendor {
    inherit (finalAttrs) pname version src;
    hash = "sha256-9wZ8YE9rubjn6oqmUIRqE/ggMTn7eMoZo/crrGFCexI=";
  };

  postPatch = ''
    substituteInPlace src/meson.build --replace-fail \
      "cargo_output = 'src' / rust_target / meson.project_name()" \
      "cargo_output = 'src' / '${stdenv.hostPlatform.rust.cargoShortTarget}' / rust_target / meson.project_name()"

    patchShebangs --build scripts/api/generate-spotify-api.sh
    OPENAPI_GENERATOR_JAR=${openapiGeneratorJar} \
      scripts/api/generate-spotify-api.sh
  '';

  nativeBuildInputs = [
    appstream
    blueprint-compiler
    cargo
    desktop-file-utils
    gettext
    glib # for glib-compile-schemas
    gtk4 # for gtk-update-icon-cache
    jre_headless
    meson
    ninja
    pkg-config
    rustPlatform.bindgenHook
    rustPlatform.cargoSetupHook
    rustc
    wrapGAppsHook4
  ];

  buildInputs = [
    alsa-lib
    glib
    # GtkMediaFile plays the VP9/WebM setup guides on the login page.
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gstreamer
    gtk4
    libadwaita
    libpulseaudio
    openssl
    pipewire
  ];

  mesonBuildType = "release";

  env.CARGO_BUILD_TARGET = stdenv.hostPlatform.rust.rustcTargetSpec;

  meta = {
    description = "Spotify client for the GNOME desktop, successor of Spot";
    longDescription = ''
      Riff is a GTK4/libadwaita Spotify client that puts your music library
      front and center. Requires a Spotify Premium account.
    '';
    homepage = "https://github.com/Riff-Developers/riff";
    license = lib.licenses.mit;
    maintainers = [ ];
    mainProgram = "riff";
    platforms = lib.platforms.linux;
  };
})
