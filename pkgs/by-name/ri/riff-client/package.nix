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
  replaceVars,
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

  patches = [
    # Soloist is a prebuilt binary that Riff downloads at runtime, so it can't be
    # patchelf'ed here. Run it through our dynamic loader, with its libraries.
    (replaceVars ./run-soloist-on-nixos.patch {
      inherit (stdenv.cc.bintools) dynamicLinker;
      libraryPath = lib.makeLibraryPath [
        libpulseaudio
        pipewire
        stdenv.cc.cc # libatomic
      ];
      pipewireConfigDir = "${pipewire}/share/pipewire";
    })
  ];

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
