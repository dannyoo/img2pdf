import SwiftUI
import UniformTypeIdentifiers

struct ImagePages {

    private(set) var urls: [URL] = []
    var selection: Int?

    mutating func insertFiles(_ files: [URL], at offset: Int) -> Int {
        let accepted = files.filter { url in
            guard url.isFileURL,
                  let properties = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentTypeKey]),
                  properties.isRegularFile == true, let type = properties.contentType else { return false }
            return PDFExporter.inputTypes.contains { type.conforms(to: $0) }
        }
        guard !accepted.isEmpty else { return 0 }
        let index = min(max(0, offset), urls.endIndex)
        urls.insert(contentsOf: accepted, at: index)
        selection = index
        return accepted.count
    }

    mutating func move(_ offsets: IndexSet, to destination: Int) {
        guard !offsets.isEmpty else { return }
        urls.move(fromOffsets: offsets, toOffset: destination)
        selection = destination - offsets.count(in: 0..<destination)
    }

    mutating func removeSelected() {
        guard let index = selection, urls.indices.contains(index) else { return }
        urls.remove(at: index)
        selection = urls.isEmpty ? nil : min(index, urls.count - 1)
    }
}
