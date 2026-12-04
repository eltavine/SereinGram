{
  lib,
  stdenv,
  fetchurl,
  runCommand,
  cargo,
  rustc,
  git,
  pkg-config,
  cmake,
  openssl,
}:

let
  tlottie = fetchurl {
    url = "https://codeload.github.com/dkaraush/tlottie/tar.gz/92df98dc209bc39b1e567ec74a8c86a0af5239de";
    sha256 = "7855c45912e59c51fbc530af5e849d6867e52e4d64a0117815add728e5cbee92";
  };
  walletEngine = fetchurl {
    url = "https://codeload.github.com/i582/wallet-engine/tar.gz/e59e0d89d7ee90c388bf36e3334c5b276f396697";
    sha256 = "45d22ed481dc4fab07390abfa811c095c424e11c745e87b9d0d27b40efa17da2";
  };
  walletPatch = fetchurl {
    url = "https://raw.githubusercontent.com/desktop-app/patches/cb0462cbe5e54f7db94d91a5986ecd32ce65943b/wallet-engine.patch";
    sha256 = "47dcde3477e056de86ba13c8cf55eadf4b1309d0e904bbe06ab0592f0fbe2cfe";
  };
  tinylid = fetchurl {
    url = "https://codeload.github.com/dkaraush/tinylid/tar.gz/dc720ee2289ff0cbf5959a888294be1b928ac072";
    sha256 = "3022b6d7f279ac760235d3b616d6c47359a6ebc1b87ee48837470991cd526520";
  };
  tinyasrRev = "e034289132667fa8e87dd8d474a4dc59d447b2dc";
  tinyasrFiles = {
    "Cargo.toml" = "46347a3b3ac27c9d1f6d9a31a57947eab546ff3ab974b6a57fe57b141cbadedb";
    "include/tinyasr.h" = "495d8dd253591f61411ffed7e58d10db701d19bdbeb1f7af7ac21eff83bf7ca0";
    "src/compat.rs" = "7e253cfd841d42ad96267958c445217c9b9b3f0c32c2d8e28ede5365667d78f7";
    "src/fbank.rs" = "25429086c4f476da693e99b495ab15d5752a4468e19309ac295decadb8c1e2b8";
    "src/ffi.rs" = "1d5d5360f038bba52e5d49b854281c2020cd8a414ef0ccce18521bbdf785730a";
    "src/file.rs" = "28b689be25e51948ae42547192752eccd11749ae3a1f131b961248985459cdc3";
    "src/kernels.rs" = "7f3ba659418a502a56984da7253b6fd7dbb3c73b4d4570b71c8ecc1ac8bc457a";
    "src/lib.rs" = "3502644a9a6c09cf9aa01f224d2c803a945a95df892cb6be768ea368727105e4";
    "src/model.rs" = "dc4cd020deeb13f2d211ea006de2c9b6236107974354d7235de0abd7ee98112a";
    "src/no_std_runtime.rs" = "33009222938f7172063f71c39ee6827112b08f41ca6ffc5d94676c7a70f597e7";
    "src/onnx.rs" = "0317d82b2f81170f25415414efe17d28d341ffe9150f78d665255a1a03ee0245";
    "src/par.rs" = "69360ff86dbec885ec2b8eeac4d8b485bd925cd833b93b856b6d3f74372f38dc";
    "src/pool.rs" = "8b0870639a0a8e585ee5dd6ea7cbced7a91dcf51467026a9ef44b10749a32859";
    "src/session.rs" = "fcda8602c463477372338ef091656fa78c40e2cc328b3d3765d58616499857e3";
    "src/text.rs" = "538f5702b828b70be5bcc96e4f15687bdeb53fb42a9265d3ea7397c6f9819ece";
    "src/vad.rs" = "39f8c29e39a2cfa8472faf1c030acc34a7561a57e8f2806a2bb9375c5088c0cf";
  };
  tinyasr = runCommand "tinyasr-src" { } (
    lib.concatStringsSep "\n" (
      lib.mapAttrsToList (
        path: sha256:
        let
          file = fetchurl {
            url = "https://raw.githubusercontent.com/dkaraush/tinyasr/${tinyasrRev}/${path}";
            inherit sha256;
          };
        in
        ''
          mkdir -p "$out/$(dirname ${lib.escapeShellArg path})"
          cp ${file} "$out/${path}"
        ''
      ) tinyasrFiles
    )
  );
  sources = builtins.fromJSON (builtins.readFile ../flatpak/tdesktop-rust-cargo-sources.json);
  vendor = runCommand "tdesktop-rust-vendor" { } (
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
    ) sources
  );
in
stdenv.mkDerivation {
  pname = "tdesktop-rust";
  version = "7.5.0";
  dontUnpack = true;
  dontConfigure = true;
  nativeBuildInputs = [
    cargo
    rustc
    git
    pkg-config
    cmake
  ];
  buildInputs = [ openssl ];

  buildPhase = ''
    runHook preBuild
    mkdir tlottie wallet-engine tinyasr tinylid
    tar xf ${tlottie} --strip-components=1 -C tlottie
    tar xf ${walletEngine} --strip-components=1 -C wallet-engine
    git -C wallet-engine apply ${walletPatch}
    cp -r ${tinyasr}/. tinyasr
    chmod -R u+w tinyasr
    # nixpkgs' pinned rustc/LLVM pair disagrees on llvm.x86.avx512.vpdpbusd.512.
    # Route VNNI dispatch to AVX2 so x86_64 builds cleanly without vpdpbusd intrinsics.
    sed -i -e 's/_mm256_dpbusd_avx_epi32(acc, w, a)/unreachable!()/g' \
      -e '/super::IntX86::Avx512Vnni => {/,/super::IntX86::AvxVnni => drive!(dvnni, "avxvnni,avx2,fma", int256, true, 4),/c\            super::IntX86::Avx512Vnni | super::IntX86::AvxVnni => drive!(d256_vnni, "avx2,fma", int256, false, 4),' \
      tinyasr/src/kernels.rs
    tar xf ${tinylid} --strip-components=1 -C tinylid
    cp -r ${../rust} tdesktop_rust
    chmod -R u+w tdesktop_rust

    export CARGO_HOME="$TMPDIR/cargo-home"
    export CARGO_TARGET_DIR="$PWD/target"
    export CARGO_BUILD_JOBS="$NIX_BUILD_CORES"
    export CARGO_NET_OFFLINE=true
    mkdir -p "$CARGO_HOME"
    cat > "$CARGO_HOME/config.toml" <<EOF
    [source.crates-io]
    replace-with = "vendored-sources"
    [source.vendored-sources]
    directory = "${vendor}/cargo/vendor"
    EOF
    cargo build --offline --locked --release --manifest-path tdesktop_rust/Cargo.toml
    (
      cd tdesktop_rust
      cargo run --offline --locked --release \
        --manifest-path ../wallet-engine/bindgen/cpp/bindgen/Cargo.toml -- \
        --library --out-dir ../bindings ../target/release/libtdesktop_rust.so
    )
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib" "$out/include/tlottie" "$out/include/wallet_engine" "$out/include/tinyasr" "$out/include/tinylid"
    cp target/release/libtdesktop_rust.a "$out/lib/"
    cp tlottie/include/tlottie.h "$out/include/tlottie/"
    cp tinyasr/include/tinyasr.h "$out/include/tinyasr/"
    cp tinylid/include/tinylid.h "$out/include/tinylid/"
    cp bindings/* "$out/include/wallet_engine/"
    runHook postInstall
  '';

  meta = {
    description = "Combined Rust archive and wallet bindings for Telegram Desktop";
    license = with lib.licenses; [
      mit
      asl20
    ];
    platforms = lib.platforms.linux;
  };
}
