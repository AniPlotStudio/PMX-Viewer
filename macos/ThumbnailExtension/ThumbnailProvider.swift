import QuickLookThumbnailing
import SceneKit
import Metal

/// Finder icon thumbnail: renders the full front view of the model offscreen
final class ThumbnailProvider: QLThumbnailProvider {
    override func provideThumbnail(for request: QLFileThumbnailRequest,
                                   _ handler: @escaping (QLThumbnailReply?, Error?) -> Void) {
        do {
            let (scene, _) = try PMXLoader.makeScene(url: request.fileURL)
            scene.background.contents = NSColor.clear
            let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
            renderer.scene = scene
            renderer.pointOfView = scene.pmxCamera
            let size = request.maximumSize
            let pixels = CGSize(width: size.width * request.scale, height: size.height * request.scale)
            let image = renderer.snapshot(atTime: 0, with: pixels, antialiasingMode: .multisampling4X)
            handler(QLThumbnailReply(contextSize: size, currentContextDrawing: {
                image.draw(in: CGRect(origin: .zero, size: size))
                return true
            }), nil)
        } catch {
            handler(nil, error)
        }
    }
}
