{
  lib,
  stdenv,
  fetchurl,
  pkg-config,
  cmake,
  ninja,
  python3,
  libjpeg,
  openssl,
  libopus,
  ffmpeg,
  openh264,
  libvpx,
  libx11,
  libxtst,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxrender,
  libxrandr,
  libxi,
  glib,
  abseil-cpp,
  pipewire,
  libgbm,
  libdrm,
  libGL,
}:

let
  tgOwtSrc = fetchurl {
    name = "tg_owt.tar.gz";
    url = "https://codeload.github.com/desktop-app/tg_owt/tar.gz/a9aea5d1b0bb02a9646941906d671186e9b8bace";
    sha256 = "424ef9984029607ad11a5d7b857b0be0b8fab31c97e2216fd3f9ffcad18f3704";
  };
  libyuvSrc = fetchurl {
    url = "https://gitlab.com/chromiumsrc/libyuv/-/archive/1e2e3a35993609da1d89ac170b907719d555f4b3/libyuv-1e2e3a35993609da1d89ac170b907719d555f4b3.tar.gz";
    sha256 = "f335d89dbd544f6016fc43aea7521df225fa4e51f152032bd1d70f56536483bd";
  };
  sframeSrc = fetchurl {
    url = "https://codeload.github.com/cisco/sframe/tar.gz/6a37f061f4eda0c6594c91ecf99b5ff498c8c124";
    sha256 = "91528ae4a8dbb2c39915b5335d8d382d4daa8e41961da20341955992090dc388";
  };
  libsrtpSrc = fetchurl {
    url = "https://codeload.github.com/cisco/libsrtp/tar.gz/24b3bf8f19b6f5ab4cd2bcceb4f4064efca86fd5";
    sha256 = "063478e368d7cd13d04a908d152a46f90bfa728c4b324be6d413b0b92728207c";
  };
  abseilSrc = fetchurl {
    url = "https://codeload.github.com/abseil/abseil-cpp/tar.gz/2065f4ded0558c6f89fee67c8e5228feb4eb960e";
    sha256 = "7f4240fe135c0b0dcdd2efa664f1393b1da7e25031e17560515f452182aa0c5e";
  };
in
stdenv.mkDerivation {
  pname = "tg_owt";
  version = "0-unstable-2026-12-04";

  src = tgOwtSrc;

  postUnpack = ''
    mkdir -p "$sourceRoot/src/third_party/libyuv" \
      "$sourceRoot/src/third_party/sframe/src" \
      "$sourceRoot/src/third_party/libsrtp" \
      "$sourceRoot/src/third_party/abseil-cpp"
    tar xf ${libyuvSrc} --strip-components=1 -C "$sourceRoot/src/third_party/libyuv"
    tar xf ${sframeSrc} --strip-components=1 -C "$sourceRoot/src/third_party/sframe/src"
    tar xf ${libsrtpSrc} --strip-components=1 -C "$sourceRoot/src/third_party/libsrtp"
    tar xf ${abseilSrc} --strip-components=1 -C "$sourceRoot/src/third_party/abseil-cpp"
  '';

  postPatch = lib.optionalString stdenv.hostPlatform.isLinux ''
    substituteInPlace src/modules/desktop_capture/linux/wayland/egl_dmabuf.cc \
      --replace-fail '"libEGL.so.1"' '"${lib.getLib libGL}/lib/libEGL.so.1"' \
      --replace-fail '"libGL.so.1"' '"${lib.getLib libGL}/lib/libGL.so.1"' \
      --replace-fail '"libgbm.so.1"' '"${lib.getLib libgbm}/lib/libgbm.so.1"' \
      --replace-fail '"libdrm.so.2"' '"${lib.getLib libdrm}/lib/libdrm.so.2"'
  '';

  outputs = [
    "out"
    "dev"
  ];

  nativeBuildInputs = [
    pkg-config
    cmake
    ninja
    python3
  ];

  propagatedBuildInputs = [
    libjpeg
    openssl
    libopus
    ffmpeg
    openh264
    libvpx
    abseil-cpp
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    libx11
    libxtst
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxrender
    libxrandr
    libxi
    glib
    pipewire
    libgbm
    libdrm
    libGL
  ];

  meta = {
    description = "Fork of Google's webrtc library for Telegram Desktop";
    homepage = "https://github.com/desktop-app/tg_owt";
    license = lib.licenses.bsd3;
    platforms = lib.platforms.linux;
  };
}
