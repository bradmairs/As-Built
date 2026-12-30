import AsBuiltCore
import Metal
import SceneKit
import SwiftUI

/// 3D models (0.17): a scan made with LiDAR, or any USDZ in the archive. Turn it with a finger or the mouse, pinch or
/// scroll to move closer.
struct ModelViewer: View {
    let url: URL
    @State private var scene: SCNScene?
    @State private var failed = false

    var body: some View {
        Group {
            if let scene {
                SceneView(scene: scene, pointOfView: ModelPicture.eye(in: scene), options: [.allowsCameraControl, .autoenablesDefaultLighting])
            } else if failed {
                ContentUnavailableView("This model couldn't be opened", systemImage: "cube.transparent", description: Text("Download it or share it to open it in another app."))
                    .foregroundStyle(.white)
            } else {
                ProgressView().tint(.white)
            }
        }
        .task(id: url) {
            let from = url
            let made = await Task.detached(priority: .userInitiated) { ModelPicture.scene(from) }.value
            scene = made
            failed = made == nil
        }
    }
}

enum ModelPicture {
    static func canShow(_ fileName: String) -> Bool { (fileName as NSString).pathExtension.lowercased() == "usdz" }

    static func scene(_ url: URL) -> SCNScene? {
        guard let s = try? SCNScene(url: url, options: nil) else { return nil }
        s.background.contents = CGColor(red: 0.05, green: 0.07, blue: 0.1, alpha: 1)
        // Seen from a corner and a little above, far enough back to fit.
        let (low, high) = s.rootNode.boundingBox
        let size = Float(max(high.x - low.x, high.y - low.y, high.z - low.z)), reach = max(size, 0.1) * 1.3
        let middle = SIMD3<Float>(Float(low.x + high.x) / 2, Float(low.y + high.y) / 2, Float(low.z + high.z) / 2)
        let eye = SCNNode()
        eye.camera = SCNCamera()
        eye.camera?.automaticallyAdjustsZRange = true
        eye.simdPosition = middle + SIMD3(reach * 0.75, reach * 0.65, reach * 0.95)
        eye.simdLook(at: middle)
        s.rootNode.addChildNode(eye)
        return s
    }

    static func eye(in s: SCNScene) -> SCNNode? { s.rootNode.childNodes.last { $0.camera != nil } }

    /// A picture of a model for its thumbnail.
    static func thumbnail(of data: Data, pixels: CGFloat = 480) -> Data? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".usdz")
        defer { try? FileManager.default.removeItem(at: url) }
        guard (try? data.write(to: url)) != nil, let scene = scene(url), let device = MTLCreateSystemDefaultDevice() else { return nil }
        let r = SCNRenderer(device: device, options: nil)
        r.scene = scene
        r.autoenablesDefaultLighting = true
        r.pointOfView = eye(in: scene)
        let image = r.snapshot(atTime: 0, with: CGSize(width: pixels, height: pixels * 0.75), antialiasingMode: .multisampling4X)
        #if os(iOS)
        return image.jpegData(compressionQuality: 0.8)
        #else
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil).flatMap { Thumbnails.jpeg($0) }
        #endif
    }
}
