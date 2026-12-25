# RABOTEC AppleDroid

**Your iPhone. Your Systems.**

RABOTEC AppleDroid is an independent iOS application project exploring Android guest environments on supported iPhone devices. The first planned guest system is based on **LineageOS**.

AppleDroid is an independent RABOTEC product with its own product identity, application bundle identifier, build pipeline, and roadmap. It integrates selected components from the upstream Kernarium runtime while maintaining a separate AppleDroid application experience.

> **Project status:** Early development. Features described in the roadmap are planned and must not be considered available until implemented and tested.

## Product direction

- A dedicated AppleDroid iOS application.
- LineageOS as the initial built-in guest operating system.
- A modular guest-management architecture.
- A future OS catalog and user-importable compatible system images.
- One active guest runtime at a time, with the ability to manage multiple installed guest environments over time.

## Virtual Scene Camera

AppleDroid includes a pre-boot **Back Camera Source** selector on the Home screen before starting Android:

- **iPhone Camera:** Passes the iPhone's physical back and front cameras to the Android guest.
- **Virtual Scene:** Routes the built-in 3D SceneKit editor (`Configure virtual scene`) to Android's **back camera** (640x480, 1280x720, and 1920x1080 NV12 streams + still capture), while keeping the **front camera** connected to the iPhone's real front camera.

> **Important:** Select your desired camera source **before** starting the Android guest. Android's camera HAL layout and `CameraCharacteristics` are composed at boot; changing the camera source while Android is running requires restarting the guest to take effect.

See [docs/virtual-scene-camera-port.md](docs/virtual-scene-camera-port.md) for architecture and integration details.

## Kali Linux (Minimal)

AppleDroid includes an optional **Kali Linux (Minimal)** toggle in the Root section on the Home screen:

- Automatically requests **Root (Magisk)** and keeps the IPA size unchanged by installing `kalifs-arm64-minimal` (~200 MB) into `/data/local/nhsystem/kali-arm64` on demand via [scripts/install-kali-minimal.sh](scripts/install-kali-minimal.sh).
- Supports CLI, web, and TCP/IP or VPN (`tun0`) tools (`nmap`, `sqlmap`, `ffuf`, `python3`, etc.).
- **iOS Sandbox Limitation:** Hardware Wi-Fi monitor mode, packet injection, USB OTG Wi-Fi adapters, and USB HID/BadUSB are not available inside the iOS User-Mode Linux sandbox.

## Roadmap

1. Establish an independent AppleDroid build and release pipeline.
2. Integrate and validate the initial LineageOS guest.
3. Implement guest lifecycle and storage management.
4. Design a versioned OS manifest and compatible-image import workflow.
5. Explore Android-based Kali NetHunter integration.
6. Evaluate additional guest environments such as Debian and Ubuntu.

## Engineering principles

- Keep the iOS host application separate from guest operating-system data.
- Validate imported images and verify downloaded artifacts with cryptographic hashes.
- Make compatibility requirements explicit; not every Android/Linux image can run on every device or runtime.
- Treat security, data isolation, resource limits, recoverability, and reproducible builds as first-class requirements.

## Credits and licensing

**ReBuild By: Amin Najafi**  
**GitHub:** https://github.com/aminajafi/AppleDroid  
**RABOTEC** — https://rabotec.ir

AppleDroid is an independent project and is not affiliated with or endorsed by Apple, Google, LineageOS, or the Kali Linux project.

AppleDroid incorporates components from the upstream Kernarium codebase. Preserve all applicable upstream copyright notices and comply with the upstream **GNU GPL v2** license and all third-party component licenses. See [LICENSE](LICENSE).
