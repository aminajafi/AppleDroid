// SPDX-License-Identifier: GPL-2.0-or-later

import PhotosUI
import SceneKit
import simd
import SwiftUI
import UIKit

/// A lightweight, editable 3D scene used to compose the virtual camera view.
/// The guest-camera frame bridge is deliberately kept separate from this UI.
struct VirtualSceneCamera: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var sceneImages: [UIImage] = []
    @State private var cameraPosition = SIMD3<Float>(0, 1.6, 4)
    @State private var cameraYaw: Float = 0
    @State private var cameraPitch: Float = 0
    @State private var scene = Self.makeScene()

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                ScenePreview(scene: scene, cameraPosition: cameraPosition, yaw: cameraYaw, pitch: cameraPitch)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(alignment: .topLeading) {
                        Label("VIRTUAL SCENE", systemImage: "view.3d")
                            .font(.caption.weight(.bold))
                            .padding(10)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(12)
                    }
                    .frame(maxHeight: .infinity)

                HStack(spacing: 12) {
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
            cameraPosition.x += dx
            cameraPosition.z += dz
            cameraYaw += yaw
            cameraPitch = min(max(cameraPitch + pitch, -0.9), 0.9)
        } label: {
            Image(systemName: symbol).frame(width: 38, height: 34)
        }
        .accessibilityLabel(symbol)
    }

    private func resetCamera() {
        cameraPosition = SIMD3<Float>(0, 1.6, 4)
        cameraYaw = 0
        cameraPitch = 0
    }

    @MainActor
    private func importImages(_ items: [PhotosPickerItem]) async {
        var imported: [UIImage] = []
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { continue }
            imported.append(image)
        }
        guard !imported.isEmpty else { return }
        sceneImages.append(contentsOf: imported)
        for (index, image) in imported.enumerated() {
            let material = SCNMaterial()
            material.diffuse.contents = image
            material.isDoubleSided = true
            let plane = SCNPlane(width: 1.35, height: 0.9)
            plane.materials = [material]
            let panel = SCNNode(geometry: plane)
            let slot = sceneImages.count - imported.count + index
            panel.position = SCNVector3(Float((slot % 3) - 1) * 1.55, 1.65, Float(-2 - (slot / 3)))
            scene.rootNode.addChildNode(panel)
        }
    }

    private static func makeScene() -> SCNScene {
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

private struct ScenePreview: UIViewRepresentable {
    let scene: SCNScene
    let cameraPosition: SIMD3<Float>
    let yaw: Float
    let pitch: Float

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = scene
        view.pointOfView = scene.rootNode.childNode(withName: "virtual-camera", recursively: true)
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = true
        view.antialiasingMode = .multisampling4X
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        guard let camera = scene.rootNode.childNode(withName: "virtual-camera", recursively: true) else { return }
        camera.position = SCNVector3(cameraPosition.x, cameraPosition.y, cameraPosition.z)
        camera.eulerAngles = SCNVector3(pitch, yaw, 0)
    }
}
