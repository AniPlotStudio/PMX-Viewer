import AppKit
import SceneKit
// Generates the frames for the demo GIF used in the docs: changing angles, zooming, switching display modes, enabling the ground and dark background.
// Each step is rendered offscreen with PMX Viewer's own UI, with the active feature name shown above the button.
// See tools/make_demo.sh for usage
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let args = CommandLine.arguments
let url = URL(fileURLWithPath: args[1]); let out = args[2]
// View size in points; frames are rendered at 2x. Override with DEMO_SIZE=960x540 (gives 1920x1080 frames)
let sizeArg = (ProcessInfo.processInfo.environment["DEMO_SIZE"] ?? "480x640").split(separator: "x").compactMap { Double($0) }
let size = NSSize(width: sizeArg[0], height: sizeArg[1])
let win = NSWindow(contentRect: NSRect(origin: NSPoint(x: -4000, y: -4000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
win.isOpaque = false; win.backgroundColor = .clear
let v = PMXViewerView(frame: NSRect(origin: .zero, size: size))
win.contentView = v
try! v.load(url: url)
v.layoutSubtreeIfNeeded()
RunLoop.main.run(until: Date().addingTimeInterval(0.3))
var n = 0
func frame() {
    v.layoutSubtreeIfNeeded()
    let scene = v.renderImage(transparent: false)!
    let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
    v.sceneView.isHidden = true; v.cacheDisplay(in: v.bounds, to: rep); v.sceneView.isHidden = false
    // Compose into a fixed 2x bitmap so the output size does not depend on the screen scale
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                             bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    r.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    NSGraphicsContext.current?.imageInterpolation = .high
    scene.draw(in: v.bounds)
    rep.draw(in: v.bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
    try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: String(format: "%@/f%04d.png", out, n)))
    n += 1
}
let fps = 25
func hold(_ sec: Double) { for _ in 0..<Int(sec * Double(fps)) { frame() } }

// Camera move: the camera travels continuously through a series of key shots (Catmull-Rom curve with ease-in/out), without pausing
// Each shot: yaw (degrees), pitch (degrees), distance (relative to open), framing height (relative to model height, 0 = center)
struct Shot { var yaw: Float; var pitch: Float; var dist: Float; var lift: Float }
let shots = [
    Shot(yaw: 0, pitch: 0, dist: 1.0, lift: 0),
    Shot(yaw: -40, pitch: 6, dist: 0.9, lift: 0.04),
    Shot(yaw: -140, pitch: 14, dist: 0.95, lift: 0.06),
    Shot(yaw: -230, pitch: -4, dist: 0.85, lift: 0.0),
    Shot(yaw: -320, pitch: 4, dist: 0.6, lift: 0.18),
    Shot(yaw: -360, pitch: 2, dist: 0.36, lift: 0.36),   // push in to a face close-up
    Shot(yaw: -360, pitch: 0, dist: 1.0, lift: 0),
]
func catmull(_ p0: Float, _ p1: Float, _ p2: Float, _ p3: Float, _ t: Float) -> Float {
    let t2 = t * t, t3 = t2 * t
    return 0.5 * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
}
func cameraMove(_ seconds: Double) {
    let k = Int(seconds * Double(fps)); let segs = shots.count - 1
    let sv = v.sceneView, base = sv.homeTarget, h = sv.modelHeight, d0 = sv.homeDistance
    for i in 0...k {
        var u = Float(i) / Float(k); u = u * u * (3 - 2 * u)          // ease in/out over the whole move
        let x = u * Float(segs); let s = min(Int(x), segs - 1); let t = x - Float(s)
        func at(_ j: Int) -> Shot { shots[max(0, min(segs, j))] }
        func f(_ key: KeyPath<Shot, Float>) -> Float { catmull(at(s - 1)[keyPath: key], at(s)[keyPath: key], at(s + 1)[keyPath: key], at(s + 2)[keyPath: key], t) }
        let rad = Float.pi / 180
        sv.setCamera(yaw: f(\.yaw) * rad, pitch: f(\.pitch) * rad, distance: d0 * f(\.dist),
                     target: base + SIMD3(0, f(\.lift) * h, 0))
        frame()
    }
}

hold(0.6)
// 1. Camera move: orbit to the back, sweep past at a low angle, push in to a face close-up, then pull back to full body
cameraMove(9.0)
hold(0.4)
// 2. Display modes: clay → texture + wireframe → wireframe → back to texture
v.showHint(for: "mode")
for m: PMXSceneView.DisplayMode in [.clay, .texturedWire, .wireframe] { v.sceneView.displayMode = m; hold(0.9) }
v.sceneView.displayMode = .textured; v.showHint(for: nil); hold(0.3)
// 3. Ground grid + dark background, then a slow half turn to show the effect
v.showHint(for: "floor"); v.toggleFloor(); hold(0.8)
v.showHint(for: "bg"); v.toggleBackground(); hold(0.6)
v.showHint(for: nil)
do {
    let sv = v.sceneView, k = Int(2.4 * Double(fps))
    for i in 0...k {
        var u = Float(i) / Float(k); u = u * u * (3 - 2 * u)
        sv.setCamera(yaw: -Float.pi * 0.35 * sin(u * .pi), pitch: 0.12 * sin(u * .pi), distance: sv.homeDistance,
                     target: sv.homeTarget)
        frame()
    }
}
hold(0.6)
print("frames", n, "duration", Double(n) / Double(fps), "s")
