#!/usr/bin/env python3
"""Static guardrails for the virtual-scene camera overlay and lifecycle."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = (ROOT / ".github/workflows/build-ipa.yml").read_text(encoding="utf-8")
SWIFT = (ROOT / "patches/VirtualSceneCamera.swift").read_text(encoding="utf-8")
HEADER = (ROOT / "patches/virtual_scene_frame_bridge.h").read_text(encoding="utf-8")
BRIDGE = (ROOT / "patches/virtual_scene_frame_bridge.cpp").read_text(encoding="utf-8")
DOCS = (ROOT / "docs/virtual-scene-camera-port.md").read_text(encoding="utf-8")

checks = {
    "bridge header staged into both camera source trees":
        WORKFLOW.count('cp "$GITHUB_WORKSPACE/patches/virtual_scene_frame_bridge.h"') == 2,
    "bridge implementation staged into synthetic camera tree":
        'cp "$GITHUB_WORKSPACE/patches/virtual_scene_frame_bridge.cpp" source/darwin/platform/synthetic_camera/virtual_scene_frame_bridge.cpp' in WORKFLOW,
    "dedicated virtual-scene source parsed by guest runtime":
        'synthetic:virtual-scene' in WORKFLOW and 'RabotecVirtualScene1,1' in WORKFLOW,
    "virtual camera selected before camera reserve planning":
        'cameraReservePlan(for policy: MemoryPolicy' in WORKFLOW and 'setenv("RABOTEC_VIRTUAL_SCENE_CAMERA", "1", 1)' in WORKFLOW,
    "three guest stream sizes and still sizes declared":
        all(token in WORKFLOW for token in ('format(640, 480, 30', 'format(1280, 720, 30', 'format(1920, 1080, 30', '{640, 480}', '{1280, 720}', '{1920, 1080}')),
    "stale scene sequences are suppressed":
        "lastSceneSequence" in WORKFLOW and "sequence > lastSceneSequence" in WORKFLOW,
    "frame pool is bounded":
        "slots.size() >= 4" in WORKFLOW,
    "scene frames are not replaced with the synthetic chart":
        "must never leak the synthetic test chart" in WORKFLOW,
    "still capture is sourced from the scene frame":
        "encodeSyntheticJpeg" in WORKFLOW and "sceneSource" in WORKFLOW,
    "Swift producer publishes NV12 frames":
        "publishVirtualSceneNV12(" in SWIFT and "DispatchTime.now().uptimeNanoseconds" in SWIFT,
    "Swift producer clears and resumes on app lifecycle":
        all(token in SWIFT for token in ("applicationDidEnterBackground", "applicationWillEnterForeground", "clearVirtualSceneFrames()")),
    "C ABI exposes publish, copy, sequence and clear":
        all(token in HEADER for token in ("kernarium_virtual_scene_publish_nv12", "kernarium_virtual_scene_copy_latest_nv12", "kernarium_virtual_scene_frame_sequence", "kernarium_virtual_scene_clear_frames")),
    "mailbox validates bounded NV12 plane sizes":
        "64u * 1024u * 1024u" in BRIDGE and "std::lock_guard lock(frameMutex)" in BRIDGE,
    "documentation does not claim device validation":
        "device-level Camera2 validation" in DOCS and "No successful workflow run or device-level Camera2 validation is asserted" in DOCS,
}

failed = [name for name, passed in checks.items() if not passed]
for name, passed in checks.items():
    print(("PASS " if passed else "FAIL ") + name)
if failed:
    raise SystemExit(f"{len(failed)} virtual-scene structural check(s) failed")
print(f"All {len(checks)} virtual-scene structural checks passed")
