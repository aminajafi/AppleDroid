// SPDX-License-Identifier: GPL-2.0-or-later

import Darwin
import PhotosUI
import CoreImage
import CoreVideo
import QuartzCore
import SceneKit
import simd
import SwiftUI
import UIKit

@MainActor
@Observable
private final class VirtualSceneStore {
    static let shared = VirtualSceneStore()
    var sceneImages: [UIImage] = []
    var cameraPosition = SIMD3<Float>(0, 1.6, 4)
    var cameraYaw: Float = 0
    var cameraPitch: Float = 0
    var placementSurface: PlacementSurface = .back
    let scene: SCNScene

    private init() {
        scene = VirtualSceneCamera.makeScene()
    }
}

private enum VirtualSceneOrientation: String, CaseIterable, Identifiable {
    case portrait
    case landscape

    var id: String { rawValue }

    var title: String {
        switch self {
        case .portrait: return "Portrait (9:16)"
        case .landscape: return "Landscape (16:9)"
        }
    }

    /// Aspect ratio (width / height) of the capture frame in the editor preview.
    var previewAspectRatio: CGFloat {
        switch self {
        case .portrait: return 9.0 / 16.0
        case .landscape: return 16.0 / 9.0
        }
    }
}

/// Computes the exact centered capture rectangle inside `containerSize` for `orientation`.
private func virtualSceneCaptureRect(in containerSize: CGSize, orientation: VirtualSceneOrientation) -> CGRect {
    guard containerSize.width > 0, containerSize.height > 0 else { return .zero }
    let targetAspect = orientation.previewAspectRatio
    let containerAspect = containerSize.width / containerSize.height
    let width: CGFloat
    let height: CGFloat
    if containerAspect > targetAspect {
        height = containerSize.height * 0.92
        width = height * targetAspect
    } else {
        width = containerSize.width * 0.92
        height = width / targetAspect
    }
    return CGRect(
        x: (containerSize.width - width) / 2,
        y: (containerSize.height - height) / 2,
        width: width,
        height: height
    )
}

/// A lightweight, editable 3D scene used to compose the virtual camera view.
/// The guest-camera frame bridge is deliberately kept separate from this UI.
struct VirtualSceneCamera: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("rabotec.virtualSceneCamera.enabled") private var virtualCameraEnabled = false
    @AppStorage("rabotec.virtualSceneCamera.orientation") private var orientationRaw = VirtualSceneOrientation.portrait.rawValue
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var store = VirtualSceneStore.shared
    @State private var lastDragTranslation = CGSize.zero

    private var orientation: VirtualSceneOrientation {
        VirtualSceneOrientation(rawValue: orientationRaw) ?? .portrait
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                GeometryReader { proxy in
                    let captureRect = virtualSceneCaptureRect(in: proxy.size, orientation: orientation)
                    ZStack {
                        ScenePreview(
                            scene: store.scene,
                            cameraPosition: store.cameraPosition,
                            yaw: store.cameraYaw,
                            pitch: store.cameraPitch,
                            isPublishing: virtualCameraEnabled,
                            orientation: orientation
                        )
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 8)
                                .onChanged { value in
                                    let dx = Float(value.translation.width - lastDragTranslation.width) * 0.004
                                    let dy = Float(value.translation.height - lastDragTranslation.height) * 0.004
                                    lastDragTranslation = value.translation
                                    store.cameraYaw -= dx
                                    store.cameraPitch = min(max(store.cameraPitch - dy, -0.9), 0.9)
                                }
                                .onEnded { _ in lastDragTranslation = .zero }
                        )

                        // Dim outside the exact capture frame so the user sees precisely what will be captured.
                        CaptureFrameOverlay(captureRect: captureRect, orientation: orientation)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    Text("Swipe to look around")
                        .font(.caption2.weight(.medium))
                        .padding(8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(10)
                        .allowsHitTesting(false)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(alignment: .topLeading) {
                    Label("VIRTUAL SCENE", systemImage: "view.3d")
                        .font(.caption.weight(.bold))
                        .padding(10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(12)
                }
                .frame(maxHeight: .infinity)

                Picker("Camera Orientation", selection: $orientationRaw) {
                    ForEach(VirtualSceneOrientation.allCases) { item in
                        Text(item.title).tag(item.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                Toggle("Use as Android camera", isOn: $virtualCameraEnabled)
                    .font(.subheadline.weight(.medium))
                    .tint(.green)

                HStack(spacing: 12) {
                    Picker("Place images on", selection: $store.placementSurface) {
                        ForEach(PlacementSurface.allCases) { surface in
                            Text(surface.title).tag(surface)
                        }
                    }
                    .pickerStyle(.menu)
                    PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 12, matching: .images) {
                        Label("Add images", systemImage: "photo.badge.plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    Button { resetCamera() } label: {
                        Label("Reset", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(.bordered)
                }

                VStack(spacing: 8) {
                    HStack {
                        moveButton("arrow.up", dx: 0, dz: -0.35)
                        moveButton("arrow.left", dx: -0.35, dz: 0)
                        moveButton("arrow.down", dx: 0, dz: 0.35)
                        moveButton("arrow.right", dx: 0.35, dz: 0)
                        Spacer(minLength: 8)
                        moveButton("plus", dx: 0, dz: -0.7)
                        moveButton("minus", dx: 0, dz: 0.7)
                    }
                    HStack {
                        moveButton("rotate.left", yaw: -0.12)
                        moveButton("rotate.right", yaw: 0.12)
                        moveButton("chevron.up", pitch: -0.08)
                        moveButton("chevron.down", pitch: 0.08)
                        Spacer()
                        Text("Move · Turn · Tilt")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.bordered)
            }
            .padding()
            .navigationTitle("Virtual Camera Scene")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() } }
            }
            .onChange(of: selectedPhotos) { _, items in
                Task { await importImages(items) }
            }
        }
    }

    private func moveButton(_ symbol: String, dx: Float = 0, dz: Float = 0, yaw: Float = 0, pitch: Float = 0) -> some View {
        Button {
            let cosine = cos(store.cameraYaw)
            let sine = sin(store.cameraYaw)
            store.cameraPosition.x += dx * cosine + dz * sine
            store.cameraPosition.z += dz * cosine - dx * sine
            store.cameraYaw += yaw
            store.cameraPitch = min(max(store.cameraPitch + pitch, -0.9), 0.9)
        } label: {
            Image(systemName: symbol).frame(width: 38, height: 34)
        }
        .accessibilityLabel(symbol)
    }

    private func moveButtonAction(forward: Float = 0, strafe: Float = 0) {
        let cosine = cos(store.cameraYaw)
        let sine = sin(store.cameraYaw)
        store.cameraPosition.x += strafe * cosine + forward * sine
        store.cameraPosition.z += -forward * cosine + strafe * sine
    }

    private func resetCamera() {
        store.cameraPosition = SIMD3<Float>(0, 1.6, 4)
        store.cameraYaw = 0
        store.cameraPitch = 0
    }

    @MainActor
    private func importImages(_ items: [PhotosPickerItem]) async {
        var imported: [UIImage] = []
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let raw = UIImage(data: data) else { continue }
            imported.append(Self.normalizedOrientation(raw))
        }
        guard !imported.isEmpty else { return }
        store.sceneImages.append(contentsOf: imported)
        for (index, image) in imported.enumerated() {
            let material = SCNMaterial()
            material.diffuse.contents = image
            material.diffuse.wrapS = .clamp
            material.diffuse.wrapT = .clamp
            material.isDoubleSided = true
            let maxDimension: CGFloat = 1.35
            let width = max(image.size.width, 1)
            let height = max(image.size.height, 1)
            let aspect = width / height
            let planeWidth = aspect >= 1 ? maxDimension : maxDimension * aspect
            let planeHeight = aspect >= 1 ? maxDimension / aspect : maxDimension
            let plane = SCNPlane(width: planeWidth, height: planeHeight)
            plane.materials = [material]
            let panel = SCNNode(geometry: plane)
            let slot = store.sceneImages.count - imported.count + index
            let column = Float((slot % 3) - 1) * 1.55
            let row = Float(slot / 3)
            switch store.placementSurface {
            case .back:
                panel.position = SCNVector3(column, 1.65 - row * 1.25, -3.95)
            case .left:
                panel.position = SCNVector3(-3.95, 1.65 - row * 1.25, column)
                panel.eulerAngles.y = .pi / 2
            case .right:
                panel.position = SCNVector3(3.95, 1.65 - row * 1.25, -column)
                panel.eulerAngles.y = -.pi / 2
            case .front:
                panel.position = SCNVector3(-column, 1.65 - row * 1.25, 3.95)
                panel.eulerAngles.y = .pi
            }
            store.scene.rootNode.addChildNode(panel)
        }
        selectedPhotos = []
    }

    private static func normalizedOrientation(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up, image.size.width > 0, image.size.height > 0 else { return image }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    fileprivate static func makeScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor(red: 0.055, green: 0.075, blue: 0.11, alpha: 1)

        let floor = SCNFloor()
        floor.reflectivity = 0.08
        floor.firstMaterial?.diffuse.contents = UIColor(white: 0.18, alpha: 1)
        scene.rootNode.addChildNode(SCNNode(geometry: floor))

        func wall(width: CGFloat, height: CGFloat, position: SCNVector3, rotation: Float = 0) -> SCNNode {
            let plane = SCNPlane(width: width, height: height)
            plane.firstMaterial?.diffuse.contents = UIColor(white: 0.24, alpha: 1)
            plane.firstMaterial?.isDoubleSided = true
            let node = SCNNode(geometry: plane)
            node.position = position
            node.eulerAngles.y = rotation
            return node
        }
        scene.rootNode.addChildNode(wall(width: 8, height: 4, position: SCNVector3(0, 2, -4)))
        scene.rootNode.addChildNode(wall(width: 8, height: 4, position: SCNVector3(-4, 2, 0), rotation: .pi / 2))
        scene.rootNode.addChildNode(wall(width: 8, height: 4, position: SCNVector3(4, 2, 0), rotation: -.pi / 2))

        let light = SCNLight()
        light.type = .omni
        light.intensity = 950
        let lamp = SCNNode()
        lamp.light = light
        lamp.position = SCNVector3(0, 3.4, 0)
        scene.rootNode.addChildNode(lamp)

        let camera = SCNCamera()
        camera.fieldOfView = 70
        let cameraNode = SCNNode()
        cameraNode.camera = camera
        cameraNode.name = "virtual-camera"
        scene.rootNode.addChildNode(cameraNode)
        return scene
    }
}

private enum PlacementSurface: String, CaseIterable, Identifiable {
    case back, left, right, front
    var id: String { rawValue }
    var title: String {
        switch self {
        case .back: "Back wall"
        case .left: "Left wall"
        case .right: "Right wall"
        case .front: "Front wall"
        }
    }
}

private typealias ClearVirtualSceneFramesFn = @convention(c) () -> Void
private typealias PublishVirtualSceneNV12Fn = @convention(c) (
    UnsafePointer<UInt8>, Int,
    UnsafePointer<UInt8>, Int,
    UInt32, UInt32, UInt64
) -> Int32

private func clearVirtualSceneFrames() {
    guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "kernarium_virtual_scene_clear_frames") else { return }
    unsafeBitCast(sym, to: ClearVirtualSceneFramesFn.self)()
}

private func publishVirtualSceneNV12(
    _ luma: UnsafePointer<UInt8>, _ lumaStride: Int,
    _ chroma: UnsafePointer<UInt8>, _ chromaStride: Int,
    _ width: UInt32, _ height: UInt32, _ timestamp: UInt64
) -> Int32 {
    guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "kernarium_virtual_scene_publish_nv12") else { return -1 }
    return unsafeBitCast(sym, to: PublishVirtualSceneNV12Fn.self)(
        luma, lumaStride, chroma, chromaStride, width, height, timestamp
    )
}

private struct CaptureFrameOverlay: View {
    let captureRect: CGRect
    let orientation: VirtualSceneOrientation

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Path { path in
                path.addRect(CGRect(x: -2000, y: -2000, width: 6000, height: 6000))
                path.addRect(captureRect)
            }
            .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true))

            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(Color.green.opacity(0.9), style: StrokeStyle(lineWidth: 2, dash: [8, 5]))
                .frame(width: max(captureRect.width, 0), height: max(captureRect.height, 0))
                .position(x: captureRect.midX, y: captureRect.midY)

            Text(orientation == .portrait ? "CAPTURE 9:16" : "CAPTURE 16:9")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.green.opacity(0.85), in: Capsule())
                .position(x: captureRect.midX, y: max(captureRect.minY + 16, 16))
        }
    }
}

private struct ScenePreview: UIViewRepresentable {
    let scene: SCNScene
    let cameraPosition: SIMD3<Float>
    let yaw: Float
    let pitch: Float
    let isPublishing: Bool
    let orientation: VirtualSceneOrientation

    func makeCoordinator() -> Coordinator { Coordinator.shared }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = scene
        view.pointOfView = scene.rootNode.childNode(withName: "virtual-camera", recursively: true)
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = true
        view.antialiasingMode = .multisampling4X
        view.backgroundColor = .black
        context.coordinator.attach(view, publishing: isPublishing, orientation: orientation)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        guard let camera = scene.rootNode.childNode(withName: "virtual-camera", recursively: true) else { return }
        camera.position = SCNVector3(cameraPosition.x, cameraPosition.y, cameraPosition.z)
        camera.eulerAngles = SCNVector3(pitch, yaw, 0)
        context.coordinator.setPublishing(isPublishing, view: view, orientation: orientation)
    }

    static func dismantleUIView(_ uiView: SCNView, coordinator: Coordinator) {
        coordinator.detach(uiView)
    }

    @MainActor
    final class Coordinator: NSObject {
        static let shared = Coordinator()

        private var view: SCNView?
        private var displayLink: CADisplayLink?
        private var isPublishing = false
        private var orientation: VirtualSceneOrientation = .portrait
        private let ciContext = CIContext(options: [.cacheIntermediates: false])
        private var pixelBuffer: CVPixelBuffer?

        private override init() {
            super.init()
            NotificationCenter.default.addObserver(
                self, selector: #selector(applicationDidEnterBackground),
                name: UIApplication.didEnterBackgroundNotification, object: nil)
            NotificationCenter.default.addObserver(
                self, selector: #selector(applicationWillEnterForeground),
                name: UIApplication.willEnterForegroundNotification, object: nil)
        }

        func attach(_ view: SCNView, publishing: Bool, orientation: VirtualSceneOrientation) {
            self.view = view
            self.orientation = orientation
            setPublishing(publishing, view: view, orientation: orientation)
        }

        func setPublishing(_ enabled: Bool, view: SCNView, orientation: VirtualSceneOrientation) {
            self.view = view
            self.orientation = orientation
            isPublishing = enabled
            if enabled {
                startDisplayLink()
            } else {
                stopDisplayLink(clearFrames: true, releaseView: false)
            }
        }

        func detach(_ view: SCNView) {
            guard self.view === view, !isPublishing else { return }
            stopDisplayLink(clearFrames: true, releaseView: true)
        }

        private func startDisplayLink() {
            guard displayLink == nil, view != nil else { return }
            let link = CADisplayLink(target: self, selector: #selector(publishFrame))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            link.add(to: .main, forMode: .common)
            displayLink = link
        }

        private func stopDisplayLink(clearFrames: Bool, releaseView: Bool) {
            displayLink?.invalidate()
            displayLink = nil
            pixelBuffer = nil
            if clearFrames { clearVirtualSceneFrames() }
            if releaseView { view = nil }
        }

        @objc private func applicationDidEnterBackground() {
            stopDisplayLink(clearFrames: true, releaseView: false)
        }

        @objc private func applicationWillEnterForeground() {
            if isPublishing { startDisplayLink() }
        }

        @objc private func publishFrame() {
            guard isPublishing, let view else { return }
            let width = 1280
            let height = 720
            if pixelBuffer == nil {
                let attributes: [String: Any] = [
                    kCVPixelBufferIOSurfacePropertiesKey as String: [:],
                    kCVPixelBufferCGImageCompatibilityKey as String: true,
                    kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
                ]
                let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height,
                                                  kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                                                  attributes as CFDictionary, &pixelBuffer)
                guard status == kCVReturnSuccess else { return }
            }
            guard let pixelBuffer else { return }
            let image = view.snapshot()
            guard image.size.width > 0, image.size.height > 0,
                  let sourceImage = CIImage(image: image) else { return }
            let captureRectInPoints = virtualSceneCaptureRect(in: view.bounds.size, orientation: orientation)
            let scaleX = sourceImage.extent.width / max(view.bounds.width, 1)
            let scaleY = sourceImage.extent.height / max(view.bounds.height, 1)
            // CIImage has origin at bottom-left, while UIKit bounds have origin at top-left.
            let cropRect = CGRect(
                x: captureRectInPoints.minX * scaleX,
                y: sourceImage.extent.height - captureRectInPoints.maxY * scaleY,
                width: captureRectInPoints.width * scaleX,
                height: captureRectInPoints.height * scaleY
            ).intersection(sourceImage.extent)
            guard cropRect.width > 0, cropRect.height > 0 else { return }

            let cropped = sourceImage.cropped(to: cropRect)
                .transformed(by: CGAffineTransform(translationX: -cropRect.minX, y: -cropRect.minY))
            // Android back camera has sensorOrientation = 90 (rotates 90° CW for display).
            // Pre-rotate portrait captures 90° CCW (.left) so Android displays them upright.
            let oriented = orientation == .portrait ? cropped.oriented(.left) : cropped
            let normalized = oriented.transformed(
                by: CGAffineTransform(translationX: -oriented.extent.minX, y: -oriented.extent.minY))
            let ciImage = normalized.transformed(
                by: CGAffineTransform(scaleX: CGFloat(width) / max(normalized.extent.width, 1),
                                      y: CGFloat(height) / max(normalized.extent.height, 1)))
            guard CVPixelBufferLockBaseAddress(pixelBuffer, []) == kCVReturnSuccess else { return }
            defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
            ciContext.render(ciImage, to: pixelBuffer,
                             bounds: CGRect(x: 0, y: 0, width: width, height: height),
                             colorSpace: CGColorSpaceCreateDeviceRGB())
            guard let y = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0),
                  let uv = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 1) else { return }
            _ = publishVirtualSceneNV12(
                y.assumingMemoryBound(to: UInt8.self), CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0),
                uv.assumingMemoryBound(to: UInt8.self), CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 1),
                UInt32(width), UInt32(height), DispatchTime.now().uptimeNanoseconds)
        }
    }
}
