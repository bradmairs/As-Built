#if os(iOS)
import ARKit
import AVFoundation
import AsBuiltCore
import Observation
import SceneKit
import UIKit

/// The LiDAR sensor, for measuring and scanning (0.17): iPhone 12 Pro and later Pro models, and iPad Pro from 2020.
enum LiDAR {
    static var isAvailable: Bool { ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) }
}

/// One go with the sensor: what the camera's aimed at, the points put down, and the mesh when scanning. The sums are
/// AsBuiltKit's `SiteMeasurement`; this finds the points and draws them in the room.
@MainActor @Observable
final class LiDARSession {
    enum Mode: String, CaseIterable { case measure, scan }

    var mode: Mode = .measure { didSet { if mode != oldValue { modeChanged() } } }
    var kind: SiteMeasurement.Kind = .distance { didSet { if kind != oldValue { points = []; redraw() } } }
    var imperial = UserDefaults.standard.bool(forKey: "measure.imperial") {
        didSet { UserDefaults.standard.set(imperial, forKey: "measure.imperial"); redraw() }
    }
    private(set) var points: [SiteMeasurement.Point] = []
    private(set) var finished: [SiteMeasurement] = []
    /// Where the middle of the screen last met something. It moves many times a second, so no view reads it: they read
    /// `canAdd` and `reading`, which only change when what's shown does.
    @ObservationIgnored private var aim: SiteMeasurement.Point?
    private(set) var canAdd = false
    /// What it would come to if a point went down now.
    private(set) var reading: Reading?
    struct Reading: Equatable { let text: String; let detail: String? }
    /// What to do to get a good reading; nil when there's nothing in the way.
    private(set) var hint: String?
    private(set) var problem: String?
    /// Whether it knows where it is well enough to put a point down.
    private(set) var ready = false
    private(set) var torch = false
    /// Scanning: whether it's adding to the model, and how many triangles there are so far.
    private(set) var scanning = false
    private(set) var triangles = 0

    @ObservationIgnored let view = ARSCNView(frame: .zero)
    @ObservationIgnored private let mesh = MeshDrawer()
    @ObservationIgnored private let drawn = SCNNode()
    @ObservationIgnored private let live = SCNNode()
    @ObservationIgnored private let aiming = AimDrawer(ring: LiDARSession.makeReticle(), lines: LiDARSession.stretchLine(), LiDARSession.stretchLine(faint: true))
    @ObservationIgnored private var looks = 0
    @ObservationIgnored private var looking: Task<Void, Never>?
    @ObservationIgnored private let tap = UIImpactFeedbackGenerator(style: .medium)
    /// The sensor's reach, near enough.
    private static let farthest = 5.0

    init() {
        view.delegate = mesh
        mesh.aiming = aiming
        view.automaticallyUpdatesLighting = true
        view.rendersContinuously = true
        for n in [drawn, live] + aiming.lines { view.scene.rootNode.addChildNode(n) }
    }

    // MARK: Starting and stopping

    func start() async {
        guard LiDAR.isAvailable else { return }
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            problem = String(localized: "Allow As-Built to use the camera in Settings, then come back.")
            return
        }
        problem = nil
        mesh.failure = nil
        view.session.run(configuration(), options: [.resetTracking, .removeExistingAnchors, .resetSceneReconstruction])
        UIApplication.shared.isIdleTimerDisabled = true
        tap.prepare()
        looking?.cancel()
        looking = Task { [weak self] in
            while !Task.isCancelled {
                self?.look()
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    func stop() {
        looking?.cancel()
        looking = nil
        if torch { setTorch(false) }
        view.session.pause()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func configuration() -> ARWorldTrackingConfiguration {
        let c = ARWorldTrackingConfiguration()
        c.worldAlignment = .gravity
        c.planeDetection = [.horizontal, .vertical]
        c.sceneReconstruction = .mesh
        return c
    }

    /// Pits and chambers are dark, and the camera needs light to keep its place even though the sensor doesn't.
    func setTorch(_ on: Bool) {
        guard let device = ARWorldTrackingConfiguration.configurableCaptureDeviceForPrimaryCamera, device.hasTorch,
              (try? device.lockForConfiguration()) != nil else { return }
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
        torch = on
    }

    // MARK: Looking

    private func look() {
        if let failure = mesh.failure { problem = failure; return }
        guard let camera = view.session.currentFrame?.camera else { return }
        var say = Self.hint(camera.trackingState)
        let steady = switch camera.trackingState {
        case .normal, .limited(.excessiveMotion), .limited(.insufficientFeatures): true
        default: false
        }
        // Each only when it's different: setting one redraws the controls over the camera, even to the same value.
        if ready != steady { ready = steady }
        looks += 1
        if mode == .scan {
            if hint != say { hint = say }
            if looks % 5 == 0 {
                let count = mesh.triangles
                if triangles != count { triangles = count }
            }
            return
        }
        let hit = lookAhead()
        aim = hit.map { SiteMeasurement.Point($0.columns.3) }
        aiming.surface = hit
        if let aim {
            if aim.distance(to: SiteMeasurement.Point(camera.transform.columns.3)) > Self.farthest { say = say ?? String(localized: "Move closer for a good reading") }
        } else {
            say = say ?? String(localized: "Point at a surface")
        }
        if hint != say { hint = say }
        let can = aim != nil && steady
        if canAdd != can { canAdd = can }
        updateReading()
    }

    /// The surface in the middle of the screen, as the sensor has it at this moment.
    private func lookAhead() -> simd_float4x4? {
        guard view.bounds.width > 0,
              let query = view.raycastQuery(from: CGPoint(x: view.bounds.midX, y: view.bounds.midY), allowing: .estimatedPlane, alignment: .any)
        else { return nil }
        return view.session.raycast(query).first?.worldTransform
    }

    private func updateReading() {
        var now: Reading?
        if !points.isEmpty {
            let m = SiteMeasurement(kind: kind, points: points + (aim.map { [$0] } ?? []))
            if m.isComplete { now = Reading(text: m.text(imperial: imperial), detail: m.detail(imperial: imperial)) }
        }
        if reading != now { reading = now }
    }

    private static func hint(_ s: ARCamera.TrackingState) -> String? {
        switch s {
        case .normal: return nil
        case .notAvailable: return String(localized: "Starting…")
        case .limited(let why):
            switch why {
            case .initializing: return String(localized: "Move slowly to begin")
            case .excessiveMotion: return String(localized: "Slow down")
            case .insufficientFeatures: return String(localized: "Too dark or too plain. Try the torch")
            case .relocalizing: return String(localized: "Finding its place again")
            @unknown default: return String(localized: "Move slowly")
            }
        }
    }

    // MARK: Measuring

    var canFinish: Bool { kind.isOpenEnded && points.count >= kind.points }
    var canUndo: Bool { !points.isEmpty || !finished.isEmpty }

    func addPoint() {
        // Looked at again as it's tapped, so the point is where the phone's aimed now.
        guard canAdd, let aim = lookAhead().map({ SiteMeasurement.Point($0.columns.3) }) ?? self.aim else { return }
        // Two taps on one spot aren't a measurement.
        if let last = points.last, last.distance(to: aim) < 0.005 { return }
        tap.impactOccurred()
        tap.prepare()
        points.append(aim)
        if !kind.isOpenEnded && points.count == kind.points { finishShape() } else { redraw() }
    }

    func finishShape() {
        guard points.count >= kind.points else { return }
        finished.append(SiteMeasurement(kind: kind, points: points))
        points = []
        redraw()
    }

    func undo() {
        if !points.isEmpty { points.removeLast() } else if !finished.isEmpty { finished.removeLast() }
        redraw()
    }

    func clear() { points = []; finished = []; redraw() }

    /// The view as it is, with what's been measured drawn on it.
    func picture() -> UIImage {
        points = []
        redraw()
        aiming.surface = nil
        aiming.hide()
        live.isHidden = true
        SCNTransaction.flush()
        defer { live.isHidden = false }
        return view.snapshot()
    }

    // MARK: Scanning

    private func modeChanged() {
        points = []
        aim = nil
        aiming.surface = nil
        canAdd = false
        drawn.isHidden = mode == .scan
        redraw()
        if mode == .measure { mesh.showing = false; scanning = false }
    }

    func startScan() {
        // A clean model: whatever was seen while measuring isn't part of it.
        clear()
        mesh.reset()
        view.session.run(configuration(), options: [.removeExistingAnchors, .resetSceneReconstruction])
        mesh.showing = true
        scanning = true
        triangles = 0
        tap.impactOccurred()
    }

    func cancelScan() { mesh.showing = false; scanning = false; triangles = 0 }

    /// The model as a USDZ, which Quick Look opens on every Apple device. nil when it couldn't be written.
    func finishScan() async -> Data? {
        let anchors = (view.session.currentFrame?.anchors ?? []).compactMap { $0 as? ARMeshAnchor }
        scanning = false
        mesh.showing = false
        guard !anchors.isEmpty else { return nil }
        // The mesh's memory is the sensor's, so it's copied before anything moves on.
        let pieces = anchors.map { (MeshDrawer.geometry(of: $0, wires: false), $0.transform) }
        return await Task.detached(priority: .userInitiated) { () -> Data? in
            let scene = SCNScene()
            for (geometry, at) in pieces {
                let node = SCNNode(geometry: geometry)
                node.simdTransform = at
                scene.rootNode.addChildNode(node)
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".usdz")
            defer { try? FileManager.default.removeItem(at: url) }
            guard scene.write(to: url, options: nil, delegate: nil, progressHandler: nil) else { return nil }
            return try? Data(contentsOf: url)
        }.value
    }

    // MARK: Drawing

    private static let ink = UIColor(red: 0.373, green: 0.827, blue: 1, alpha: 1)

    private func redraw() {
        drawn.childNodes.forEach { $0.removeFromParentNode() }
        for m in finished { draw(m, in: drawn) }
        // The points down so far. What stretches from them to the ring is `AimDrawer`'s, drawn with every picture.
        live.childNodes.forEach { $0.removeFromParentNode() }
        let p = points.map { SIMD3<Float>($0) }
        for at in p { live.addChildNode(Self.dot(SCNVector3(at))) }
        for (a, b) in zip(p, p.dropFirst()) { live.addChildNode(Self.line(SCNVector3(a), SCNVector3(b))) }
        aiming.start(kind, first: p.first, last: p.last, closes: kind == .area && p.count > 1)
        updateReading()
    }

    private func draw(_ m: SiteMeasurement, in parent: SCNNode) {
        let p = m.points.map { SCNVector3(Float($0.x), Float($0.y), Float($0.z)) }
        guard let first = p.first else { return }
        for at in p { parent.addChildNode(Self.dot(at)) }
        guard p.count > 1, let last = p.last else { return }
        var middle = SCNVector3((first.x + last.x) / 2, (first.y + last.y) / 2, (first.z + last.z) / 2)
        switch m.kind {
        case .distance: parent.addChildNode(Self.line(first, last))
        case .height:
            // Straight up from the first point, then across to the second.
            let top = SCNVector3(first.x, last.y, first.z)
            parent.addChildNode(Self.line(first, top))
            parent.addChildNode(Self.line(top, last, faint: true))
            middle = SCNVector3(first.x, (first.y + last.y) / 2, first.z)
        case .path, .area:
            for (a, b) in zip(p, p.dropFirst()) { parent.addChildNode(Self.line(a, b)) }
            if m.kind == .area && p.count > 2 {
                parent.addChildNode(Self.line(last, first))
                let n = Float(p.count)
                middle = SCNVector3(p.reduce(0) { $0 + $1.x } / n, p.reduce(0) { $0 + $1.y } / n, p.reduce(0) { $0 + $1.z } / n)
            } else if m.kind == .path {
                middle = p[p.count / 2]
            }
        }
        parent.addChildNode(label(m.text(imperial: imperial), at: middle))
    }

    private static func paint(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = color
        m.lightingModel = .constant
        m.readsFromDepthBuffer = false // never lost inside the pipe it's on
        return m
    }

    private static func dot(_ at: SCNVector3) -> SCNNode {
        let s = SCNSphere(radius: 0.007)
        s.firstMaterial = paint(.white)
        let n = SCNNode(geometry: s)
        n.position = at
        n.renderingOrder = 11
        return n
    }

    private static func line(_ a: SCNVector3, _ b: SCNVector3, faint: Bool = false) -> SCNNode {
        let v = SIMD3<Float>(b.x - a.x, b.y - a.y, b.z - a.z), length = simd_length(v)
        let c = SCNCylinder(radius: faint ? 0.0015 : 0.003, height: CGFloat(length))
        c.firstMaterial = paint(faint ? ink.withAlphaComponent(0.5) : ink)
        let n = SCNNode(geometry: c)
        n.simdPosition = SIMD3(a.x, a.y, a.z) + v / 2
        // A cylinder stands along y.
        if length > 0.0001 { n.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: v / length).safe }
        n.renderingOrder = 10
        return n
    }

    /// A line one metre long, to be stretched between two points as they move.
    private static func stretchLine(faint: Bool = false) -> SCNNode { line(SCNVector3(0, 0, 0), SCNVector3(0, 1, 0), faint: faint) }

    /// The figure on a dark pill that always faces the camera, about the same size however far away it was put.
    private func label(_ text: String, at: SCNVector3) -> SCNNode {
        let font = UIFont.monospacedDigitSystemFont(ofSize: 44, weight: .semibold)
        let words = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor.white])
        let size = CGSize(width: words.size().width + 48, height: words.size().height + 24)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            let pill = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2), cornerRadius: size.height / 2)
            UIColor(red: 0.03, green: 0.07, blue: 0.11, alpha: 0.88).setFill()
            pill.fill()
            Self.ink.setStroke()
            pill.lineWidth = 2.5
            pill.stroke()
            words.draw(at: CGPoint(x: 24, y: 12))
        }
        let eye = view.pointOfView?.simdWorldPosition ?? .zero
        let away = min(max(simd_distance(eye, SIMD3(at.x, at.y, at.z)), 0.25), 6)
        let height = CGFloat(away) * 0.055
        let plane = SCNPlane(width: height * size.width / size.height, height: height)
        plane.firstMaterial = Self.paint(.white)
        plane.firstMaterial?.diffuse.contents = image
        let n = SCNNode(geometry: plane)
        n.position = SCNVector3(at.x, at.y + Float(height) * 0.7, at.z)
        n.renderingOrder = 12
        n.constraints = [SCNBillboardConstraint()]
        return n
    }

    private static func makeReticle() -> SCNNode {
        // Flat on what it's aimed at, so it shows which way the surface lies.
        let ring = SCNTorus(ringRadius: 0.022, pipeRadius: 0.0011), dot = SCNSphere(radius: 0.0022)
        ring.firstMaterial = paint(ink)
        dot.firstMaterial = paint(.white)
        let n = SCNNode()
        for g in [ring, dot] as [SCNGeometry] {
            let c = SCNNode(geometry: g)
            c.renderingOrder = 13
            n.addChildNode(c)
        }
        return n
    }
}

private extension simd_quatf {
    /// Turning something exactly upside down has no single answer, and comes back as not a number.
    var safe: simd_quatf { vector.x.isNaN || vector.y.isNaN || vector.z.isNaN || vector.w.isNaN ? simd_quatf(angle: .pi, axis: SIMD3(1, 0, 0)) : self }
}

private extension SiteMeasurement.Point {
    init(_ c: SIMD4<Float>) { self.init(Double(c.x), Double(c.y), Double(c.z)) }
    init(_ c: SIMD3<Float>) { self.init(Double(c.x), Double(c.y), Double(c.z)) }
}
private extension SIMD3 where Scalar == Float {
    init(_ p: SiteMeasurement.Point) { self.init(Float(p.x), Float(p.y), Float(p.z)) }
}

/// Keeps the ring in the middle of the screen, and the line that follows it, with every picture the camera shows. The
/// sensor is asked what's there about 20 times a second; between those, this carries the ring along the surface it last
/// found. It only draws: a point put down is always the sensor's own reading. SceneKit calls it on its own thread.
final class AimDrawer: @unchecked Sendable {
    let ring: SCNNode
    let lines: [SCNNode]
    private struct Start { let kind: SiteMeasurement.Kind; let first: SIMD3<Float>; let last: SIMD3<Float>; let closes: Bool }
    private let lock = NSLock()
    private var _surface: simd_float4x4?
    private var from: Start?

    init(ring: SCNNode, lines: SCNNode...) {
        self.ring = ring
        self.lines = lines
        hide()
    }

    /// What the middle of the screen last met; nil hides the ring.
    var surface: simd_float4x4? {
        get { lock.withLock { _surface } }
        set { lock.withLock { _surface = newValue } }
    }

    func start(_ kind: SiteMeasurement.Kind, first: SIMD3<Float>?, last: SIMD3<Float>?, closes: Bool) {
        lock.withLock {
            from = if let first, let last { Start(kind: kind, first: first, last: last, closes: closes) } else { nil }
        }
    }

    func hide() { for n in [ring] + lines { n.isHidden = true } }

    func draw(_ eye: SCNNode) {
        let (surface, from) = lock.withLock { (_surface, self.from) }
        guard let surface, let camera = eye.camera else { hide(); return }
        // The way through the exact middle of the screen, as the camera sees it: its lens isn't quite centred.
        let lens = simd_float4x4(camera.projectionTransform)
        let ahead = simd_normalize(SIMD3<Float>(lens.columns.2.x / lens.columns.0.x, lens.columns.2.y / lens.columns.1.y, -1))
        let at = eye.simdWorldPosition, up = surface.columns.1
        let away = Float(SiteMeasurement.Point(at).reach(toward: SiteMeasurement.Point(eye.simdConvertVector(ahead, to: nil)),
                                                         surface: SiteMeasurement.Point(surface.columns.3), facing: SiteMeasurement.Point(up)))
        // Fixed to the camera, so it can't be left behind.
        if ring.parent !== eye { eye.addChildNode(ring) }
        ring.simdPosition = ahead * away
        ring.simdWorldOrientation = simd_quatf(surface)
        ring.simdScale = SIMD3(repeating: max(0.3, min(away, 6)))
        ring.isHidden = false

        let end = eye.simdConvertPosition(ahead * away, to: nil)
        guard let from else { lines.forEach { $0.isHidden = true }; return }
        switch from.kind {
        case .distance, .path: stretch(0, from.last, end); lines[1].isHidden = true
        case .height:
            let top = SIMD3(from.first.x, end.y, from.first.z)
            stretch(0, from.first, top)
            stretch(1, top, end)
        case .area:
            stretch(0, from.last, end)
            if from.closes { stretch(1, end, from.first) } else { lines[1].isHidden = true }
        }
    }

    private func stretch(_ i: Int, _ a: SIMD3<Float>, _ b: SIMD3<Float>) {
        let v = b - a, length = simd_length(v), n = lines[i]
        n.isHidden = length < 0.001
        guard length >= 0.001 else { return }
        n.simdPosition = a + v / 2
        n.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: v / length).safe
        n.simdScale = SIMD3(1, length, 1)
    }
}

/// Draws the mesh as it grows. SceneKit calls this on its own thread, so what it shares is behind a lock.
final class MeshDrawer: NSObject, ARSCNViewDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var _showing = false
    var aiming: AimDrawer?  // set once, before anything's drawn
    private var counts: [UUID: Int] = [:]
    private let pieces = NSHashTable<SCNNode>.weakObjects()

    /// Turning it off hides every piece at once, not only when each next changes.
    var showing: Bool {
        get { lock.withLock { _showing } }
        set {
            let hide = lock.withLock { () -> [SCNNode] in _showing = newValue; return newValue ? [] : pieces.allObjects }
            hide.forEach { $0.geometry = nil }
        }
    }
    private var _failure: String?
    var failure: String? {
        get { lock.withLock { _failure } }
        set { lock.withLock { _failure = newValue } }
    }
    func session(_ session: ARSession, didFailWithError error: any Error) { failure = error.localizedDescription }

    var triangles: Int { lock.withLock { counts.values.reduce(0, +) } }
    func reset() { lock.withLock { counts = [:] } }

    func renderer(_ renderer: any SCNSceneRenderer, updateAtTime time: TimeInterval) {
        if let eye = renderer.pointOfView { aiming?.draw(eye) }
    }
    func renderer(_ renderer: any SCNSceneRenderer, didAdd node: SCNNode, for anchor: ARAnchor) { update(node, anchor) }
    func renderer(_ renderer: any SCNSceneRenderer, didUpdate node: SCNNode, for anchor: ARAnchor) { update(node, anchor) }
    func renderer(_ renderer: any SCNSceneRenderer, didRemove node: SCNNode, for anchor: ARAnchor) {
        lock.withLock { counts[anchor.identifier] = nil }
    }

    private func update(_ node: SCNNode, _ anchor: ARAnchor) {
        guard let anchor = anchor as? ARMeshAnchor else { return }
        guard showing else { node.geometry = nil; return }
        node.geometry = Self.geometry(of: anchor, wires: true)
        lock.withLock { counts[anchor.identifier] = anchor.geometry.faces.count; pieces.add(node) }
    }

    /// A copy of one piece of the mesh.
    static func geometry(of anchor: ARMeshAnchor, wires: Bool) -> SCNGeometry {
        let g = anchor.geometry
        func source(_ s: ARGeometrySource, _ semantic: SCNGeometrySource.Semantic) -> SCNGeometrySource {
            SCNGeometrySource(data: Data(bytes: s.buffer.contents(), count: s.buffer.length), semantic: semantic, vectorCount: s.count,
                              usesFloatComponents: true, componentsPerVector: s.componentsPerVector, bytesPerComponent: MemoryLayout<Float>.size,
                              dataOffset: s.offset, dataStride: s.stride)
        }
        let f = g.faces
        let faces = SCNGeometryElement(data: Data(bytes: f.buffer.contents(), count: f.count * f.indexCountPerPrimitive * f.bytesPerIndex),
                                       primitiveType: .triangles, primitiveCount: f.count, bytesPerIndex: f.bytesPerIndex)
        // Lines aren't lit, so while scanning there's half as much to copy, and one material does for every piece.
        let made = SCNGeometry(sources: wires ? [source(g.vertices, .vertex)] : [source(g.vertices, .vertex), source(g.normals, .normal)], elements: [faces])
        if wires { made.materials = [wire]; return made }
        let m = SCNMaterial()
        m.isDoubleSided = true
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(white: 0.78, alpha: 1)
        m.roughness.contents = 0.9
        made.materials = [m]
        return made
    }

    private static let wire: SCNMaterial = {
        let m = SCNMaterial()
        m.isDoubleSided = true
        m.fillMode = .lines
        m.lightingModel = .constant
        m.diffuse.contents = UIColor(red: 0.373, green: 0.827, blue: 1, alpha: 0.55)
        return m
    }()
}
#endif
