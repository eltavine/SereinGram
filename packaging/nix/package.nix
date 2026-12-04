# SereinGram never ships the official Telegram API credentials. Override
# apiId and apiHash with your own pair from https://my.telegram.org;
# testCredentials = true builds with the upstream test-only credentials, which
# is meant for automated checks, not for daily use.
{
  lib,
  stdenv,
  callPackage,
  fetchurl,
  runCommand,
  cargo,
  rustc,
  telegram-desktop,
  libpulseaudio,
  pango,
  src,
  version ? null,
  apiId ? null,
  apiHash ? null,
  testCredentials ? false,
}:

let
  rustLibraries = callPackage ./tdesktop-rust.nix { };
  tgOwt = callPackage ./tg-owt.nix { };
  twidgetSources = builtins.fromJSON (builtins.readFile ../flatpak/twidget-rust-cargo-sources.json);
  twidgetVendor = runCommand "twidget-rust-vendor" { } (
    lib.concatMapStringsSep "\n" (
      source:
      if source.type == "archive" then
        let
          archive = fetchurl { inherit (source) url sha256; };
        in
        ''
          mkdir -p "$out/${source.dest}"
          tar xf ${archive} --strip-components=1 -C "$out/${source.dest}"
        ''
      else if source.type == "inline" then
        ''
          mkdir -p "$out/${source.dest}"
          cp ${builtins.toFile source.dest-filename source.contents} "$out/${source.dest}/${source.dest-filename}"
        ''
      else
        throw "Unsupported Cargo source type: ${source.type}"
    ) twidgetSources
  );
  versionLines = lib.splitString "\n" (builtins.readFile (src + "/Telegram/build/version"));
  versionLine = lib.findFirst (lib.hasPrefix "AppVersionStr ") "AppVersionStr 0" versionLines;

  credentials =
    if apiId != null && apiHash != null then
      [
        (lib.cmakeFeature "TDESKTOP_API_ID" (toString apiId))
        (lib.cmakeFeature "TDESKTOP_API_HASH" apiHash)
      ]
    else
      lib.optionals testCredentials [ (lib.cmakeBool "TDESKTOP_API_TEST" true) ];

  unwrappedBase = telegram-desktop.unwrapped.override { tg_owt = tgOwt; };
  unwrapped = unwrappedBase.overrideAttrs (
    finalAttrs: previousAttrs: {
      pname = "sereingram-unwrapped";
      version =
        if version != null then version else lib.trim (lib.removePrefix "AppVersionStr" versionLine);
      inherit src;

      nativeBuildInputs = previousAttrs.nativeBuildInputs ++ [
        cargo
        rustc
      ];

      # The upstream recipe adds these for its own package name or newer WebRTC loopback.
      buildInputs =
        previousAttrs.buildInputs
        ++ lib.optionals stdenv.hostPlatform.isLinux [
          libpulseaudio
          pango
        ]
        ++ [ rustLibraries ];

      cmakeFlags =
        lib.filter (flag: !lib.hasPrefix "-DTDESKTOP_API_" flag) previousAttrs.cmakeFlags ++ credentials;

      preConfigure =
        (previousAttrs.preConfigure or "")
        + ''
          export CARGO_HOME="$TMPDIR/twidget-cargo-home"
          export CARGO_NET_OFFLINE=true
          mkdir -p "$CARGO_HOME"
          cat > "$CARGO_HOME/config.toml" <<EOF
          [source.crates-io]
          replace-with = "vendored-sources"
          [source.vendored-sources]
          directory = "${twidgetVendor}/cargo/vendor"
          EOF
        ''
        + lib.optionalString (credentials == [ ]) ''
          echo "SereinGram never ships the official Telegram API credentials." >&2
          echo "Override apiId and apiHash with your own pair from https://my.telegram.org," >&2
          echo "or set testCredentials = true for automated checks." >&2
          exit 1
        '';

      passthru = builtins.removeAttrs previousAttrs.passthru [ "updateScript" ];

      meta = previousAttrs.meta // {
        description = "Telegram Desktop based client with optional privacy and customization features";
        longDescription = ''
          SereinGram is an open-source Telegram client based on Telegram Desktop
          and inspired by Nagram and AyuGram. Every addition is off by default.
        '';
        homepage = "https://github.com/eltavine/SereinGram";
        changelog = "https://github.com/eltavine/SereinGram/releases";
        license = lib.licenses.gpl3Only;
        maintainers = [ ];
        mainProgram = "SereinGram";
        platforms = lib.platforms.linux;
      };
    }
  );
in
telegram-desktop.override {
  pname = "sereingram";
  inherit unwrapped;
}
