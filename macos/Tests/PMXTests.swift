import XCTest
import SceneKit
import simd

/// Builds a minimal PMX 2.0 file: one triangle, one material
private func makePMX(textures: [String] = [], textureIndex: Int8 = -1, alpha: Float = 1,
                     nameJa: String = "テスト", nameEn: String = "Test",
                     faces: [UInt8] = [0, 1, 2], vertexCountOverride: Int32? = nil) -> Data {
    var d = Data()
    func u8(_ v: UInt8) { d.append(v) }
    func i32(_ v: Int32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
    func f32(_ v: Float) { withUnsafeBytes(of: v.bitPattern.littleEndian) { d.append(contentsOf: $0) } }
    func text(_ s: String) { let b = s.data(using: .utf16LittleEndian)!; i32(Int32(b.count)); d.append(b) }
    d.append(contentsOf: Array("PMX ".utf8)); f32(2.0)
    u8(8); [0, 0, 1, 1, 1, 1, 1, 1].forEach { u8($0) }   // UTF-16, all indices are 1 byte
    text(nameJa); text(nameEn); text(""); text("")
    let verts: [SIMD3<Float>] = [[0, 0, 1], [1, 0, 1], [0, 2, 1]]
    i32(vertexCountOverride ?? Int32(verts.count))
    for v in verts {
        f32(v.x); f32(v.y); f32(v.z)          // position
        f32(0); f32(0); f32(-1)               // normal
        f32(0); f32(0)                        // UV
        u8(0); u8(0)                          // BDEF1 + bone 0
        f32(1)                                // edge scale
    }
    i32(Int32(faces.count)); faces.forEach(u8)
    i32(Int32(textures.count)); textures.forEach(text)
    i32(1)
    text("材質"); text("mat")
    f32(1); f32(0.5); f32(0.5); f32(alpha)   // diffuse
    for _ in 0..<7 { f32(0) }                 // specular color, specular strength, ambient color
    u8(1)                                     // double-sided
    for _ in 0..<5 { f32(0) }                 // edge color, edge size
    u8(UInt8(bitPattern: textureIndex)); u8(UInt8(bitPattern: -1)); u8(0)
    u8(1); u8(0)                              // shared toon
    text("")
    i32(3)
    return d
}

private func write(_ data: Data, name: String = "model.pmx") throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent(name)
    try data.write(to: url)
    return url
}

/// Builds a PMX 2.0 file of axis-aligned quads facing the camera, one material per quad, in the given order.
/// z follows PMX (left-handed): a smaller z is closer to a camera looking from the front.
/// `spurZ` adds a small triangle at that depth, placed behind the test camera so it is never seen; it only moves the
/// material's bounds toward the camera.
private struct Quad { var z: Float; var texture: String; var spurZ: Float? = nil }
private func makeLayeredPMX(_ quads: [Quad]) -> Data {
    var d = Data()
    func u8(_ v: UInt8) { d.append(v) }
    func i32(_ v: Int32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
    func f32(_ v: Float) { withUnsafeBytes(of: v.bitPattern.littleEndian) { d.append(contentsOf: $0) } }
    func text(_ s: String) { let b = s.data(using: .utf16LittleEndian)!; i32(Int32(b.count)); d.append(b) }
    var verts: [SIMD3<Float>] = [], faces: [[UInt8]] = []
    for q in quads {
        let b = UInt8(verts.count)
        verts += [[-1, -1, q.z], [1, -1, q.z], [1, 1, q.z], [-1, 1, q.z]]
        var f: [UInt8] = [b, b + 1, b + 2, b, b + 2, b + 3]
        if let z = q.spurZ {
            verts += [[0, 0, z], [1, 0, z], [0, 1, z]]
            f += [b + 4, b + 5, b + 6]
        }
        faces.append(f)
    }
    d.append(contentsOf: Array("PMX ".utf8)); f32(2.0)
    u8(8); [0, 0, 1, 1, 1, 1, 1, 1].forEach { u8($0) }
    text("layers"); text("layers"); text(""); text("")
    i32(Int32(verts.count))
    for v in verts {
        f32(v.x); f32(v.y); f32(v.z); f32(0); f32(0); f32(-1); f32((v.x + 1) / 2); f32((1 - v.y) / 2)
        u8(0); u8(0); f32(1)
    }
    i32(Int32(faces.joined().count)); faces.joined().forEach(u8)
    i32(Int32(quads.count)); quads.forEach { text($0.texture) }
    i32(Int32(quads.count))
    for (i, f) in faces.enumerated() {
        text("m\(i)"); text("m\(i)")
        f32(1); f32(1); f32(1); f32(1)
        for _ in 0..<4 { f32(0) }
        f32(0.4); f32(0.4); f32(0.4)          // ambient, so ambient + diffuse × 0.6 = 1
        u8(1)
        for _ in 0..<5 { f32(0) }
        u8(UInt8(i)); u8(UInt8(bitPattern: -1)); u8(0)
        u8(1); u8(0)
        text("")
        i32(Int32(f.count))
    }
    return d
}

/// Solid-color RGBA PNG
private func writePNG(_ dir: URL, _ name: String, r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) throws {
    let ctx = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: r, green: g, blue: b, alpha: a)); ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
    try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
        .write(to: dir.appendingPathComponent(name))
}

/// Renders the model from the front on black and returns the center pixel (0...255)
private func renderCenter(_ quads: [Quad], textures: (URL) throws -> Void) throws -> (r: Int, g: Int, b: Int) {
    let url = try write(makeLayeredPMX(quads))
    try textures(url.deletingLastPathComponent())
    let (scene, _) = try PMXLoader.makeScene(url: url)
    scene.background.contents = NSColor.black
    let cam = SCNNode(); cam.camera = SCNCamera(); cam.position = SCNVector3(0, 0, 6)
    scene.rootNode.addChildNode(cam)
    let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
    renderer.scene = scene; renderer.pointOfView = cam
    let image = renderer.snapshot(atTime: 0, with: CGSize(width: 32, height: 32), antialiasingMode: .none)
    let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
    let c = rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2)!.usingColorSpace(.deviceRGB)!
    return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
}

final class DrawOrderTests: XCTestCase {
    func testPartsFollowPMXMaterialOrder() throws {
        let (scene, _) = try PMXLoader.makeScene(url: try write(makeLayeredPMX([Quad(z: 1, texture: "a.png"), Quad(z: 0, texture: "b.png"), Quad(z: -1, texture: "c.png")])))
        let parts = try XCTUnwrap(scene.pmxModelNode?.pmxParts)
        XCTAssertEqual(parts.map(\.renderingOrder), [0, 1, 2])
        XCTAssertEqual(parts.map { $0.geometry?.firstMaterial?.name }, ["m0", "m1", "m2"])
    }

    /// Layered clothes: an opaque inner layer, then a see-through outer layer in front of it. MMD blends the outer one over
    /// the inner one; drawing the outer layer first would hide the inner one through the depth buffer.
    /// The inner layer's bounds reach further toward the camera than the outer layer's (like a robe lining that wraps
    /// around the body), which is what made SceneKit's own sorting draw the outer layer first.
    func testSeeThroughOuterLayerShowsInnerLayer() throws {
        let c = try renderCenter([Quad(z: 1, texture: "inner.png", spurZ: -9), Quad(z: -1, texture: "outer.png")]) { dir in
            try writePNG(dir, "inner.png", r: 1, g: 0, b: 0, a: 1)
            try writePNG(dir, "outer.png", r: 0, g: 0, b: 1, a: 0.5)
        }
        XCTAssertGreaterThan(c.r, 50, "the inner red layer must show through the half-transparent outer layer, got \(c)")
        XCTAssertGreaterThan(c.b, 50, "the outer blue layer must be blended on top, got \(c)")
    }

    /// The empty (fully transparent) part of a texture drawn first must not block layers drawn later behind it
    func testFullyTransparentPixelsDoNotBlockLaterLayers() throws {
        let c = try renderCenter([Quad(z: -1, texture: "empty.png"), Quad(z: 1, texture: "behind.png", spurZ: -9)]) { dir in
            try writePNG(dir, "empty.png", r: 0, g: 0, b: 0, a: 0)
            try writePNG(dir, "behind.png", r: 1, g: 0, b: 0, a: 1)
        }
        XCTAssertGreaterThan(c.r, 150, "the red layer behind an empty texture area must be visible, got \(c)")
    }
}

final class LoaderTests: XCTestCase {
    func testParsesTriangleAndFlipsZ() throws {
        let m = try PMXLoader.load(url: try write(makePMX()))
        XCTAssertEqual(m.name, "テスト")
        XCTAssertEqual(m.nameEn, "Test")
        XCTAssertEqual(m.positions.count, 3)
        XCTAssertEqual(m.positions[0].z, -1)          // left-handed to right-handed, z negated
        XCTAssertEqual(m.normals[0].z, 1)
        XCTAssertEqual(m.indices, [0, 2, 1])          // winding reversed
        XCTAssertEqual(m.materials.count, 1)
        XCTAssertTrue(m.materials[0].doubleSided)
    }

    func testRejectsNonPMX() {
        XCTAssertThrowsError(try PMXLoader.load(url: try write(Data("hello world".utf8)))) {
            XCTAssertEqual($0 as? PMXError, .notPMX)
        }
    }

    func testRejectsTruncatedFile() throws {
        let full = makePMX()
        XCTAssertThrowsError(try PMXLoader.load(url: try write(full.prefix(full.count - 10)))) {
            XCTAssertEqual($0 as? PMXError, .truncated)
        }
    }

    func testRejectsNegativeAndHugeCounts() throws {
        for bad: Int32 in [-5, Int32.max] {
            XCTAssertThrowsError(try PMXLoader.load(url: try write(makePMX(vertexCountOverride: bad)))) {
                XCTAssertEqual($0 as? PMXError, .invalid, "vertex count \(bad) should be rejected as a corrupt file")
            }
        }
    }

    func testRejectsIndexOutOfRange() throws {
        XCTAssertThrowsError(try PMXLoader.load(url: try write(makePMX(faces: [0, 1, 9])))) {
            XCTAssertEqual($0 as? PMXError, .invalid)
        }
    }

    func testTexturePathMayGoUpTwoLevelsButNotMore() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let deep = root.appendingPathComponent("a/b/c")
        try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
        let ctx = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
        try png.write(to: root.appendingPathComponent("a/shared.png"))
        try png.write(to: root.appendingPathComponent("secret.png"))
        XCTAssertNotNil(PMXLoader.loadImage("..\\..\\shared.png", base: deep))
        XCTAssertNil(PMXLoader.loadImage("../../../secret.png", base: deep), "more than two levels up must not be read")
    }

    func testMissingTextureIsReported() throws {
        let url = try write(makePMX(textures: ["tex\\body.png"], textureIndex: 0))
        let (_, model) = try PMXLoader.makeScene(url: url)
        XCTAssertEqual(model.missingTextures, ["tex\\body.png"])
    }

    func testTextureFoundWithBackslashAndDifferentCase() throws {
        let url = try write(makePMX(textures: ["Tex\\BODY.png"], textureIndex: 0))
        let dir = url.deletingLastPathComponent().appendingPathComponent("tex")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let ctx = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
        try rep.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent("body.png"))
        let (_, model) = try PMXLoader.makeScene(url: url)
        XCTAssertTrue(model.missingTextures.isEmpty)
    }

    func testUntexturedMaterialUsesDiffuseColor() throws {
        let (scene, _) = try PMXLoader.makeScene(url: try write(makePMX()))
        let color = try XCTUnwrap(scene.pmxModelNode?.pmxMaterials.first?.diffuse.contents as? NSColor)
        // ambient 0 + diffuse (1, 0.5, 0.5) × light 0.6
        XCTAssertEqual(color.redComponent, 0.6, accuracy: 0.01)
        XCTAssertEqual(color.greenComponent, 0.3, accuracy: 0.01, "a material without a texture must use the diffuse color from the PMX, not white")
    }

    func testToonShaderIsApplied() throws {
        let (scene, _) = try PMXLoader.makeScene(url: try write(makePMX()))
        let m = try XCTUnwrap(scene.pmxModelNode?.pmxMaterials.first)
        XCTAssertEqual(m.lightingModel, .constant)
        XCTAssertNotNil(m.shaderModifiers?[.fragment])
        XCTAssertNotNil(m.value(forKey: "pmxToon"))
    }

    func testHiddenMaterialSkipped() throws {
        let (scene, _) = try PMXLoader.makeScene(url: try write(makePMX(alpha: 0)))
        XCTAssertEqual(scene.pmxModelNode?.pmxParts.count, 0)
    }

}

final class CameraTests: XCTestCase {
    private func makeView() throws -> PMXSceneView {
        let v = PMXSceneView(frame: NSRect(x: 0, y: 0, width: 600, height: 800), options: nil)
        let (scene, _) = try PMXLoader.makeScene(url: try write(makePMX()))
        v.present(scene)
        return v
    }

    func testZoomClampsAndKeepsPointUnderCursor() throws {
        let v = try makeView()
        let p = CGPoint(x: 120, y: 650)
        let before = v.worldPoint(at: p)
        v.zoom(0.5, at: p)
        let after = v.worldPoint(at: p)
        XCTAssertLessThan(simd_distance(before, after), 1e-4, "when zooming toward the cursor, the point under the cursor must stay put")
        for _ in 0..<200 { v.zoom(0.5) }
        let minDistance = v.distance
        v.zoom(0.5)
        XCTAssertEqual(v.distance, minDistance, "zooming in has a lower limit")
        XCTAssertGreaterThan(minDistance, 0)
    }

    func testPanMovesTargetInScreenPlane() throws {
        let v = try makeView()
        let t0 = v.target
        v.pan(dx: 100, dy: 0)
        XCTAssertLessThan(v.target.x, t0.x, "dragging right moves the camera target left, so the model follows the hand to the right")
        XCTAssertEqual(v.target.y, t0.y, accuracy: 1e-5)
    }

    func testPresetsAndInvertedOrbit() throws {
        let v = try makeView()
        v.setPreset(.back, animated: false)
        XCTAssertEqual(abs(v.yaw), .pi, accuracy: 1e-5)
        v.setPreset(.front, animated: false)
        var y0 = v.yaw
        v.orbit(dx: 10, dy: 0)
        let normal = v.yaw - y0
        v.settings.invertOrbit = true
        y0 = v.yaw
        v.orbit(dx: 10, dy: 0)
        XCTAssertEqual(v.yaw - y0, -normal, accuracy: 1e-5)
        XCTAssertNotEqual(normal, 0)
    }

    func testPitchIsClamped() throws {
        let v = try makeView()
        v.orbit(dx: 0, dy: 10_000)
        XCTAssertLessThan(abs(v.pitch), 1.56)
    }

    func testDisplayModesKeepMaterialCountAndRestore() throws {
        let v = try makeView()
        let original = v.scene!.pmxModelNode!.pmxMaterials
        for mode in PMXSceneView.DisplayMode.allCases {
            v.displayMode = mode
            XCTAssertEqual(v.scene!.pmxModelNode!.pmxMaterials.count, original.count)
        }
        v.displayMode = .textured
        XCTAssertTrue(v.scene!.pmxModelNode!.pmxMaterials[0] === original[0], "switching back to Texture must restore the original materials")
    }

    func testHiddenMaterialSurvivesModeChange() throws {
        let v = try makeView()
        v.setMaterial(0, visible: false)
        v.displayMode = .clay
        XCTAssertTrue(v.scene!.pmxModelNode!.pmxMaterials[0].colorBufferWriteMask.isEmpty)
        v.showAllMaterials()
        XCTAssertFalse(v.scene!.pmxModelNode!.pmxMaterials[0].colorBufferWriteMask.isEmpty)
    }
}

final class SettingsAndLocalizationTests: XCTestCase {
    func testSettingsRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        var s = PMXSettings()
        s.invertWheelZoom = true
        s.showFloor = true
        s.save(to: url)
        XCTAssertEqual(PMXSettings.load(from: url), s)
        XCTAssertEqual(PMXSettings.load(from: url.appendingPathExtension("none")), PMXSettings())
    }

    /// All four languages must have identical keys, and format placeholders must match
    func testAllLanguagesHaveSameKeys() throws {
        let bundle = Bundle(for: Self.self)
        var keySets: [String: [String: String]] = [:]
        for lang in ["zh-Hans", "en", "ja", "ko"] {
            let path = try XCTUnwrap(bundle.path(forResource: "Localizable", ofType: "strings", inDirectory: nil,
                                                 forLocalization: lang), lang)
            keySets[lang] = try XCTUnwrap(NSDictionary(contentsOfFile: path) as? [String: String])
        }
        let base = keySets["zh-Hans"]!
        for (lang, dict) in keySets {
            XCTAssertEqual(Set(dict.keys), Set(base.keys), "\(lang) keys differ from the base language")
            for (k, v) in dict where k != "count.tenThousand" {
                let count = { (s: String) in s.components(separatedBy: "%").count }
                XCTAssertEqual(count(v), count(base[k]!), "\(lang) \(k): wrong number of placeholders")
            }
        }
    }

    func testToolbarSymbolsExist() {
        for name in ["cube", "rotate.3d", "cube.transparent", "squareshape.split.3x3", "moon", "sun.max",
                     "square.3.layers.3d", "camera", "gearshape", "questionmark.circle"] {
            XCTAssertNotNil(NSImage(systemSymbolName: name, accessibilityDescription: nil), name)
        }
    }

    func testFloorImagesRender() {
        XCTAssertNotNil(PMXViewerView.gridImage(dark: false))
        XCTAssertNotNil(PMXViewerView.shadowImage(strength: 0.3))
    }
}
