import Cocoa
import Quartz

/// Finder Space-bar preview: a 3D model you can rotate, zoom and pan
final class PreviewViewController: NSViewController, QLPreviewingController {
    private let viewer = PMXViewerView(frame: NSRect(x: 0, y: 0, width: 640, height: 820))

    override func loadView() {
        view = viewer
        preferredContentSize = NSSize(width: 640, height: 820)
    }

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        // UI work must happen on the main thread
        let work = { [viewer] in
            do {
                try viewer.load(url: url)
                handler(nil)
            } catch {
                handler(error)
            }
        }
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }
}
