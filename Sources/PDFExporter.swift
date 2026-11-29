import CoreGraphics
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum PDFExporter {
    static let inputTypes: [UTType] = [
        UTType.heif, .heic, .jpeg, .png, .webP, UTType("public.avif")
    ].compactMap { $0 }
    static let inputFormatNames = "HEIF, HEIC, JPEG, PNG, WebP, or AVIF"

    static func write(images: [URL], to destination: URL, jpegQuality: Double) throws {
        guard !images.isEmpty else { throw ExportError("Choose at least one image to export.") }
        guard (0...1).contains(jpegQuality) else {
            throw ExportError("JPEG quality must be between 0 and 1.")
        }
        guard destination.isFileURL else {
            throw ExportError("Choose a file location for “\(destination.lastPathComponent)”.")
        }

        // A sibling temporary file permits a single atomic rename, even on external volumes.
        let template = destination.deletingLastPathComponent().appendingPathComponent(".img2pdf.XXXXXX")
        var temporary = Array(template.path.utf8CString)
        let descriptor = mkstemp(&temporary)
        guard descriptor >= 0 else { throw outputError(destination, code: errno) }
        var installed = false
        defer { if !installed { unlink(temporary) } }

        guard let stream = fdopen(descriptor, "wb") else {
            let failure = outputError(destination, code: errno)
            close(descriptor)
            throw failure
        }
        do {
            try render(images, quality: jpegQuality, into: stream, destination: destination)
            guard ferror(stream) == 0 else { throw outputError(destination, code: EIO) }
        } catch {
            fclose(stream)
            throw error
        }
        guard fclose(stream) == 0 else { throw outputError(destination, code: errno) }
        guard rename(temporary, destination.path) == 0 else { throw outputError(destination, code: errno) }
        installed = true
    }

    private static func render(_ images: [URL], quality: Double, into stream: UnsafeMutablePointer<FILE>,
                               destination: URL) throws {
        // Quartz has no throwing close operation. Use a checked stream so a short write
        // or failed final flush cannot replace a good destination with a partial PDF.
        var callbacks = CGDataConsumerCallbacks(putBytes: { info, buffer, count in
            guard let info else { return 0 }
            return fwrite(buffer, 1, count, info.assumingMemoryBound(to: FILE.self))
        }, releaseConsumer: nil)
        guard let consumer = CGDataConsumer(info: stream, cbks: &callbacks),
              let context = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            throw ExportError("Could not create a PDF for “\(destination.lastPathComponent)”.")
        }
        defer { context.closePDF() }

        for url in images {
            try autoreleasepool {
                let image = try jpegImage(from: url, quality: quality)
                let width = CGFloat(image.width), height = CGFloat(image.height)
                // One point per oriented pixel, up to the standard PDF page-size limit.
                let scale = min(1, 14_400 / max(width, height))
                var box = CGRect(x: 0, y: 0, width: width * scale, height: height * scale)
                context.beginPage(mediaBox: &box)
                context.draw(image, in: box)
                context.endPage()
            }
            guard ferror(stream) == 0 else { throw outputError(destination, code: EIO) }
        }
    }

    // ImageIO can identify an image sequence separately from its file's base type.
    private static let supportedTypes = Set(inputTypes.map(\.identifier))
        .union(["public.heifs", "public.heics", "public.avis"])

    private static func jpegImage(from url: URL, quality: Double) throws -> CGImage {
        let name = url.lastPathComponent
        guard url.isFileURL, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let type = CGImageSourceGetType(source) else {
            throw ExportError("Could not read “\(name)” as an image.")
        }
        guard supportedTypes.contains(type as String) else {
            throw ExportError("“\(name)” is not a supported image. Choose \(inputFormatNames).")
        }

        // With no maximum pixel size, ImageIO applies rotations and mirroring at full resolution.
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceShouldCacheImmediately: true]
        let index = CGImageSourceGetPrimaryImageIndex(source)
        guard index < CGImageSourceGetCount(source),
              let pixels = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary),
              CGImageSourceGetStatusAtIndex(source, index) == .statusComplete else {
            throw ExportError("Could not decode “\(name)”. The image may be incomplete or damaged.")
        }

        guard let data = CFDataCreateMutable(nil, 0),
              let encoder = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ExportError("Could not start JPEG compression for “\(name)”.")
        }
        let properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality,
                                           kCGImageDestinationBackgroundColor: CGColor(gray: 1, alpha: 1)]
        CGImageDestinationAddImage(encoder, pixels, properties as CFDictionary)
        // Give Quartz a JPEG-backed image, not the decoded bitmap, to embed the DCT stream.
        guard CGImageDestinationFinalize(encoder), let provider = CGDataProvider(data: data),
              let jpeg = CGImage(jpegDataProviderSource: provider, decode: nil,
                                 shouldInterpolate: true, intent: .defaultIntent) else {
            throw ExportError("Could not compress “\(name)” for the PDF.")
        }
        return jpeg
    }

    private static func outputError(_ destination: URL, code: Int32) -> ExportError {
        let reason = NSError(domain: NSPOSIXErrorDomain, code: Int(code)).localizedDescription
        return ExportError("Could not save “\(destination.lastPathComponent)”: \(reason)")
    }

    private struct ExportError: LocalizedError {
        let errorDescription: String?

        init(_ message: String.LocalizationValue) {
            errorDescription = String(localized: message)
        }
    }
}
