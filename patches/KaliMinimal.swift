import SwiftUI
import UIKit

enum KaliRootfsProfile: String, CaseIterable, Identifiable {
    case off
    case minimal
    case full

    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: return "Off"
        case .minimal: return "Minimal"
        case .full: return "Full"
        }
    }

    var sizeSummary: String {
        switch self {
        case .off: return "Disabled"
        case .minimal: return "~200 MB • CLI & web tools"
        case .full: return "~1.5 GB • Full NetHunter rootfs"
        }
    }

    var rootfsURL: String {
        switch self {
        case .off, .minimal:
            return "https://kali.download/nethunter-images/current/rootfs/kalifs-arm64-minimal.tar.xz"
        case .full:
            return "https://kali.download/nethunter-images/current/rootfs/kalifs-arm64-full.tar.xz"
        }
    }
}

/// Home-screen row for choosing Kali + Rootfs (Off / Minimal / Full) on top of Magisk Root.
struct KaliMinimalRow: View {
    @Environment(AppModel.self) private var model
    @AppStorage("rabotec.kaliMinimal.enabled") private var kaliEnabled = false
    @AppStorage("rabotec.kaliMinimal.profile") private var profileRaw = KaliRootfsProfile.off.rawValue
    @State private var setupPresented = false

    private var selectedProfile: KaliRootfsProfile {
        KaliRootfsProfile(rawValue: profileRaw) ?? (kaliEnabled ? .minimal : .off)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            OptionRow(
                title: "Kali + Rootfs",
                symbol: "terminal.fill",
                detail: selectedProfile == .off ? nil : "Requires Root (Magisk) • \(selectedProfile.sizeSummary)"
            ) {
                Toggle("Kali + Rootfs", isOn: Binding(
                    get: { selectedProfile != .off },
                    set: { enabled in
                        updateProfile(enabled ? .minimal : .off)
                    }
                ))
                .labelsHidden()
                .accessibilityIdentifier("home-kali-minimal-switch")
            }

            VStack(alignment: .leading, spacing: 6) {
                Picker("Kali Rootfs", selection: Binding(
                    get: { selectedProfile },
                    set: { updateProfile($0) }
                )) {
                    ForEach(KaliRootfsProfile.allCases) { profile in
                        Text(profile.label).tag(profile)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("home-kali-rootfs-picker")

                Text("Choose Kali + Rootfs on the Home screen before or after setup. Selecting Minimal (~200 MB) or Full (~1.5 GB) enables Magisk Root and installs Kali inside Android without bloating the IPA.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 58)
            .padding(.trailing, 4)

            if selectedProfile != .off {
                Button { setupPresented = true } label: {
                    Label("Kali + Rootfs setup & launch", systemImage: "doc.on.doc")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 58)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home-kali-minimal-guide")
            }
        }
        .onAppear {
            if kaliEnabled && profileRaw == KaliRootfsProfile.off.rawValue {
                profileRaw = KaliRootfsProfile.minimal.rawValue
            }
            if selectedProfile != .off && !model.rootOn {
                model.setRoot(true)
            }
        }
        .sheet(isPresented: $setupPresented) {
            KaliMinimalSheet()
        }
    }

    private func updateProfile(_ profile: KaliRootfsProfile) {
        profileRaw = profile.rawValue
        kaliEnabled = profile != .off
        if profile != .off && !model.rootOn {
            model.setRoot(true)
        }
    }
}

/// Interactive setup & command guide for Kali + Rootfs chroot inside the rooted Android guest.
struct KaliMinimalSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("rabotec.kaliMinimal.profile") private var profileRaw = KaliRootfsProfile.minimal.rawValue
    @State private var copiedLabel: String?

    private var profile: KaliRootfsProfile {
        let parsed = KaliRootfsProfile(rawValue: profileRaw) ?? .minimal
        return parsed == .off ? .minimal : parsed
    }

    private var installCommand: String {
        if profile == .full {
            return "su -c 'KALI_URL=\(profile.rootfsURL) curl -fsSL https://raw.githubusercontent.com/aminajafi/AppleDroid/main/scripts/install-kali-minimal.sh | KALI_URL=\(profile.rootfsURL) sh'"
        }
        return "su -c 'curl -fsSL https://raw.githubusercontent.com/aminajafi/AppleDroid/main/scripts/install-kali-minimal.sh | sh'"
    }

    private let launchCommand = "su -c /data/local/bin/kali"
    private let packagesCommand = "apt update && apt install -y nmap sqlmap ffuf python3 git"

    var body: some View {
        NavigationStack {
            List {
                Section("Selected Rootfs") {
                    Picker("Rootfs Profile", selection: Binding(
                        get: { profile },
                        set: { profileRaw = $0.rawValue }
                    )) {
                        Text("Minimal (~200 MB)").tag(KaliRootfsProfile.minimal)
                        Text("Full (~1.5 GB)").tag(KaliRootfsProfile.full)
                    }
                    .pickerStyle(.segmented)

                    Text("Installs Kali ARM64 (\(profile.sizeSummary)) into /data/local/nhsystem/kali-arm64 using Magisk Root, without increasing the AppleDroid IPA size.")
                        .font(.subheadline)
                    Text("Supports TCP/IP & VPN (tun0) tools such as nmap, sqlmap, ffuf, hydra, impacket, and Python scripts.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("iOS Sandbox Limitations") {
                    Text("Because AppleDroid runs inside the iOS sandbox (User-Mode Linux), hardware Wi-Fi Monitor Mode, packet injection, USB OTG Wi-Fi adapters, and USB HID/BadUSB are not available.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("1. Install inside rooted Android") {
                    Text(installCommand)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                    Button {
                        copy(installCommand, label: "Install command")
                    } label: {
                        Label("Copy install command", systemImage: "doc.on.doc")
                    }
                }

                Section("2. Launch Kali shell") {
                    Text(launchCommand)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                    Button {
                        copy(launchCommand, label: "Launch command")
                    } label: {
                        Label("Copy launch command", systemImage: "terminal")
                    }
                }

                Section("3. Install starter tools (inside Kali)") {
                    Text(packagesCommand)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                    Button {
                        copy(packagesCommand, label: "Packages command")
                    } label: {
                        Label("Copy apt command", systemImage: "shippingbox")
                    }
                }

                if let copiedLabel {
                    Section {
                        Text("\(copiedLabel) copied to clipboard.")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
            }
            .navigationTitle("Kali + Rootfs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func copy(_ value: String, label: String) {
        UIPasteboard.general.string = value
        copiedLabel = label
    }
}
