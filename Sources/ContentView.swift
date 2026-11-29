import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Select the property wrapper, not the newer @State macro that requires full Xcode.
typealias ViewState<Value> = SwiftUI.State<Value>

struct ContentView: View {
    @ViewState private var pages = ImagePages()
    @ViewState private var isDropTargeted = false
    @ViewState private var jpegQuality = 0.8
    @ViewState private var exportState = ExportState.ready
    @ViewState private var failure: ExportFailure?

    private enum ExportState: Equatable {
        case ready
        case skipped(Int)
        case exporting
        case saved(URL)
    }

    private struct ExportFailure: Identifiable {
        let id = UUID()
        let message: String
    }

    private var isExporting: Bool { exportState == .exporting }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("PDF pages")
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text("Drop images to add pages. Drag rows to reorder.")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: addImages) {
                    Label("Add Images…", systemImage: "plus")
                }
                .keyboardShortcut("o", modifiers: .command)
                .disabled(isExporting)
            }

            pagesSection
                .disabled(isExporting)

            qualitySection
                .disabled(isExporting)

            Divider()

            HStack(spacing: 12) {
                exportStatus
                Spacer(minLength: 8)
                Button("Export PDF…", action: chooseDestination)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut("s", modifiers: .command)
                    .disabled(pages.urls.isEmpty || isExporting)
            }
        }
        .padding(20)
        .frame(minWidth: 460, minHeight: 450)
        .alert(item: $failure) { failure in
            Alert(title: Text("Couldn’t export PDF"), message: Text(verbatim: failure.message), dismissButton: .default(Text("OK")))
        }
    }

    private var pagesSection: some View {
        VStack(spacing: 0) {
            if pages.urls.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text("Drop images here")
                        .font(.headline)
                    Text(PDFExporter.inputFormatNames)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(isDropTargeted ? Color.accentColor.opacity(0.12) : .clear)
                .contentShape(Rectangle())
                .dropDestination(for: URL.self) { files, _ in
                    insertImages(files, at: 0)
                } isTargeted: { isDropTargeted = $0 }
            } else {
                PageList(images: pages.urls, selection: $pages.selection, onInsert: { files, index in
                    insertImages(files, at: index)
                }, onMove: movePages)
                    .onDeleteCommand(perform: removeSelected)
            }
            Divider()
            HStack(spacing: 8) {
                Button { moveSelected(by: -1) } label: {
                    Label("Move Up", systemImage: "arrow.up")
                }
                .keyboardShortcut(.upArrow, modifiers: [.command, .option])
                .disabled(!canMove(by: -1))
                Button { moveSelected(by: 1) } label: {
                    Label("Move Down", systemImage: "arrow.down")
                }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
                .disabled(!canMove(by: 1))
                Spacer()
                Button(action: removeSelected) {
                    Label("Remove", systemImage: "minus")
                }
                .help("Remove the selected page without deleting the image file")
                .disabled(pages.selection == nil)
            }
            .padding(10)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private var qualitySection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("PDF image quality")
                    .font(.headline)
                Spacer()
                Text(jpegQuality, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
            }
            Slider(value: $jpegQuality, in: 0...1) {
                Text("PDF image quality")
            }
            .labelsHidden()
            .accessibilityValue(Text(jpegQuality, format: .percent.precision(.fractionLength(0))))
            .onChange(of: jpegQuality) { _ in exportState = .ready }
            HStack {
                Text("Smaller file")
                Spacer()
                Text("Higher quality")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var exportStatus: some View {
        switch exportState {
        case .ready:
            Text(pages.urls.count == 1 ? "1 page" : "\(pages.urls.count) pages")
                .foregroundStyle(.secondary)
        case .skipped(let count):
            Text(count == 1 ? "Skipped 1 unsupported item" : "Skipped \(count) unsupported items")
                .foregroundStyle(.secondary)
        case .exporting:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Exporting…")
            }
            .accessibilityElement(children: .combine)
        case .saved(let url):
            Label("Saved \(url.lastPathComponent)", systemImage: "checkmark.circle.fill")
                .lineLimit(1)
                .truncationMode(.middle)
                .help(url.path)
        }
    }

    private func addImages() {
        guard !isExporting, let window = NSApp.keyWindow else { return }
        let panel = NSOpenPanel()
        panel.title = "Add Images"
        panel.prompt = "Add Images"
        panel.allowedContentTypes = PDFExporter.inputTypes
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.beginSheetModal(for: window) { response in
            guard response == .OK else { return }
            insertImages(panel.urls, at: pages.urls.endIndex)
        }
    }

    @discardableResult
    private func insertImages(_ files: [URL], at index: Int) -> Bool {
        guard !isExporting, !files.isEmpty else { return false }
        let added = pages.insertFiles(files, at: index)
        exportState = added == files.count ? .ready : .skipped(files.count - added)
        return added > 0
    }

    private func canMove(by offset: Int) -> Bool {
        guard let selection = pages.selection, pages.urls.indices.contains(selection) else { return false }
        return pages.urls.indices.contains(selection + offset)
    }

    private func moveSelected(by offset: Int) {
        guard let selection = pages.selection, canMove(by: offset) else { return }
        movePages(IndexSet(integer: selection), to: selection + offset + (offset > 0 ? 1 : 0))
    }

    private func movePages(_ offsets: IndexSet, to destination: Int) {
        guard !isExporting else { return }
        pages.move(offsets, to: destination)
        exportState = .ready
    }

    private func removeSelected() {
        guard !isExporting else { return }
        pages.removeSelected()
        exportState = .ready
    }

    private func chooseDestination() {
        guard !pages.urls.isEmpty, !isExporting, let window = NSApp.keyWindow else { return }
        let panel = NSSavePanel()
        panel.title = "Export PDF"
        panel.prompt = "Export"
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "Images.pdf"
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let destination = panel.url else { return }
            export(to: destination)
        }
    }

    private func export(to destination: URL) {
        let input = pages.urls
        let quality = jpegQuality
        exportState = .exporting
        Task { @MainActor in
            do {
                try await Task.detached(priority: .userInitiated) {
                    try PDFExporter.write(images: input, to: destination, jpegQuality: quality)
                }.value
                exportState = .saved(destination)
            } catch {
                exportState = .ready
                failure = ExportFailure(message: error.localizedDescription)
            }
        }
    }
}
