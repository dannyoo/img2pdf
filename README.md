# Image to PDF

<img src="Assets/AppIcon.svg" alt="Image to PDF app icon" width="96">

Combine **HEIF/HEIC, JPEG, PNG, WebP, and AVIF** images into a single PDF on your Mac. Each image becomes one page, in the order you choose. All processing happens locally; the original files stay unchanged.

## Build and open

You’ll need macOS 13 or later, the Xcode Command Line Tools (`xcode-select --install`), and [uv](https://docs.astral.sh/uv/getting-started/installation/). From the repository root, run:

```sh
uv run build.py
open "build/Image to PDF.app"
```

To keep the app, drag `Image to PDF.app` from `build/` into Applications. You don’t need uv to run the built app.

## Make a PDF

1. Drag images from Finder into the page list, or choose **Add Images…** (`⌘O`). Drop between two rows to insert images there.
2. Drag rows to set the page order, or select a row and use **Move Up**, **Move Down**, or **Remove**.
3. Adjust **PDF image quality**. Lower values apply more JPEG compression for a smaller PDF; higher values retain more detail. The percentage sets image quality, not a target file size.
4. Choose **Export PDF…** (`⌘S`) and select a save location.

Pages follow each image’s orientation and proportions. Transparent areas appear white in the PDF.
