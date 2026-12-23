# RABOTEC AppleDroid — Virtual Scene Camera integration

This document describes the current implementation in the `feature/virtual-scene-camera` branch. It distinguishes source-level integration from validation on a built iOS app and an Android guest.

## Current implementation

The editor is implemented in SwiftUI/SceneKit in `patches/VirtualSceneCamera.swift`. It renders a 1280x720 NV12 frame and publishes the planes through the C ABI in `patches/virtual_scene_frame_bridge.h`.

The native mailbox in `patches/virtual_scene_frame_bridge.cpp`:

- validates even NV12 dimensions and plane strides;
- bounds each plane to 64 MiB;
- keeps reusable luma/chroma vector capacity between publications;
- copies the producer's planes before the producer unlocks its CVPixelBuffer;
- serializes publication and reads under one mutex and exposes a monotonically increasing sequence.

The build workflow overlays the bridge into the pinned Kernarium `andarium-1.3` checkout. It adds a dedicated `synthetic:virtual-scene` camera profile with one back-facing camera, no RAW capability, and explicit 640x480, 1280x720 and 1920x1080 stream formats. This profile shares Kernarium's existing CameraSession implementation; it is not a new independent CameraSession backend.

For every negotiated stream size, the workflow transforms the 1280x720 scene frame through Kernarium's NV12 transformer and places the result in a bounded four-slot owner-backed frame pool. If a current scene frame is unavailable, the virtual-scene profile does not deliver the synthetic test chart as a substitute. Still capture uses the scene frame and the requested JPEG dimensions; it likewise does not silently substitute the chart.

The source is selected before camera discovery using the persisted `rabotec.virtualSceneCamera.enabled` setting. The runtime receives `synthetic:virtual-scene`, not the generic phone profile.

## Integration boundaries and known limitations

- The camera transport and session lifecycle are still provided by the upstream synthetic-camera session implementation. A fully independent `uml::platform::Camera` / `CameraSession` backend remains a future refactor if required.
- A shared main-actor SceneKit publisher owns one display link, keeps the rendered view alive while the virtual camera is enabled, clears the mailbox on disable/background, and resumes publication on foreground. Guest restart and editor reopening still require device-level validation.
- The frame pool is bounded to four outstanding output frames. If all slots are retained by downstream consumers, a frame is skipped rather than allocating without bound.
- Scene output is currently 1280x720. Other guest stream sizes are cropped/scaled from that source; upscaling beyond 1280x720 does not create additional scene detail.
- Still capture is limited to the virtual camera's advertised sizes (640x480, 1280x720 and 1920x1080). RAW capture, flash, autofocus and manual camera controls are intentionally not advertised.

## Required validation

A successful source overlay or compile is not proof that Android Camera2 receives the intended scene. Validate:

1. Xcode project formatting and Swift compilation.
2. Kernarium native compilation, including the new profile and bridge symbols.
3. Camera discovery exposes exactly one back camera with the virtual-scene identifier.
4. 640x480, 1280x720 and 1920x1080 streams all receive scene frames with correct NV12 strides and monotonic timestamps.
5. The frame owner remains alive until the delegate/consumer releases it; the four-slot pool recycles slots without tearing or unbounded allocation.
6. Still captures at each advertised size contain the same scene and fail cleanly if no scene frame is available.
7. Guest Camera2 enumeration, stream start/stop, rotation, app background/foreground, guest restart and editor dismissal/reopening.

## Build workflow

The integration is applied deterministically by `.github/workflows/build-ipa.yml` to the pinned upstream tag. The workflow currently creates an unsigned AppleDroid archive and IPA after compiling the native runtime and Swift app. No successful workflow run or device-level Camera2 validation is asserted by this document; those results must be checked from the actual GitHub Actions run and device tests.
