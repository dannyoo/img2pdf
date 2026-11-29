import AppKit
import ImageIO
import SwiftUI

struct PageList: View {
    let images: [URL]
    @Binding var selection: Int?
    let onInsert: ([URL], Int) -> Void
    let onMove: (IndexSet, Int) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            List(selection: $selection) {
                ForEach(images.indices, id: \.self) { index in
                    let url = images[index]
                    HStack(spacing: 12) {
                        Text((index + 1).formatted())
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 24, alignment: .trailing)
                            .accessibilityLabel("Page \(index + 1)")
                        PageThumbnail(url: url)
                            .id(url)
                        Text(verbatim: url.lastPathComponent)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .padding(.vertical, 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                    .help(url.path)
                    .tag(index)
                }
                .dropDestination(for: URL.self, action: onInsert)
                .onMove(perform: onMove)
            }
            .listStyle(.plain)
            .accessibilityLabel("Pages in PDF order")
            .onChange(of: selection) { index in
                if let index { proxy.scrollTo(index) }
            }
        }
    }
}

private struct PageThumbnail: View {
    let url: URL
    @ViewState private var image: CGImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .fill(.quaternary)
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 52, height: 40)
        .accessibilityHidden(true)
        .task {
            guard image == nil else { return }
            let thumbnail = await ThumbnailReader.shared.read(url)
            if !Task.isCancelled { image = thumbnail }
        }
    }
}

// Keep ImageIO off the main actor and bound concurrent reads while scrolling.
private actor ThumbnailReader {
    static let shared = ThumbnailReader()

    func read(_ url: URL) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        return autoreleasepool {
            let options = [kCGImageSourceShouldCache: false] as CFDictionary
            guard let source = CGImageSourceCreateWithURL(url as CFURL, options) else { return nil }
            let thumbnailOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 104,
                kCGImageSourceShouldCacheImmediately: true
            ]
            return CGImageSourceCreateThumbnailAtIndex(
                source, CGImageSourceGetPrimaryImageIndex(source), thumbnailOptions as CFDictionary
            )
        }
    }
}
