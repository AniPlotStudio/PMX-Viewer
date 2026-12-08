import AppKit
import SceneKit
import simd

/// Toolbar button: shows a caption above the button on hover (system tooltips do not appear in Quick Look, so we draw our own)
final class HoverButton: NSButton {
    var onHover: ((HoverButton, Bool) -> Void)?
    private var area: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let a = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(a)
        area = a
    }

    override func mouseEntered(with event: NSEvent) { onHover?(self, true) }
    override func mouseExited(with event: NSEvent) { onHover?(self, false) }
}

/// Full preview window UI: 3D view + top-left info + bottom toolbar
/// Shared by the Quick Look extension and the viewer app
final class PMXViewerView: NSView {
    let sceneView = PMXSceneView(frame: .zero, options: nil)
    private let infoPill = NSVisualEffectView()
    private let missingButton = NSButton(title: "", target: nil, action: nil)
    private let toast = NSTextField(labelWithString: "")
    private let hint = NSTextField(labelWithString: "")
    private let bar = NSVisualEffectView()
    private var buttons: [String: HoverButton] = [:]
    private var hintX: NSLayoutConstraint?
    /// Only one popover open at a time
    private var activePopover: NSPopover?
    private var floorNodes: [SCNNode] = []
    private(set) var model: PMXModel?
    private(set) var settings = PMXSettings.load()

    private(set) var darkBackground = false
    var floorVisible: Bool { !floorNodes.isEmpty }

    private static let lightBG = NSColor(white: 0.93, alpha: 1)
    private static let darkBG = NSColor(white: 0.17, alpha: 1)

    override init(frame: NSRect) {
        super.init(frame: frame)
        build()
        darkBackground = settings.darkBackground
        sceneView.settings = settings
        applyAppearance()
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Loading a model

    func load(url: URL) throws {
        let (scene, model) = try PMXLoader.makeScene(url: url)
        // Quick Look may reuse the same view for another file: close popovers and reload settings
        activePopover?.close()
        settings = PMXSettings.load()
        sceneView.settings = settings
        darkBackground = settings.darkBackground
        self.model = model
        // The default directional light casts no shadows, so no hard black self-shadowing appears
        scene.rootNode.childNodes.forEach { $0.light?.castsShadow = false }
        sceneView.present(scene)
        floorNodes = []
        if settings.showFloor { toggleFloor() }
        applyAppearance()
        // The top-left info only appears when textures are missing; vertex and face counts are not useful when viewing, so they are not shown
        infoPill.isHidden = model.missingTextures.isEmpty
        missingButton.title = String(format: L("summary.missing"), model.missingTextures.count)
        refreshButtons()
    }

    // MARK: UI

    private func build() {
        sceneView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(sceneView)
        sceneView.onStateChange = { [weak self] in self?.refreshButtons() }
        sceneView.onKey = { [weak self] key in self?.handleKey(key) ?? false }

        // Top-left info
        infoPill.material = .hudWindow
        infoPill.blendingMode = .withinWindow
        infoPill.state = .active
        infoPill.wantsLayer = true
        infoPill.layer?.cornerRadius = 7
        infoPill.translatesAutoresizingMaskIntoConstraints = false
        addSubview(infoPill)
        missingButton.bezelStyle = .inline
        missingButton.font = .systemFont(ofSize: 11, weight: .medium)
        missingButton.contentTintColor = .systemOrange
        missingButton.bezelColor = NSColor.systemOrange.withAlphaComponent(0.25)
        missingButton.target = self
        missingButton.action = #selector(showMissing(_:))
        infoPill.isHidden = true
        let infoStack = NSStackView(views: [missingButton])
        infoStack.spacing = 6
        infoStack.edgeInsets = NSEdgeInsets(top: 3, left: 8, bottom: 3, right: 8)
        infoStack.translatesAutoresizingMaskIntoConstraints = false
        infoPill.addSubview(infoStack)

        // Bottom toolbar: view | appearance | tools
        bar.material = .hudWindow
        bar.blendingMode = .withinWindow
        bar.state = .active
        bar.wantsLayer = true
        bar.layer?.cornerRadius = 10
        bar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bar)

        let groups: [[(String, String, Selector)]] = [
            [("view", "cube", #selector(showViewMenu(_:))),
             ("rotate", "rotate.3d", #selector(toggleRotate))],
            [("mode", "cube.transparent", #selector(showModeMenu(_:))),
             ("floor", "squareshape.split.3x3", #selector(toggleFloor)),
             ("bg", "moon", #selector(toggleBackground))],
            [("materials", "square.3.layers.3d", #selector(showMaterials(_:))),
             ("shot", "camera", #selector(copySnapshot)),
             ("settings", "gearshape", #selector(showSettings(_:))),
             ("help", "questionmark.circle", #selector(showHelp(_:)))],
        ]
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 6, bottom: 4, right: 6)
        stack.translatesAutoresizingMaskIntoConstraints = false
        for (gi, group) in groups.enumerated() {
            if gi > 0 {
                let sep = NSBox()
                sep.boxType = .separator
                sep.translatesAutoresizingMaskIntoConstraints = false
                sep.heightAnchor.constraint(equalToConstant: 16).isActive = true
                stack.addArrangedSubview(sep)
                stack.setCustomSpacing(6, after: stack.arrangedSubviews[stack.arrangedSubviews.count - 2])
                stack.setCustomSpacing(6, after: sep)
            }
            for (id, symbol, action) in group {
                let b = HoverButton(image: Self.symbol(symbol), target: self, action: action)
                b.isBordered = false
                b.setAccessibilityLabel(tipText(id))
                b.imageScaling = .scaleProportionallyUpOrDown
                b.widthAnchor.constraint(equalToConstant: 28).isActive = true
                b.heightAnchor.constraint(equalToConstant: 24).isActive = true
                b.identifier = NSUserInterfaceItemIdentifier(id)
                b.onHover = { [weak self] btn, inside in self?.hover(btn, inside) }
                buttons[id] = b
                stack.addArrangedSubview(b)
            }
        }
        bar.addSubview(stack)

        // Hover caption
        hint.font = .systemFont(ofSize: 11, weight: .medium)
        hint.textColor = .white
        hint.alignment = .center
        hint.wantsLayer = true
        hint.layer?.backgroundColor = NSColor(white: 0.1, alpha: 0.85).cgColor
        hint.layer?.cornerRadius = 6
        hint.isHidden = true
        hint.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hint)

        toast.font = .systemFont(ofSize: 12, weight: .medium)
        toast.textColor = .white
        toast.alignment = .center
        toast.wantsLayer = true
        toast.layer?.backgroundColor = NSColor(white: 0, alpha: 0.6).cgColor
        toast.layer?.cornerRadius = 8
        toast.alphaValue = 0
        toast.translatesAutoresizingMaskIntoConstraints = false
        addSubview(toast)

        let hx = hint.centerXAnchor.constraint(equalTo: leadingAnchor)
        hintX = hx
        NSLayoutConstraint.activate([
            sceneView.leadingAnchor.constraint(equalTo: leadingAnchor),
            sceneView.trailingAnchor.constraint(equalTo: trailingAnchor),
            sceneView.topAnchor.constraint(equalTo: topAnchor),
            sceneView.bottomAnchor.constraint(equalTo: bottomAnchor),
            infoPill.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            infoPill.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -10),
            infoPill.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            infoStack.leadingAnchor.constraint(equalTo: infoPill.leadingAnchor),
            infoStack.trailingAnchor.constraint(equalTo: infoPill.trailingAnchor),
            infoStack.topAnchor.constraint(equalTo: infoPill.topAnchor),
            infoStack.bottomAnchor.constraint(equalTo: infoPill.bottomAnchor),
            bar.centerXAnchor.constraint(equalTo: centerXAnchor),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            stack.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            stack.topAnchor.constraint(equalTo: bar.topAnchor),
            stack.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
            hx,
            hint.bottomAnchor.constraint(equalTo: bar.topAnchor, constant: -6),
            hint.heightAnchor.constraint(equalToConstant: 22),
            toast.centerXAnchor.constraint(equalTo: centerXAnchor),
            toast.bottomAnchor.constraint(equalTo: bar.topAnchor, constant: -36),
            toast.widthAnchor.constraint(greaterThanOrEqualToConstant: 140),
        ])
    }

    static func symbol(_ name: String) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
    }

    /// Hover caption text: the background button changes with the current state
    func tipText(_ id: String) -> String {
        switch id {
        case "bg": return L(darkBackground ? "tip.background.light" : "tip.background.dark")
        default: return L("tip.\(id)")
        }
    }

    /// Shows the caption for a button (used when recording demo GIFs to mark the active feature); nil hides it
    func showHint(for id: String?) {
        guard let id, let b = buttons[id] else { hint.isHidden = true; return }
        hover(b, true)
    }

    private func hover(_ button: HoverButton, _ inside: Bool) {
        guard inside, let id = button.identifier?.rawValue else { hint.isHidden = true; return }
        hint.stringValue = "  \(tipText(id))  "
        let center = button.convert(NSPoint(x: button.bounds.midX, y: 0), to: self).x
        let half = hint.intrinsicContentSize.width / 2 + 4
        hintX?.constant = min(max(center, half), bounds.width - half)
        hint.isHidden = false
    }

    /// UI colors follow the scene background brightness, not the system appearance
    private func applyAppearance() {
        let ap = NSAppearance(named: darkBackground ? .darkAqua : .aqua)
        appearance = ap
        sceneView.darkBackground = darkBackground
        sceneView.scene?.background.contents = darkBackground ? Self.darkBG : Self.lightBG
        floorNodes.forEach { updateFloorLook($0) }
        buttons["bg"]?.image = Self.symbol(darkBackground ? "sun.max" : "moon")
        refreshButtons()
    }

    private func refreshButtons() {
        func mark(_ id: String, _ on: Bool) {
            buttons[id]?.contentTintColor = on ? .controlAccentColor : .labelColor
        }
        for id in buttons.keys { mark(id, false) }
        mark("rotate", sceneView.autoRotate)
        mark("mode", sceneView.displayMode != .textured)
        mark("floor", floorVisible)
        mark("materials", !sceneView.hiddenMaterials.isEmpty)
    }

    private func flash(_ text: String) {
        toast.stringValue = "  \(text)  "
        toast.alphaValue = 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.4
                self?.toast.animator().alphaValue = 0
            }
        }
    }

    /// Keys received by the view that it does not handle itself
    private func handleKey(_ key: String) -> Bool {
        switch key {
        case "g": toggleFloor()
        case "b": toggleBackground()
        default: return false
        }
        return true
    }

    // MARK: Views and display modes

    @objc private func showViewMenu(_ sender: NSButton) {
        let menu = NSMenu()
        let reset = NSMenuItem(title: L("view.reset"), action: #selector(resetView), keyEquivalent: "f")
        reset.keyEquivalentModifierMask = []
        reset.target = self
        menu.addItem(reset)
        menu.addItem(.separator())
        let presets: [(String, PMXSceneView.Preset, String)] = [
            ("view.front", .front, "1"), ("view.back", .back, "2"), ("view.right", .right, "3"),
            ("view.left", .left, "4"), ("view.top", .top, "7"),
        ]
        for (key, preset, shortcut) in presets {
            let item = NSMenuItem(title: L(key), action: #selector(pickPreset(_:)), keyEquivalent: shortcut)
            item.keyEquivalentModifierMask = []
            item.target = self
            item.representedObject = preset
            menu.addItem(item)
        }
        popUp(menu, from: sender)
    }

    private func popUp(_ menu: NSMenu, from sender: NSButton) {
        hint.isHidden = true
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }

    @objc private func pickPreset(_ item: NSMenuItem) {
        if let p = item.representedObject as? PMXSceneView.Preset { sceneView.setPreset(p) }
    }

    @objc private func resetView() { sceneView.reset() }
    @objc private func toggleRotate() { sceneView.autoRotate.toggle() }

    @objc private func showModeMenu(_ sender: NSButton) {
        let menu = NSMenu()
        for mode in PMXSceneView.DisplayMode.allCases {
            let item = NSMenuItem(title: L(mode.titleKey), action: #selector(pickMode(_:)), keyEquivalent: "")
            item.target = self
            item.tag = mode.rawValue
            item.state = mode == sceneView.displayMode ? .on : .off
            menu.addItem(item)
        }
        popUp(menu, from: sender)
    }

    @objc private func pickMode(_ item: NSMenuItem) {
        if let m = PMXSceneView.DisplayMode(rawValue: item.tag) { sceneView.displayMode = m }
    }

    // MARK: Background and ground

    @objc func toggleBackground() {
        darkBackground.toggle()
        applyAppearance()
        if let id = buttons.first(where: { $0.value.isMouseInside })?.key, !hint.isHidden {
            hint.stringValue = "  \(tipText(id))  "
        }
    }

    /// Ground: a faint grid under the feet (fading outward) plus a soft contact shadow directly below; no light-cast shadows
    @objc func toggleFloor() {
        guard let scene = sceneView.scene, let b = sceneView.modelBounds else { return }
        if floorVisible {
            floorNodes.forEach { $0.removeFromParentNode() }
            floorNodes = []
        } else {
            let r = sceneView.modelRadius
            let y = b.min.y
            let grid = SCNNode(geometry: SCNPlane(width: CGFloat(r * 6), height: CGFloat(r * 6)))
            grid.name = "floorGrid"
            grid.eulerAngles.x = -.pi / 2
            grid.simdPosition = SIMD3((b.min.x + b.max.x) / 2, y - r * 0.002, (b.min.z + b.max.z) / 2)
            let foot = max(b.max.x - b.min.x, b.max.z - b.min.z) * 0.75 + r * 0.15
            let shadow = SCNNode(geometry: SCNPlane(width: CGFloat(foot), height: CGFloat(foot)))
            shadow.name = "floorShadow"
            shadow.eulerAngles.x = -.pi / 2
            shadow.simdPosition = SIMD3(grid.simdPosition.x, y - r * 0.001, grid.simdPosition.z)
            for n in [grid, shadow] {
                let m = n.geometry!.firstMaterial!
                m.lightingModel = .constant
                m.isDoubleSided = true
                m.writesToDepthBuffer = false
                m.blendMode = .alpha
                n.renderingOrder = -10
                updateFloorLook(n)
                scene.rootNode.addChildNode(n)
            }
            floorNodes = [grid, shadow]
        }
        refreshButtons()
    }

    private func updateFloorLook(_ node: SCNNode) {
        let m = node.geometry?.firstMaterial
        if node.name == "floorGrid" {
            m?.diffuse.contents = Self.gridImage(dark: darkBackground)
        } else {
            m?.diffuse.contents = Self.shadowImage(strength: darkBackground ? 0.55 : 0.3)
        }
    }

    /// Grid texture: thin lines that fade outward
    static func gridImage(dark: Bool) -> CGImage? {
        let size = 1024, cells = 24
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let line = dark ? CGColor(gray: 1, alpha: 0.13) : CGColor(gray: 0, alpha: 0.16)
        ctx.setStrokeColor(line)
        ctx.setLineWidth(1.5)
        for i in 0...cells {
            let p = CGFloat(i) / CGFloat(cells) * CGFloat(size)
            ctx.move(to: CGPoint(x: p, y: 0)); ctx.addLine(to: CGPoint(x: p, y: CGFloat(size)))
            ctx.move(to: CGPoint(x: 0, y: p)); ctx.addLine(to: CGPoint(x: CGFloat(size), y: p))
        }
        ctx.strokePath()
        // use a radial gradient as a mask so the grid fades outward
        guard let lines = ctx.makeImage(),
              let out = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let mask = radialMask(size: size, inner: 0.15, outer: 0.5) else { return nil }
        out.clip(to: CGRect(x: 0, y: 0, width: size, height: size), mask: mask)
        out.draw(lines, in: CGRect(x: 0, y: 0, width: size, height: size))
        return out.makeImage()
    }

    /// Contact shadow texture: dark in the center, transparent at the edge
    static func shadowImage(strength: CGFloat) -> CGImage? {
        let size = 256
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [CGColor(gray: 0, alpha: strength), CGColor(gray: 0, alpha: strength * 0.4),
                                          CGColor(gray: 0, alpha: 0)] as CFArray,
                                 locations: [0, 0.45, 1]) else { return nil }
        let c = CGPoint(x: size / 2, y: size / 2)
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: CGFloat(size) / 2, options: [])
        return ctx.makeImage()
    }

    /// Grayscale mask: fully visible inside inner, fading to 0 at outer (ratios relative to the side length)
    private static func radialMask(size: Int, inner: CGFloat, outer: CGFloat) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(),
                                 colors: [CGColor(gray: 1, alpha: 1), CGColor(gray: 0, alpha: 1)] as CFArray,
                                 locations: [0, 1]) else { return nil }
        let c = CGPoint(x: size / 2, y: size / 2)
        ctx.drawRadialGradient(g, startCenter: c, startRadius: inner * CGFloat(size),
                               endCenter: c, endRadius: outer * CGFloat(size),
                               options: [.drawsBeforeStartLocation])
        return ctx.makeImage()
    }

    // MARK: Materials panel

    @objc private func showMaterials(_ sender: NSButton) {
        hint.isHidden = true
        let names = sceneView.materialNames
        guard !names.isEmpty else { return }
        let rows = NSStackView()
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 4
        let title = NSTextField(labelWithString: model?.displayName ?? "")
        title.font = .systemFont(ofSize: 12, weight: .semibold)
        title.lineBreakMode = .byTruncatingTail
        let showAll = NSButton(title: L("materials.showAll"), target: self, action: #selector(showAllMaterials))
        let hideAll = NSButton(title: L("materials.hideAll"), target: self, action: #selector(hideAllMaterials))
        [showAll, hideAll].forEach { $0.controlSize = .small; $0.bezelStyle = .rounded }
        let top = NSStackView(views: [showAll, hideAll])
        rows.addArrangedSubview(title)
        rows.addArrangedSubview(top)
        for (i, name) in names.enumerated() {
            let check = NSButton(checkboxWithTitle: name, target: self, action: #selector(toggleMaterial(_:)))
            check.tag = i
            check.state = sceneView.hiddenMaterials.contains(i) ? .off : .on
            check.font = .systemFont(ofSize: 12)
            let solo = NSButton(title: L("materials.solo"), target: self, action: #selector(soloMaterial(_:)))
            solo.tag = i
            solo.controlSize = .mini
            solo.bezelStyle = .inline
            solo.toolTip = L("materials.solo.tip")
            rows.addArrangedSubview(NSStackView(views: [check, solo]))
        }
        rows.translatesAutoresizingMaskIntoConstraints = false
        let doc = FlippedView()
        doc.translatesAutoresizingMaskIntoConstraints = false
        doc.addSubview(rows)
        NSLayoutConstraint.activate([
            rows.leadingAnchor.constraint(equalTo: doc.leadingAnchor, constant: 12),
            rows.trailingAnchor.constraint(equalTo: doc.trailingAnchor, constant: -12),
            rows.topAnchor.constraint(equalTo: doc.topAnchor, constant: 10),
            rows.bottomAnchor.constraint(equalTo: doc.bottomAnchor, constant: -10),
        ])
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.documentView = doc
        doc.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor).isActive = true
        let height = min(CGFloat(names.count) * 24 + 70, 420)
        let vc = NSViewController()
        vc.view = scroll
        vc.preferredContentSize = NSSize(width: 280, height: height)
        present(vc, from: sender, edge: .maxY)
    }

    private func present(_ vc: NSViewController, from sender: NSView, edge: NSRectEdge) {
        activePopover?.close()
        let pop = NSPopover()
        pop.contentViewController = vc
        pop.behavior = .transient
        pop.show(relativeTo: sender.bounds, of: sender, preferredEdge: edge)
        activePopover = pop
    }

    private func reloadMaterialChecks() {
        guard let doc = (activePopover?.contentViewController?.view as? NSScrollView)?.documentView else { return }
        func walk(_ v: NSView) {
            if let b = v as? NSButton, b.action == #selector(toggleMaterial(_:)) {
                b.state = sceneView.hiddenMaterials.contains(b.tag) ? .off : .on
            }
            v.subviews.forEach(walk)
        }
        walk(doc)
        refreshButtons()
    }

    @objc private func toggleMaterial(_ sender: NSButton) {
        sceneView.setMaterial(sender.tag, visible: sender.state == .on)
        refreshButtons()
    }

    @objc private func soloMaterial(_ sender: NSButton) {
        sceneView.setHiddenMaterials(Set(sceneView.materialNames.indices).subtracting([sender.tag]))
        reloadMaterialChecks()
    }

    @objc private func showAllMaterials() { sceneView.showAllMaterials(); reloadMaterialChecks() }

    @objc private func hideAllMaterials() {
        sceneView.setHiddenMaterials(Set(sceneView.materialNames.indices))
        reloadMaterialChecks()
    }

    // MARK: Screenshot

    /// Copies the current view to the clipboard; ⌥-click copies with a transparent background
    @objc func copySnapshot() {
        let transparent = NSEvent.modifierFlags.contains(.option)
        guard let image = renderImage(transparent: transparent) else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([image])
        flash(L(transparent ? "toast.copiedTransparent" : "toast.copied"))
    }

    /// Renders offscreen from the current view at 2x resolution
    func renderImage(transparent: Bool) -> NSImage? {
        guard let scene = sceneView.scene else { return nil }
        // Render on a copy of the scene: the displayed scene is untouched, so there is no flicker during auto-rotate
        let copy = SCNScene()
        copy.background.contents = transparent ? NSColor.clear : scene.background.contents
        for child in scene.rootNode.childNodes {
            if transparent, child.name == "floorGrid" || child.name == "floorShadow" { continue }
            copy.rootNode.addChildNode(child.clone())
        }
        let renderer = SCNRenderer(device: sceneView.device ?? MTLCreateSystemDefaultDevice(), options: nil)
        renderer.scene = copy
        renderer.pointOfView = copy.rootNode.childNode(withName: "viewerCamera", recursively: true)
        let size = CGSize(width: max(bounds.width, 1) * 2, height: max(bounds.height, 1) * 2)
        return renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
    }

    // MARK: Missing textures, settings, help

    @objc private func showMissing(_ sender: NSButton) {
        guard let missing = model?.missingTextures, !missing.isEmpty else { return }
        showTextPopover(L("summary.missingList") + "\n" + missing.joined(separator: "\n"), from: sender, edge: .minY)
    }

    @objc private func showHelp(_ sender: NSButton) {
        showTextPopover(L("help.text"), from: sender, edge: .maxY)
    }

    private func showTextPopover(_ text: String, from sender: NSView, edge: NSRectEdge) {
        hint.isHidden = true
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 12)
        label.isSelectable = true
        show(content: label, width: 300, from: sender, edge: edge)
    }

    private func show(content: NSView, width: CGFloat, from sender: NSView, edge: NSRectEdge) {
        content.translatesAutoresizingMaskIntoConstraints = false
        let vc = NSViewController()
        vc.view = NSView()
        vc.view.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: vc.view.leadingAnchor, constant: 14),
            content.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor, constant: -14),
            content.topAnchor.constraint(equalTo: vc.view.topAnchor, constant: 12),
            content.bottomAnchor.constraint(equalTo: vc.view.bottomAnchor, constant: -12),
            content.widthAnchor.constraint(equalToConstant: width),
        ])
        present(vc, from: sender, edge: edge)
    }

    private static let settingKeys: [(String, WritableKeyPath<PMXSettings, Bool>)] = [
        ("settings.invertWheel", \.invertWheelZoom),
        ("settings.trackpadPans", \.trackpadScrollPans),
        ("settings.invertOrbit", \.invertOrbit),
        ("settings.darkBackground", \.darkBackground),
        ("settings.showFloor", \.showFloor),
    ]

    @objc private func showSettings(_ sender: NSButton) {
        let rows = NSStackView()
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 8
        let title = NSTextField(labelWithString: L("settings.title"))
        title.font = .systemFont(ofSize: 12, weight: .semibold)
        rows.addArrangedSubview(title)
        for (i, (key, path)) in Self.settingKeys.enumerated() {
            if i == 3 {
                let sub = NSTextField(labelWithString: L("settings.onOpen"))
                sub.font = .systemFont(ofSize: 11)
                sub.textColor = .secondaryLabelColor
                rows.addArrangedSubview(sub)
            }
            let c = NSButton(checkboxWithTitle: L(key), target: self, action: #selector(changeSetting(_:)))
            c.tag = i
            c.state = settings[keyPath: path] ? .on : .off
            c.font = .systemFont(ofSize: 12)
            rows.addArrangedSubview(c)
        }
        hint.isHidden = true
        show(content: rows, width: 280, from: sender, edge: .maxY)
    }

    @objc private func changeSetting(_ sender: NSButton) {
        let path = Self.settingKeys[sender.tag].1
        settings[keyPath: path] = sender.state == .on
        settings.save()
        sceneView.settings = settings
    }
}

private extension NSButton {
    var isMouseInside: Bool {
        guard let w = window else { return false }
        return bounds.contains(convert(w.mouseLocationOutsideOfEventStream, from: nil))
    }
}

/// Scroll list laid out top to bottom
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
