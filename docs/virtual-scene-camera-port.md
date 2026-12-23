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

The build workflow overlays the bridge into the pinned upstream Kernarium source checkout (release tag `andarium-1.3`; this is an upstream dependency tag, not the AppleDroid product name). It adds a dedicated `synthetic:virtual-scene` camera profile with one back-facing camera, no RAW capability, and explicit 640x480, 1280x720 and 1920x1080 stream formats. This profile shares Kernarium's existing CameraSession implementation; it is not a new independent CameraSession backend.

For every negotiated stream size, the workflow transforms the 1280x720 scene frame through Kernarium's NV12 transformer and places the result in a bounded four-slot owner-backed frame pool. If a current scene frame is unavailable, the virtual-scene profile does not deliver the synthetic test chart as a substitute. Still capture uses the scene frame and the requested JPEG dimensions; it likewise does not silently substitute the chart.

The source is selected before camera discovery using the persisted `rabotec.virtualSceneCamera.enabled` setting. The runtime receives `synthetic:virtual-scene`, not the generic phone profile.

Scene timestamps are produced with `DispatchTime.now().uptimeNanoseconds`. This is the nanosecond form of Apple's Mach absolute-time clock; the pinned Kernarium camera session uses `clock_gettime_nsec_np(CLOCK_UPTIME_RAW)`, which Apple documents as the equivalent nanosecond clock. This keeps scene-frame timestamps in the same host monotonic clock domain as `CameraSession::now()`.

## Integration boundaries and known limitations

- The camera transport and session lifecycle are still provided by the upstream synthetic-camera session implementation. A fully independent `uml::platform::Camera` / `CameraSession` backend remains a future refactor if required.
- A shared main-actor SceneKit publisher owns one display link, keeps the rendered view alive while the virtual camera is enabled, clears the mailbox on disable/background, and resumes publication on foreground. The home camera row now re-presents the scene editor after app relaunch when the setting remains enabled, so the SceneKit frame producer is mounted again. This lifecycle recovery still requires device-level validation.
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

## Android camera compatibility reference and native bridge checks

The Android Emulator's emulated camera and AOSP's Emulated Camera HWL are useful
reference implementations for camera-provider/session behavior, stream negotiation,
request processing and camera characteristics. They are not drop-in components for
AppleDroid: their transport and device integration are tied to the emulator or the
Android camera HAL environment. AppleDroid keeps its iOS-to-guest NV12 transport
and uses the AOSP implementation as a behavioral reference rather than importing
QEMU/Goldfish or replacing the existing Kernarium camera path.

The native mailbox has a focused, host-independent test in
`tests/virtual_scene_frame_bridge_test.cpp`. The
`.github/workflows/virtual-scene-camera-check.yml` workflow compiles it with
strict C++17 warnings and runs it on pull requests and pushes to this branch.
This check validates mailbox input constraints, padded NV12 strides, coherent
copying, capacity rejection, clear behavior and sequence continuity. It also
asserts that repeated reads without a new publish retain the same sequence, which
allows the camera consumer to suppress duplicate scene frames. The consumer only
advances its last-delivered sequence after a successful NV12 transform. It does not
replace an iOS/Kernarium build or Android Camera2/CameraX device-level tests.

## Compatibility scope

Camera2 and CameraX compatibility is treated as standards-based API compatibility,
not as an attempt to hide virtualization or bypass application security checks.
The supported goal is reliable camera enumeration and ordinary capture behavior
for applications using documented Android camera APIs. Unsupported hardware
features (for example RAW, autofocus, flash and manual sensor controls) must stay
unadvertised until the pipeline can actually provide them.
