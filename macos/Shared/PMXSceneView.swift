import AppKit
import SceneKit
import simd

/// 3D view with built-in camera controls: rotate, zoom (toward cursor), pan, view presets, auto-rotate
///
/// Mouse: left-drag rotates; wheel zooms; right/middle/⇧+left-drag pans; ⌥+left-drag up/down zooms; double-click resets
/// Trackpad: two-finger swipe zooms; pinch zooms; ⇧+two-finger swipe pans
/// Keyboard: F/0 reset, 1 front, 2 back, 3 right, 4 left, 7 top, arrow keys rotate, +/- zoom, R auto-rotate, W cycle display mode, G ground, B background
final class PMXSceneView: SCNView {
    enum Preset { case front, back, left, right, top }

    /// Display mode
    enum DisplayMode: Int, CaseIterable {
        case textured, unlit, clay, texturedWire, wireframe, normals
        var titleKey: String {
            ["mode.textured", "mode.unlit", "mode.clay", "mode.texturedWire",
             "mode.wireframe", "mode.normals"][rawValue]
        }
    }

    var settings = PMXSettings()

    /// Keys not handled here are passed to the outer layer (ground G, background B)
    var onKey: ((String) -> Bool)?

    /// Notifies the outer layer to refresh buttons when state changes (auto-rotate, wireframe, etc.)
    var onStateChange: (() -> Void)?

    private let cameraNode = SCNNode()
    private(set) var target = SIMD3<Float>(0, 0, 0)
    private(set) var yaw: Float = 0     // 0 = camera directly in front of the model (+z)
    private(set) var pitch: Float = 0
    private(set) var distance: Float = 1
    private var radius: Float = 1       // model size; sets the zoom and pan step
    private var home = (target: SIMD3<Float>(0, 0, 0), distance: Float(1))
    private var timer: Timer?
    private var transition: Timer?

    private let fov: Float = 30

    var autoRotate = false {
        didSet {
            timer?.invalidate(); timer = nil
            if autoRotate {
                let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
                    guard let self else { return }
                    self.yaw = (self.yaw + 0.008).truncatingRemainder(dividingBy: 2 * .pi)
                    self.updateCamera()
                }
                RunLoop.main.add(t, forMode: .common)
                timer = t
            }
            onStateChange?()
        }
    }

    var displayMode: DisplayMode = .textured {
        didSet { applyMaterials(); onStateChange?() }
    }

    /// Indices of materials hidden by the user (they stay hidden after switching display mode)
    private(set) var hiddenMaterials = Set<Int>()
    private var originalMaterials: [SCNMaterial] = []
    private var overlayNode: SCNNode?

    var materialNames: [String] { originalMaterials.enumerated().map { $0.element.name ?? "#\($0.offset)" } }

    func setMaterial(_ index: Int, visible: Bool) {
        if visible { hiddenMaterials.remove(index) } else { hiddenMaterials.insert(index) }
        applyMaterials()
    }

    func showAllMaterials() { setHiddenMaterials([]) }

    /// Sets all hidden materials at once, rebuilding only once
    func setHiddenMaterials(_ hidden: Set<Int>) {
        hiddenMaterials = hidden
        applyMaterials()
    }

    /// Whether the background is dark: pure wireframe picks its line color from this
    var darkBackground = false {
        didSet { if oldValue != darkBackground, displayMode == .wireframe || displayMode == .texturedWire { applyMaterials() } }
    }

    /// Stops auto-rotate and view transitions (when switching files or closing the window)
    func stopAnimations() {
        if autoRotate { autoRotate = false }
        transition?.invalidate(); transition = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stopAnimations() } else { window?.makeFirstResponder(self) }
    }

    override init(frame: NSRect, options: [String: Any]? = nil) {
        super.init(frame: frame, options: options)
        allowsCameraControl = false
        antialiasingMode = .multisampling4X
        cameraNode.camera = SCNCamera()
        cameraNode.camera!.fieldOfView = CGFloat(fov)
        cameraNode.name = "viewerCamera"
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit { timer?.invalidate(); transition?.invalidate() }

    /// Loads the scene and frames the model
    func present(_ scene: SCNScene) {
        stopAnimations()
        cameraNode.removeFromParentNode()
        scene.rootNode.addChildNode(cameraNode)
        self.scene = scene
        pointOfView = cameraNode

        let node = scene.pmxModelNode ?? scene.rootNode
        originalMaterials = node.pmxMaterials
        hiddenMaterials.removeAll()
        overlayNode = nil
        applyMaterials()
        let (minV, maxV) = node.boundingBox
        let lo = SIMD3<Float>(minV), hi = SIMD3<Float>(maxV)
        radius = max(simd_length(hi - lo) / 2, 0.001)
        home.target = (lo + hi) / 2
        // Compute the distance needed for height and width separately and take the larger; the field of view is vertical, so the horizontal one is scaled by the aspect ratio
        let aspect = bounds.height > 1 ? Float(bounds.width / bounds.height) : 640 / 820
        let tanV = tan(fov / 2 * .pi / 180)
        let needH = max(hi.y - lo.y, 0.001) / 2 / tanV
        let needW = max(hi.x - lo.x, hi.z - lo.z, 0.001) / 2 / (tanV * aspect)
        home.distance = max(needH, needW) * 1.2 + (hi.z - lo.z) / 2
        setPreset(.front, animated: false)
    }

    /// Model bounding box, used to place the ground
    var modelBounds: (min: SIMD3<Float>, max: SIMD3<Float>)? {
        guard let node = scene?.pmxModelNode else { return nil }
        let (a, b) = node.boundingBox
        return (SIMD3<Float>(a), SIMD3<Float>(b))
    }

    var modelRadius: Float { radius }

    func reset() { setPreset(.front) }

    // MARK: Display modes

    /// Builds a stand-in for each material per display mode; the original materials are untouched and restored when switching back to Texture
    private func applyMaterials() {
        guard let node = scene?.pmxModelNode else { return }
        overlayNode?.removeFromParentNode(); overlayNode = nil
        func variant(_ m: SCNMaterial) -> SCNMaterial {
            switch displayMode {
            case .textured, .texturedWire:
                return m
            case .unlit:
                // drop toon shading, keep only the texture color
                let c = m.copy() as! SCNMaterial
                c.shaderModifiers = nil
                c.lightingModel = .constant
                return c
            case .clay:
                let c = SCNMaterial()
                c.lightingModel = .blinn
                c.diffuse.contents = NSColor(white: 0.78, alpha: 1)
                c.specular.contents = NSColor(white: 0.15, alpha: 1)
                c.isDoubleSided = m.isDoubleSided
                return c
            case .wireframe:
                let c = SCNMaterial()
                c.fillMode = .lines
                c.lightingModel = .constant
                c.diffuse.contents = darkBackground ? NSColor(white: 0.85, alpha: 1) : NSColor(white: 0.2, alpha: 1)
                c.isDoubleSided = true
                return c
            case .normals:
                let c = SCNMaterial()
                c.isDoubleSided = m.isDoubleSided
                c.lightingModel = .constant
                c.shaderModifiers = [.fragment: "_output.color = float4(_surface.normal * 0.5 + 0.5, 1.0);"]
                return c
            }
        }
        node.pmxMaterials = originalMaterials.enumerated().map { i, m in
            let v = variant(m)
            if v !== m { PMXLoader.setLayer(v, i) }   // stand-ins keep the layer order of the originals
            if hiddenMaterials.contains(i) {
                let h = (v === m ? m.copy() as! SCNMaterial : v)
                h.colorBufferWriteMask = []
                h.writesToDepthBuffer = false
                return h
            }
            return v
        }
        if displayMode == .texturedWire {
            let o = SCNNode()
            for (i, part) in node.pmxParts.enumerated() {
                guard let copy = part.geometry?.copy() as? SCNGeometry else { continue }
                let w = SCNMaterial()
                w.fillMode = .lines
                w.lightingModel = .constant
                w.diffuse.contents = darkBackground ? NSColor(white: 1, alpha: 0.5) : NSColor(white: 0, alpha: 0.55)
                w.shaderModifiers = [.geometry: "#pragma arguments\nfloat pmxOffset;\n#pragma body\n_geometry.position.xyz += _geometry.normal * pmxOffset;"]
                w.setValue(NSNumber(value: radius * 0.002), forKey: "pmxOffset")
                w.blendMode = .alpha
                w.isDoubleSided = true
                if hiddenMaterials.contains(i) { w.colorBufferWriteMask = [] }
                copy.materials = [w]
                let wire = SCNNode(geometry: copy)
                wire.renderingOrder = 1_000_000 + i   // after every model part
                o.addChildNode(wire)
            }
            node.addChildNode(o)
            overlayNode = o
        }
    }

    func setPreset(_ p: Preset, animated: Bool = true) {
        var y: Float = 0, pt: Float = 0
        switch p {
        case .front: break
        case .back: y = .pi
        case .left: y = .pi / 2        // the model's own left side is +x
        case .right: y = -.pi / 2
        case .top: pt = 1.5
        }
        // rotate the shortest way, not a full extra turn
        let twoPi = 2 * Float.pi
        y += (yaw / twoPi).rounded() * twoPi
        if y - yaw > .pi { y -= twoPi } else if yaw - y > .pi { y += twoPi }
        let to = (target: home.target, distance: home.distance, yaw: y, pitch: pt)
        guard animated else {
            (target, distance, yaw, pitch) = (to.target, to.distance, to.yaw, to.pitch)
            updateCamera()
            return
        }
        // Interpolate manually instead of SCNTransaction, so dragging always reads the real camera position
        let from = (target: target, distance: distance, yaw: yaw, pitch: pitch)
        let start = Date()
        transition?.invalidate()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            let k = Float(min(Date().timeIntervalSince(start) / 0.3, 1))
            let e = k * k * (3 - 2 * k)
            self.target = from.target + (to.target - from.target) * e
            self.distance = from.distance + (to.distance - from.distance) * e
            self.yaw = from.yaw + (to.yaw - from.yaw) * e
            self.pitch = from.pitch + (to.pitch - from.pitch) * e
            self.updateCamera()
            if k >= 1 { timer.invalidate(); self.transition = nil }
        }
        RunLoop.main.add(t, forMode: .common)
        transition = t
    }

    /// Framing center and distance at open (the baseline when recording demo camera moves)
    var homeTarget: SIMD3<Float> { home.target }
    var homeDistance: Float { home.distance }
    var modelHeight: Float { (modelBounds.map { $0.max.y - $0.min.y }) ?? 1 }

    /// Places the camera directly (for recording demo camera moves)
    func setCamera(yaw: Float, pitch: Float, distance: Float, target: SIMD3<Float>) {
        stopTransition()
        self.yaw = yaw
        self.pitch = min(max(pitch, -1.55), 1.55)
        self.distance = min(max(distance, radius * 0.02), radius * 60)
        self.target = target
        updateCamera()
    }

    private func updateCamera() {
        let dir = SIMD3<Float>(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
        cameraNode.simdPosition = target + dir * distance
        cameraNode.simdLook(at: target, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, -1))
        cameraNode.camera!.zNear = Double(max(distance * 0.01, radius * 0.0005))
        cameraNode.camera!.zFar = Double(distance + radius * 40)
    }

    // MARK: Basic operations

    private func stopTransition() { transition?.invalidate(); transition = nil }

    func orbit(dx: Float, dy: Float) {
        stopTransition()
        let sign: Float = settings.invertOrbit ? -1 : 1
        let (dx, dy) = (dx * sign, dy * sign)
        yaw -= dx * 0.008
        pitch = min(max(pitch + dy * 0.008, -1.55), 1.55)
        updateCamera()
    }

    /// Camera right and up vectors, computed from the current angles and unaffected by transition animations
    private var basis: (right: SIMD3<Float>, up: SIMD3<Float>) {
        let back = SIMD3<Float>(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
        let right = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), back))
        return (right, simd_cross(back, right))
    }

    /// World position of a view point at the depth of the target point
    func worldPoint(at p: CGPoint) -> SIMD3<Float> {
        let w = Float(max(bounds.width, 1)), h = Float(max(bounds.height, 1))
        let halfH = distance * tan(fov / 2 * .pi / 180)          // field of view is vertical
        let nx = Float(p.x) / w * 2 - 1, ny = Float(p.y) / h * 2 - 1
        let (right, up) = basis
        return target + right * (nx * halfH * w / h) + up * (ny * halfH)
    }

    /// Pans by screen pixels so the model follows the hand
    func pan(dx: Float, dy: Float) {
        stopTransition()
        let perPixel = 2 * distance * tan(fov / 2 * .pi / 180) / Float(max(bounds.height, 1))
        let (right, up) = basis
        target += (-right * dx + up * dy) * perPixel
        updateCamera()
    }

    /// factor < 1 zooms in; if a cursor position is given, zooms toward it
    func zoom(_ factor: Float, at point: CGPoint? = nil) {
        stopTransition()
        let newDistance = min(max(distance * factor, radius * 0.02), radius * 60)
        let f = newDistance / distance
        if let point {
            let under = worldPoint(at: point)
            target = under + (target - under) * f
        }
        distance = newDistance
        updateCamera()
    }

    // MARK: Mouse and trackpad

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if event.clickCount == 2 { reset() }
    }

    override func mouseDragged(with event: NSEvent) {
        if autoRotate { autoRotate = false }
        let dx = Float(event.deltaX), dy = Float(event.deltaY)
        let flags = event.modifierFlags
        if flags.contains(.shift) || flags.contains(.command) {
            pan(dx: dx, dy: dy)
        } else if flags.contains(.option) {
            zoom(exp(dy * 0.01))
        } else {
            orbit(dx: dx, dy: dy)
        }
    }

    override func rightMouseDown(with event: NSEvent) {}
    override func rightMouseDragged(with event: NSEvent) { pan(dx: Float(event.deltaX), dy: Float(event.deltaY)) }
    override func otherMouseDragged(with event: NSEvent) { pan(dx: Float(event.deltaX), dy: Float(event.deltaY)) }

    override func scrollWheel(with event: NSEvent) {
        var dx = Float(event.scrollingDeltaX), dy = Float(event.scrollingDeltaY)
        let trackpad = event.hasPreciseScrollingDeltas
        if !trackpad { dx *= 8; dy *= 8 }   // a mouse wheel notch is only about 1
        // Pan when ⇧ is held or "two-finger swipe pans" is set (with ⇧, the system turns vertical wheel scrolling into horizontal)
        if event.modifierFlags.contains(.shift) || (trackpad && settings.trackpadScrollPans) {
            pan(dx: -dx, dy: -dy)
            return
        }
        guard dy != 0 else { return }
        if settings.invertWheelZoom { dy = -dy }
        zoom(exp(-dy * 0.01), at: convert(event.locationInWindow, from: nil))
    }

    override func magnify(with event: NSEvent) {
        zoom(1 / (1 + Float(event.magnification)), at: convert(event.locationInWindow, from: nil))
    }

    // MARK: Keyboard

    override func keyDown(with event: NSEvent) {
        switch event.specialKey {
        case .leftArrow?: orbit(dx: -15, dy: 0); return
        case .rightArrow?: orbit(dx: 15, dy: 0); return
        case .upArrow?: orbit(dx: 0, dy: -15); return
        case .downArrow?: orbit(dx: 0, dy: 15); return
        default: break
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "f", "0": reset()
        case "1": setPreset(.front)
        case "2": setPreset(.back)
        case "3": setPreset(.right)
        case "4": setPreset(.left)
        case "7": setPreset(.top)
        case "=", "+": zoom(0.85)
        case "-", "_": zoom(1 / 0.85)
        case "r": autoRotate.toggle()
        case "w":
            let all = DisplayMode.allCases
            displayMode = all[(displayMode.rawValue + 1) % all.count]
        case let k? where onKey?(k) == true: break
        default: super.keyDown(with: event)
        }
    }
}
