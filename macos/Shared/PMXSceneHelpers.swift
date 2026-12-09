import SceneKit

/// Localization: each target (app and both extensions) ships its own copy of the string tables
private final class BundleToken {}
func L(_ key: String) -> String {
    NSLocalizedString(key, bundle: Bundle(for: BundleToken.self), comment: "")
}

extension SCNScene {
    /// Default camera that PMXLoader puts in the scene
    var pmxCamera: SCNNode? { rootNode.childNode(withName: "camera", recursively: true) }
    /// The model itself
    var pmxModelNode: SCNNode? { rootNode.childNode(withName: "model", recursively: true) }
}

extension PMXModel {
    /// Chinese and Japanese UIs show the original model name; other languages use the English name when there is one
    var displayName: String {
        let lang = Locale.preferredLanguages.first ?? "en"
        if lang.hasPrefix("zh") || lang.hasPrefix("ja") || nameEn.trimmingCharacters(in: .whitespaces).isEmpty {
            return name
        }
        return nameEn
    }
}
