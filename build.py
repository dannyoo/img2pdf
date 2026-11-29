# /// script
# requires-python = ">=3.9"
# dependencies = []
# ///
"""Build with `uv run build.py` on a Mac with the Xcode Command Line Tools."""

import platform
import plistlib
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parent
APP = ROOT / "build" / "Image to PDF.app"
MIN_MACOS = "13.0"


def build_icon(destination: Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as temp:
        iconset = Path(temp) / "AppIcon.iconset"
        iconset.mkdir()
        for size in (16, 32, 128, 256, 512):
            for scale in (1, 2):
                pixels = str(size * scale)
                suffix = "@2x" if scale == 2 else ""
                output = iconset / f"icon_{size}x{size}{suffix}.png"
                subprocess.run(
                    ["sips", "-s", "format", "png", "-z", pixels, pixels,
                     ROOT / "Assets" / "AppIcon.svg", "--out", output],
                    check=True, stdout=subprocess.DEVNULL,
                )
        subprocess.run(["iconutil", "-c", "icns", "-o", destination, iconset], check=True)


def main() -> None:
    if platform.system() != "Darwin":
        raise SystemExit("Build on macOS with the Xcode Command Line Tools installed.")

    contents = APP / "Contents"
    executable = contents / "MacOS" / "ImageToPDF"
    executable.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [
            "xcrun", "--sdk", "macosx", "swiftc", "-O", "-parse-as-library",
            "-swift-version", "5", "-target", f"{platform.machine()}-apple-macosx{MIN_MACOS}",
            "-module-name", "ImageToPDF", *sorted((ROOT / "Sources").glob("*.swift")),
            "-o", executable,
        ],
        check=True,
    )
    build_icon(contents / "Resources" / "AppIcon.icns")
    with (contents / "Info.plist").open("wb") as plist:
        plistlib.dump(
            {
                "CFBundleExecutable": executable.name,
                "CFBundleIconFile": "AppIcon.icns",
                "CFBundleIdentifier": "local.img2pdf.ImageToPDF",
                "CFBundleInfoDictionaryVersion": "6.0",
                "CFBundleName": "Image to PDF",
                "CFBundlePackageType": "APPL",
                "CFBundleShortVersionString": "1.0",
                "CFBundleVersion": "1",
                "LSMinimumSystemVersion": MIN_MACOS,
                "NSPrincipalClass": "NSApplication",
                "NSHighResolutionCapable": True,
            },
            plist,
        )
    subprocess.run(["codesign", "--force", "--sign", "-", APP], check=True)
    print(f"Built {APP.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
