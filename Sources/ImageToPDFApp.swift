import SwiftUI

@main
struct ImageToPDFApp: App {
    var body: some Scene {
        Window("Image to PDF", id: "image-to-pdf") {
            ContentView()
        }
        .defaultSize(width: 620, height: 610)
        .windowResizability(.contentMinSize)
    }
}
