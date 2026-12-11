import Foundation
import SceneKit
import ImageIO

/// Reads the mesh, materials and textures of a PMX 2.0/2.1 model and builds a static SceneKit scene (no bones or physics).
enum PMXError: Error, LocalizedError {
    case notPMX
    case truncated
    case invalid
    var errorDescription: String? {
        switch self {
        case .notPMX: return L("error.notPMX")
        case .truncated: return L("error.truncated")
        case .invalid: return L("error.invalid")
        }
    }
}

struct PMXModel {
    struct Material {
        var name: String
        var diffuse: SIMD4<Float>
        var doubleSided: Bool
        var textureIndex: Int
        var indexCount: Int
        var ambient = SIMD3<Float>(0.5, 0.5, 0.5)
        /// Sphere map (highlights for hair, metal): 0 none, 1 multiply, 2 add
        var sphereIndex = -1
        var sphereMode = 0
        /// Toon shading map: shared toon01–10 (sharedToon 0–9), or the model's own texture (toonIndex)
        var sharedToon = -1
        var toonIndex = -1
    }
    var name: String
    var nameEn = ""
    var positions: [SIMD3<Float>] = []
    var normals: [SIMD3<Float>] = []
    var uvs: [SIMD2<Float>] = []
    var indices: [UInt32] = []
    var textures: [String] = []
    var materials: [Material] = []
    /// Textures referenced by materials but not found on disk
    var missingTextures: [String] = []
}

private struct Reader {
    let data: Data
    var offset = 0
    var utf16 = true

    init(_ data: Data) { self.data = data }

    mutating func bytes(_ n: Int) throws -> Data {
        guard n >= 0, offset + n <= data.count else { throw PMXError.truncated }
        defer { offset += n }
        return data.subdata(in: data.startIndex + offset ..< data.startIndex + offset + n)
    }
    mutating func skip(_ n: Int) throws {
        guard n >= 0, offset + n <= data.count else { throw PMXError.truncated }
        offset += n
    }
    var remaining: Int { data.count - offset }

    /// Reads a count; a negative value, or one larger than the remaining bytes allow (at least minSize bytes per item), marks the file as corrupt. Guards against malicious files exhausting memory
    mutating func count(minSize: Int) throws -> Int {
        let n = Int(try i32())
        guard n >= 0, n <= remaining / max(minSize, 1) else { throw PMXError.invalid }
        return n
    }
    mutating func u8() throws -> UInt8 { try bytes(1).first! }
    mutating func i32() throws -> Int32 {
        let d = try bytes(4)
        return d.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
    }
    mutating func f32() throws -> Float {
        let d = try bytes(4)
        return d.withUnsafeBytes { $0.loadUnaligned(as: Float.self) }
    }
    mutating func vec2() throws -> SIMD2<Float> { SIMD2(try f32(), try f32()) }
    mutating func vec3() throws -> SIMD3<Float> { SIMD3(try f32(), try f32(), try f32()) }
    mutating func vec4() throws -> SIMD4<Float> { SIMD4(try f32(), try f32(), try f32(), try f32()) }
    mutating func text() throws -> String {
        let n = Int(try i32())
        let d = try bytes(n)
        return String(data: d, encoding: utf16 ? .utf16LittleEndian : .utf8) ?? ""
    }
    /// Vertex index: unsigned for 1 and 2 bytes, signed for 4 bytes
    mutating func vertexIndex(_ size: Int) throws -> UInt32 {
        switch size {
        case 1: return UInt32(try u8())
        case 2: let d = try bytes(2); return UInt32(d.withUnsafeBytes { $0.loadUnaligned(as: UInt16.self) })
        default: return UInt32(bitPattern: try i32())
        }
    }
    /// Other indices: signed, -1 means none
    mutating func signedIndex(_ size: Int) throws -> Int {
        switch size {
        case 1: return Int(Int8(bitPattern: try u8()))
        case 2: let d = try bytes(2); return Int(d.withUnsafeBytes { $0.loadUnaligned(as: Int16.self) })
        default: return Int(try i32())
        }
    }
}

enum PMXLoader {
    static func load(url: URL) throws -> PMXModel {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        var r = Reader(data)
        guard try r.bytes(4) == Data("PMX ".utf8) else { throw PMXError.notPMX }
        _ = try r.f32()                      // version 2.0 / 2.1
        let globalsCount = Int(try r.u8())
        var g = [Int](repeating: 0, count: max(globalsCount, 8))
        for i in 0..<globalsCount { g[i] = Int(try r.u8()) }
        r.utf16 = g[0] == 0
        let additionalVec4 = g[1], vSize = g[2], tSize = g[3], boneSize = g[5]
        guard [1, 2, 4].contains(vSize), [1, 2, 4].contains(tSize), [1, 2, 4].contains(boneSize),
              (0...4).contains(additionalVec4) else { throw PMXError.invalid }

        var model = PMXModel(name: try r.text())
        model.nameEn = try r.text()
        _ = try r.text(); _ = try r.text()

        // Vertices
        let vertexCount = try r.count(minSize: 32 + 1 + boneSize + 4)
        model.positions.reserveCapacity(vertexCount)
        model.normals.reserveCapacity(vertexCount)
        model.uvs.reserveCapacity(vertexCount)
        for _ in 0..<vertexCount {
            let p = try r.vec3(), n = try r.vec3(), uv = try r.vec2()
            // MMD is left-handed, SceneKit is right-handed: flip z
            model.positions.append(SIMD3(p.x, p.y, -p.z))
            model.normals.append(SIMD3(n.x, n.y, -n.z))
            model.uvs.append(uv)
            try r.skip(16 * additionalVec4)
            switch try r.u8() {                // weight type
            case 0: try r.skip(boneSize)                              // BDEF1
            case 1: try r.skip(boneSize * 2 + 4)                      // BDEF2
            case 2, 4: try r.skip(boneSize * 4 + 16)                  // BDEF4 / QDEF
            case 3: try r.skip(boneSize * 2 + 4 + 36)                 // SDEF
            default: throw PMXError.truncated
            }
            try r.skip(4)                      // edge scale
        }

        // Faces: one triangle per 3 indices; reverse the winding after flipping z
        let indexCount = try r.count(minSize: vSize)
        model.indices.reserveCapacity(indexCount)
        var tri = [UInt32](repeating: 0, count: 3)
        for i in 0..<indexCount {
            tri[i % 3] = try r.vertexIndex(vSize)
            guard Int(tri[i % 3]) < vertexCount else { throw PMXError.invalid }
            if i % 3 == 2 { model.indices.append(contentsOf: [tri[0], tri[2], tri[1]]) }
        }

        // Texture paths
        let textureCount = try r.count(minSize: 4)
        for _ in 0..<textureCount { model.textures.append(try r.text()) }

        // Materials
        let materialCount = try r.count(minSize: 8 + 16 + 28 + 1 + 20 + tSize * 2 + 2 + 4 + 4)
        for _ in 0..<materialCount {
            let name = try r.text(); _ = try r.text()
            let diffuse = try r.vec4()
            try r.skip(12 + 4)                 // specular color, specular strength
            let ambient = try r.vec3()
            let flags = try r.u8()
            try r.skip(16 + 4)                 // edge color, edge size
            let tex = try r.signedIndex(tSize)
            let sphere = try r.signedIndex(tSize)
            let sphereMode = Int(try r.u8())
            var shared = -1, toon = -1
            if try r.u8() == 0 { toon = try r.signedIndex(tSize) } else { shared = Int(try r.u8()) }
            _ = try r.text()                   // memo
            let count = Int(try r.i32())
            guard count >= 0 else { throw PMXError.invalid }
            var mat = PMXModel.Material(name: name, diffuse: diffuse, doubleSided: flags & 1 != 0,
                                        textureIndex: tex, indexCount: count)
            mat.ambient = ambient
            mat.sphereIndex = sphere; mat.sphereMode = sphereMode
            mat.sharedToon = shared; mat.toonIndex = toon
            model.materials.append(mat)
        }
        return model
    }

    /// Loads a texture; paths in PMX use backslashes and their case may not match the disk
    static func loadImage(_ relative: String, base: URL) -> CGImage? {
        let parts = relative.replacingOccurrences(of: "\\", with: "/").split(separator: "/").map(String.init)
            .filter { $0 != "." }
        // Some models keep textures in a shared parent folder: look up at most two levels, no further
        guard parts.filter({ $0 == ".." }).count <= 2 else { return nil }
        var url = base
        for part in parts {
            if part == ".." { url = url.deletingLastPathComponent(); continue }
            let direct = url.appendingPathComponent(part)
            if FileManager.default.fileExists(atPath: direct.path) { url = direct; continue }
            let match = (try? FileManager.default.contentsOfDirectory(atPath: url.path))?
                .first { $0.lowercased() == part.lowercased() }
            guard let m = match else { return nil }
            url = url.appendingPathComponent(m)
        }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    /// MMD's shared toon images cannot be redistributed, so draw a close substitute: bright on top, fading softly into a slightly cool shadow color
    static let sharedToonImage: CGImage? = {
        let h = 64
        guard let ctx = CGContext(data: nil, width: 4, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        for y in 0..<h {
            let t = Double(y) / Double(h - 1)                      // 0 = lit side, 1 = shadow side
            let k = max(0, min(1, (t - 0.42) / 0.16))              // soft transition at the light/shadow boundary
            let s = k * k * (3 - 2 * k)
            let (r, g, b) = (1 - s * 0.20, 1 - s * 0.22, 1 - s * 0.16)
            ctx.setFillColor(CGColor(red: r, green: g, blue: b, alpha: 1))
            ctx.fill(CGRect(x: 0, y: h - 1 - y, width: 4, height: 1))   // CG origin is bottom-left; flip so row 0 is at the top
        }
        return ctx.makeImage()
    }()

    static let whiteImage: CGImage? = {
        let ctx = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        ctx?.setFillColor(CGColor(gray: 1, alpha: 1)); ctx?.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        return ctx?.makeImage()
    }()

    /// The light is fixed to the camera's upper left front, so the model is front-lit from any angle; shading is sampled from the toon map, then the sphere highlight is added
    static let toonShader = """
    #pragma arguments
    texture2d<float> pmxToon;
    texture2d<float> pmxSphere;
    float pmxSphereMode;
    float3 pmxFactor;
    #pragma body
    constexpr sampler pmxS(filter::linear, address::clamp_to_edge);
    float3 pmxN = normalize(_surface.normal);
    float pmxL = dot(pmxN, normalize(float3(-0.3, 0.45, 0.85)));
    float3 pmxTone = pmxToon.sample(pmxS, float2(0.5, saturate(0.5 - pmxL * 0.5))).rgb;
    // Add a very light extra shading layer so hard-edged props and blocks still show their facets
    float pmxSoft = mix(0.80, 1.04, saturate(pmxL * 0.5 + 0.5));
    float3 pmxC = _output.color.rgb * pmxFactor * pmxTone * pmxSoft;
    float pmxSa = 1.0;
    if (pmxSphereMode > 0.5) {
        // Sphere alpha also scales the output, like MMD's default shader (Color.a *= sphere.a);
        // this keeps glossy overlay layers such as Miku NT's sleeve sheen see-through
        float4 pmxSp4 = pmxSphere.sample(pmxS, float2(pmxN.x * 0.5 + 0.5, 0.5 - pmxN.y * 0.5));
        pmxSa = pmxSp4.a;
        float3 pmxSp = pmxSp4.rgb;
        pmxC = pmxSphereMode < 1.5 ? pmxC * pmxSp : pmxC + pmxSp;
    }
    _output.color.rgb = pmxC;
    _output.color *= pmxSa;
    // Like MMD's alpha test: fully transparent pixels draw nothing and leave the depth buffer alone,
    // so the empty parts of a cloth texture never hide the layers behind them
    if (_output.color.a < 0.004) { discard_fragment(); }
    """

    /// Overlay layers (sheer or black stockings, tattoos, blush) often reuse the skin's exact positions. MMD draws
    /// materials in order with a less-or-equal depth test, so a later layer wins the tie and shows. SceneKit keeps the
    /// first one, so each material is pulled toward the camera by a tiny, order-based fraction of its view distance:
    /// the picture does not move (the projection is unchanged), only ties now resolve the MMD way.
    static func setLayer(_ mat: SCNMaterial, _ index: Int) {
        var mods = mat.shaderModifiers ?? [:]
        mods[.geometry] = """
        #pragma arguments
        float pmxLayer;
        #pragma body
        float4 pmxV = scn_node.modelViewTransform * _geometry.position;
        pmxV.xyz *= 1.0 - pmxLayer;
        _geometry.position = scn_node.inverseModelViewTransform * pmxV;
        """
        mat.shaderModifiers = mods
        mat.setValue(NSNumber(value: min(Float(index) * 1e-5, 1e-3)), forKey: "pmxLayer")
    }

    static func applyToon(to mat: SCNMaterial, factor: SIMD3<Float>, toon: CGImage?, sphere: CGImage?, sphereMode: Int) {
        mat.lightingModel = .constant
        mat.shaderModifiers = [.fragment: toonShader]
        mat.setValue(SCNMaterialProperty(contents: toon ?? whiteImage as Any), forKey: "pmxToon")
        mat.setValue(SCNMaterialProperty(contents: sphere ?? whiteImage as Any), forKey: "pmxSphere")
        mat.setValue(NSNumber(value: Float(sphereMode)), forKey: "pmxSphereMode")
        mat.setValue(NSValue(scnVector3: SCNVector3(factor.x, factor.y, factor.z)), forKey: "pmxFactor")
    }

    static func makeScene(url: URL) throws -> (scene: SCNScene, model: PMXModel) {
        var model = try load(url: url)
        let base = url.deletingLastPathComponent()
        var imageCache: [Int: CGImage?] = [:]

        let vertexSource = SCNGeometrySource(vertices: model.positions.map { SCNVector3($0.x, $0.y, $0.z) })
        let normalSource = SCNGeometrySource(normals: model.normals.map { SCNVector3($0.x, $0.y, $0.z) })
        let uvSource = SCNGeometrySource(textureCoordinates: model.uvs.map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) })

        var elements: [SCNGeometryElement] = []
        var materials: [SCNMaterial] = []
        var start = 0
        // Frame only what is drawn: stray vertices no visible face uses would otherwise shrink the model to a dot
        var lo = SIMD3<Float>(repeating: .greatestFiniteMagnitude), hi = -lo
        for m in model.materials {
            let end = min(start + m.indexCount, model.indices.count)
            defer { start = end }
            if m.diffuse.w < 0.01 || end <= start { continue }   // hidden by default
            elements.append(SCNGeometryElement(indices: Array(model.indices[start..<end]), primitiveType: .triangles))
            for i in model.indices[start..<end] where Int(i) < model.positions.count {
                lo = simd_min(lo, model.positions[Int(i)]); hi = simd_max(hi, model.positions[Int(i)])
            }

            let mat = SCNMaterial()
            mat.name = m.name
            mat.isDoubleSided = m.doubleSided
            func texture(_ index: Int, reportMissing: Bool) -> CGImage? {
                guard index >= 0, index < model.textures.count else { return nil }
                if imageCache[index] == nil { imageCache[index] = loadImage(model.textures[index], base: base) }
                if reportMissing, imageCache[index] == .some(nil), !model.missingTextures.contains(model.textures[index]) {
                    model.missingTextures.append(model.textures[index])
                }
                return imageCache[index] ?? nil
            }
            // MMD-like formula: color = texture × (ambient + diffuse × light) × toon shading (+/×) sphere
            let lit = simd_clamp(m.ambient + SIMD3(m.diffuse.x, m.diffuse.y, m.diffuse.z) * 0.6,
                                 SIMD3<Float>(repeating: 0), SIMD3<Float>(repeating: 1))
            var factor = lit
            if let img = texture(m.textureIndex, reportMissing: true) {
                mat.diffuse.contents = img
                let alpha = img.alphaInfo
                if alpha != .none && alpha != .noneSkipFirst && alpha != .noneSkipLast {
                    mat.transparencyMode = .aOne
                    mat.blendMode = .alpha
                }
            } else {
                // SCNMaterial diffuse defaults to white; without a texture, set the computed color directly
                mat.diffuse.contents = NSColor(red: CGFloat(lit.x), green: CGFloat(lit.y), blue: CGFloat(lit.z), alpha: 1)
                factor = SIMD3(repeating: 1)
            }
            if m.diffuse.w < 0.99 { mat.transparency = CGFloat(m.diffuse.w) }
            mat.diffuse.wrapS = .repeat; mat.diffuse.wrapT = .repeat
            // Use the default shading when no toon map is specified or found, otherwise solid-color parts blur into a shapeless blob
            let toon = texture(m.toonIndex, reportMissing: false) ?? sharedToonImage
            let sphere = m.sphereMode > 0 ? texture(m.sphereIndex, reportMissing: false) : nil
            applyToon(to: mat, factor: factor, toon: toon, sphere: sphere, sphereMode: sphere == nil ? 0 : m.sphereMode)
            setLayer(mat, materials.count)
            materials.append(mat)
        }

        // MMD draws materials strictly in file order, and layered clothes rely on it: inner layers first, see-through
        // outer layers blended on top. SceneKit does not keep the element order of a single geometry once materials
        // are blended, so an outer layer could be drawn first and hide the inner one through the depth buffer.
        // Each material therefore gets its own child node, and renderingOrder pins the PMX order.
        let node = SCNNode()
        node.name = "model"
        for (i, element) in elements.enumerated() {
            let part = SCNGeometry(sources: [vertexSource, normalSource, uvSource], elements: [element])
            part.materials = [materials[i]]
            let child = SCNNode(geometry: part)
            child.name = SCNNode.pmxPartName
            child.renderingOrder = i
            node.addChildNode(child)
        }
        if lo.x <= hi.x { node.boundingBox = (SCNVector3(lo), SCNVector3(hi)) }

        let scene = SCNScene()
        scene.background.contents = NSColor(white: 0.93, alpha: 1)
        scene.rootNode.addChildNode(node)

        // Lights: mostly ambient plus one directional light from the front and slightly above, close to the default MMD look
        let ambient = SCNNode(); ambient.light = SCNLight()
        ambient.light!.type = .ambient; ambient.light!.intensity = 650
        scene.rootNode.addChildNode(ambient)
        let key = SCNNode(); key.light = SCNLight()
        key.light!.type = .directional; key.light!.intensity = 550
        key.eulerAngles = SCNVector3(-0.5, 0.4, 0)
        scene.rootNode.addChildNode(key)

        // Camera (thumbnails): full-body front view aimed at the bounding box. Long props that point at the
        // camera (lances, guns) are seen from the side, and props much wider than tall are turned 45° so they
        // run corner to corner and fill more of the square icon. Same rules as the Windows renderer.
        let (minV, maxV) = node.boundingBox
        let b0 = SIMD3<Float>(minV), b1 = SIMD3<Float>(maxV), d = b1 - b0
        let c = (b0 + b1) / 2
        let side = d.z > 1.5 * max(d.x, d.y)
        let (w, h, depth) = side ? (d.z, d.y, d.x) : (d.x, d.y, d.z)
        let roll: Float = w > 3 * h ? -.pi / 4 : 0
        let fitted = roll == 0 ? max(h, w) : (w + h) / Float(2).squareRoot()
        let height = max(fitted, 0.001)
        let cam = SCNNode(); cam.camera = SCNCamera()
        cam.camera!.fieldOfView = 30
        let distance = height / (2 * tan(15 * .pi / 180)) * 1.1
        // Near clip plane scales with model size so small props are not clipped
        cam.camera!.zNear = Double(max(distance * 0.01, 0.0001))
        cam.camera!.zFar = Double(distance + height * 20 + depth)
        cam.position = side ? SCNVector3(b1.x + distance, c.y, c.z) : SCNVector3(c.x, c.y, b1.z + distance)
        cam.look(at: SCNVector3(c))
        if roll != 0 { cam.simdLocalRotate(by: simd_quatf(angle: roll, axis: [0, 0, 1])) }
        cam.name = "camera"
        scene.rootNode.addChildNode(cam)
        return (scene, model)
    }
}
