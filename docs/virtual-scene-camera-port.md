# Android Emulator Virtual Scene Camera — porting notes

This document records the source-level integration audit for bringing the Android Emulator's Virtual Scene Camera into Andarium/Kernarium. It is not a claim that the camera is already integrated.

## Upstream reference

- AOSP mirror: https://github.com/mirror/qemu-android
- Camera implementation:
  - `android/android-emu/android/camera/camera-virtualscene.cpp`
  - `android/android-emu/android/camera/camera-virtualscene-utils.cpp`
- Scene camera and scene lifecycle:
  - `android/android-emu/android/virtualscene/SceneCamera.cpp`
  - `android/android-emu/android/virtualscene/VirtualSceneManager.cpp`
  - `android/android-emu/android/virtualscene/WASDInputHandler.cpp`
- Renderer:
  - `android/android-emu/android/ver/`
- Build registration:
  - `android/android-emu/android-emu.cmake`

The camera files are Apache-2.0 licensed in the AOSP mirror. Preserve their copyright and license headers when adapting them. The Kernarium camera/runtime files have their own licensing obligations; do not combine or relicense files without retaining each file's original notices.

## What the upstream implementation actually does

The camera shim is not a standalone Swift/SceneKit component. It adapts the emulator's camera service to a rendered-scene device. The rendered-camera utility owns scene selection and rendering, updates the scene camera from the emulator physical model, obtains an RGBA framebuffer, and converts it to the guest camera's requested pixel format.

The scene renderer is a separate subsystem. It includes scene objects, render targets, renderer backends, texture loading, image/video sources, and the scene manager. The upstream CMake file registers a broad set of these sources and dependencies in the Android Emulator build.

## Andarium/Kernarium integration boundary

Kernarium's camera abstraction is different from the AOSP camera service:

- `uml::platform::Camera`
- `uml::platform::CameraSession`
- `uml::platform::CameraSessionDelegate`
- `uml::platform::CameraFrame` (NV12 luma/chroma spans plus an owner)
- `uml::platform::CameraStillResult`

The runtime chooses its camera source at runtime startup through `KERNARIUM_CAMERA_SOURCE` and `kernarium::camera::chooseSource`. The current source choices are host camera and synthetic profiles. The SwiftUI camera editor currently does not feed this source abstraction.

## Required port work

1. **Renderer choice:** port the AOSP VER scene graph and backend, or implement an equivalent Metal renderer. This is not a drop-in reuse of the Android Emulator's OpenGL/Vulkan context; the renderer's context ownership and GPU resource lifecycle must match Andarium's iOS runtime.
2. **Scene model:** provide room geometry, mesh/material loading, image posters, transforms, and persistence.
3. **Pose input:** map WASD/controller input and guest physical-model pose to the scene camera. Avoid conflating host editor camera controls with guest accelerometer/gyroscope pose.
4. **Camera source:** implement a concrete `uml::platform::Camera` and `CameraSession` whose video callback emits correctly-strided NV12 frames, retains frame memory through `CameraFrame.owner`, and reports timestamps and camera metadata.
5. **Still capture:** render/capture a still at the requested dimensions and deliver it through `cameraStill`, with correct orientation and lifecycle behavior.
6. **Runtime selection:** add an explicit launch-time source option and pass it into the runtime before camera discovery. Do not rely on mutating process environment after runtime startup.
7. **UI/control bridge:** expose scene load/save, poster transforms, camera pose, and lifecycle through a narrow API. Do not make the SwiftUI view own native camera session lifetime.
8. **Validation:** compile the native and Swift targets, then verify camera enumeration, stream start/stop, sustained frame delivery, still capture, rotation, and guest Camera2 behavior. No IPA packaging is part of this source-only work.

## Native integration work — first implementation pass

The upstream `andarium-1.3` source was re-opened and the camera contract was checked directly.

### Confirmed runtime facts

- `Kernarium/Runtime/KernariumRuntime.mm` calls `chooseCameraSource()` while composing the guest camera presentation.
- `Kernarium/Runtime/KernariumCamera.hpp` currently parses `host`, `host:back`, and `synthetic[:phone|tablet|laptop]`; an unknown value deliberately gives the guest no cameras.
- `darwin/device/camera/camera_source.cpp` is the source-factory boundary. Its CMake target links `UML::AppleCamera` and `UML::SyntheticCamera`.
- `uml::platform::Camera` requires stable camera discovery, concurrent sets, a monotonic clock, an NV12 transformer, and a session factory. A source is not usable by the guest merely because it can render pixels.
- `CameraSession` must implement start/stop video, settings, still capture, anchor negotiation, and orderly stop. The delegate receives NV12 frames and still results asynchronously.

### Implementation decision

Do not reuse the existing synthetic chart backend as the production virtual-scene camera: it is explicitly a deterministic test camera. The virtual scene needs its own source and session implementation, with a renderer-owned frame pool and an explicit bridge from the iOS scene renderer.

The first native milestone is therefore split into two independently reviewable parts:

1. **Frame producer and ownership:** a bounded, reusable NV12 frame pool; monotonic timestamps; no per-frame heap allocation; and a still-image path that returns a complete JPEG at the requested size.
2. **Runtime camera source:** a dedicated source choice (separate from `synthetic`) that exposes one virtual back camera and opens the frame producer through the normal `CameraSessionDelegate` contract.

The Swift scene editor must send scene/pose updates through a narrow bridge. The native camera session, not the SwiftUI view, owns stream lifetime. Source selection must be passed before camera discovery; changing process environment after startup is not an acceptable control path.

### Safety boundary

No upstream source file is modified in this pass. The AppleDroid repository contains the patch overlay and workflow, while the actual Kernarium implementation is checked out from the upstream tag during packaging. The next code change must therefore be represented as a deterministic patch against that exact upstream source and wired into the existing overlay workflow. This avoids adding orphaned files that never enter the compiled project.

## Current milestone status

- SceneKit editor UI: present in this branch, with yaw-relative WASD movement, Q/E rotation, and image placement on the front/back/left/right walls.
- AOSP source inventory and porting boundary: documented here.
- Native rendered-scene camera backend: not implemented.
- Swift-to-native scene/frame bridge: not implemented.
- Guest video/still validation: not performed.

Do not mark this feature complete until the native backend and guest-facing validation are in place.
