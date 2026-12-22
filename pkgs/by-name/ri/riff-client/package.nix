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
  gnome,
  gst_all_1,
  gtk4,
  jre_headless,
  libadwaita,
  libpulseaudio,
  librsvg,
  meson,
  ninja,
  openssl,
  pipewire,
  pkg-config,
  rustPlatform,
  rustc,
  webp-pixbuf-loader,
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
  version = "26.12-unstable-2026-12-21";

  src = fetchFromGitHub {
    owner = "Riff-Developers";
    repo = "riff";
    tag = "v19";
    hash = "sha256-oUt8IZOkGcczr1XX3Ke4q1uSW0TlJQV3+1I10V2NJvg=";
  };

  cargoDeps = rustPlatform.fetchCargoVendor {
    inherit (finalAttrs) pname version src;
    hash = "sha256-HMjrBfFBP9+Y6YzWLzg3IA9S1ENe3qRz9ooBfBq31iY=";
  };

  postPatch = ''
    substituteInPlace src/meson.build --replace-fail \
      "cargo_output = 'src' / rust_target / meson.project_name()" \
      "cargo_output = 'src' / '${stdenv.hostPlatform.rust.cargoShortTarget}' / rust_target / meson.project_name()"

    # Soloist is a prebuilt binary that Riff downloads at runtime. It dlopens
    # PipeWire/PulseAudio when playback starts, and only uses PipeWire if it finds
    # client.conf in /usr/share/pipewire, /etc/pipewire or PIPEWIRE_CONFIG_DIR.
    # LD_LIBRARY_PATH works both through nix-ld and in FHS environments, unlike
    # NIX_LD_LIBRARY_PATH. Set on this process only, to not leak into others.
    substituteInPlace crates/riff-playback/src/player/soloist/process.rs --replace-fail \
      "    if let Some(name) = effects {" \
      '    let mut libs = "${
        lib.makeLibraryPath [
          pipewire
          libpulseaudio
        ]
      }".to_string();
        if let Ok(path) = std::env::var("LD_LIBRARY_PATH") {
            if !path.is_empty() {
                libs = format!("{libs}:{path}");
            }
        }
        command.env("LD_LIBRARY_PATH", libs);
        if std::env::var_os("PIPEWIRE_CONFIG_DIR").is_none() {
            command.env("PIPEWIRE_CONFIG_DIR", "${pipewire}/share/pipewire");
        }
        if let Some(name) = effects {'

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

  # Spotify serves many covers as WebP, which gdk-pixbuf's default loaders.cache
  # can't decode. In postInstall to run before gappsWrapperArgsHook.
  postInstall = ''
    export GDK_PIXBUF_MODULE_FILE="${
      gnome._gdkPixbufCacheBuilder_DO_NOT_USE {
        extraLoaders = [
          librsvg
          webp-pixbuf-loader
        ];
      }
    }"
  '';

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
