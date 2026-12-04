import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import patch_dockerfile

DOCKERFILE = """\
FROM rockylinux:8 AS builder
RUN <<EOF
dnf -y install cmake autoconf automake libtool pkgconfig make patch git \\
\tpython3.11-pip
EOF
RUN <<EOF
alternatives --set python3 /usr/bin/python3.11
python3 -m pip install meson ninja
EOF

FROM builder AS rnnoise
RUN <<EOF
git clone -b v0.2 --depth=1 https://github.com/xiph/rnnoise.git
cd rnnoise
./autogen.sh
EOF

FROM patches AS tdesktop_rust
RUN <<EOF
cargo rustc --lib --release --crate-type staticlib --crate-type cdylib
objcopy --strip-debug target/release/libtdesktop_rust.a out.a
EOF
"""

VEC_NEON = """\
#include <arm_neon.h>
#include "os_support.h"

static inline void clear(float *out, int rows) {
   OPUS_CLEAR(out, rows);
}
"""


def gnu_sed():
    result = subprocess.run(["sed", "--version"], capture_output=True, text=True, check=False)
    return result.returncode == 0 and "GNU" in result.stdout


class PatchDockerfileTest(unittest.TestCase):
    def test_keeps_native_rust_and_fixes_rnnoise(self):
        for artifact in (
            "target/release/libtdesktop_rust.a",
            "$CARGO_TARGET_DIR/release/libtdesktop_rust.a",
        ):
            with self.subTest(artifact=artifact):
                dockerfile = DOCKERFILE.replace("target/release/libtdesktop_rust.a", artifact)
                text = patch_dockerfile.patch(dockerfile, "arm64")
                self.assertNotIn("x86_64-unknown-linux-gnu", text)
                self.assertNotIn("--target", text)
                self.assertIn(artifact, text)
                self.assertIn("cd rnnoise\nsed -i ", text)
                self.assertLess(text.index("sed -i "), text.index("./autogen.sh"))

    def test_checks_expat_on_both_architectures(self):
        for arch in ("x86_64", "arm64"):
            with self.subTest(arch=arch):
                text = patch_dockerfile.patch(DOCKERFILE, arch)
                self.assertIn("'expat >= 2.5.0' python3.12", text)
                self.assertIn("python3.12 -c 'import pyexpat'", text)
                self.assertEqual("cd rnnoise\nsed -i " in text, arch == "arm64")

    @unittest.skipUnless(gnu_sed(), "the fix runs with GNU sed in the Rocky Linux image")
    def test_the_rnnoise_fix_matches_upstream(self):
        with tempfile.TemporaryDirectory() as temp:
            source = Path(temp) / "src"
            source.mkdir()
            (source / "vec_neon.h").write_text(VEC_NEON)
            subprocess.run(["bash", "-c", patch_dockerfile.RNNOISE_FIX], cwd=temp, check=True)
            fixed = (source / "vec_neon.h").read_text()
        self.assertIn('#include "opus_types.h"\n#include "common.h"\n', fixed)
        self.assertIn("RNN_CLEAR(out, rows);", fixed)
        self.assertNotIn("os_support.h", fixed)

    def test_fails_when_upstream_moves(self):
        with self.assertRaises(patch_dockerfile.PatchError):
            patch_dockerfile.patch(DOCKERFILE.replace(" AS tdesktop_rust", " AS tlottie"), "arm64")
        with self.assertRaises(patch_dockerfile.PatchError):
            patch_dockerfile.patch(DOCKERFILE.replace("--lib", "--lib --target x86_64"), "arm64")
        with self.assertRaises(patch_dockerfile.PatchError):
            patch_dockerfile.patch(DOCKERFILE.replace("cd rnnoise\n", ""), "arm64")
        with self.assertRaises(patch_dockerfile.PatchError):
            patch_dockerfile.patch(
                DOCKERFILE.replace("alternatives --set", "update-alternatives --set"), "x86_64"
            )

    def test_main_rewrites_the_file(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "Dockerfile"
            path.write_text(DOCKERFILE)
            args = [str(path), "--arch", "arm64"]
            self.assertEqual(patch_dockerfile.main(args), 0)
            self.assertIn("target/release/libtdesktop_rust.a", path.read_text())
            self.assertEqual(patch_dockerfile.main(args), 1)


if __name__ == "__main__":
    unittest.main()
