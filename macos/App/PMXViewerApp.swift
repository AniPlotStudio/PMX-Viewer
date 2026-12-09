import SwiftUI
import SceneKit
import UniformTypeIdentifiers

extension UTType {
    static let pmx = UTType(importedAs: "jp.vpvp.mmd.pmx")
}

/// Read-only document: the actual loading happens in the view by file path, because textures are looked up next to the model
struct PMXDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pmx] }
    init(configuration: ReadConfiguration) throws {}
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { throw CocoaError(.featureUnsupported) }
}

@main
struct PMXViewerApp: App {
    var body: some Scene {
        DocumentGroup(viewing: PMXDocument.self) { file in
            ModelView(url: file.fileURL)
                .frame(minWidth: 400, minHeight: 520)
        }
        .defaultSize(width: 640, height: 820)   // portrait, same as the Space-bar preview
    }
}

/// The app and Quick Look share the same UI
struct ModelView: NSViewRepresentable {
    let url: URL?

    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        let viewer = PMXViewerView(frame: .zero)
        viewer.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(viewer)
        NSLayoutConstraint.activate([
            viewer.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            viewer.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            viewer.topAnchor.constraint(equalTo: container.topAnchor),
            viewer.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        if let url {
            do { try viewer.load(url: url) } catch {
                let label = NSTextField(labelWithString: String(format: L("error.open"), error.localizedDescription))
                label.textColor = .secondaryLabelColor
                label.translatesAutoresizingMaskIntoConstraints = false
                container.addSubview(label)
                NSLayoutConstraint.activate([
                    label.centerXAnchor.constraint(equalTo: container.centerXAnchor),
                    label.centerYAnchor.constraint(equalTo: container.centerYAnchor),
                ])
            }
        }
        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
