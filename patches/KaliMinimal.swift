import SwiftUI
import UIKit

/// Home-screen row for enabling and setting up Kali Linux (Minimal) on top of Magisk Root.
struct KaliMinimalRow: View {
    @Environment(AppModel.self) private var model
    @AppStorage("rabotec.kaliMinimal.enabled") private var kaliEnabled = false
    @State private var setupPresented = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            OptionRow(
                title: "Kali Linux (Minimal)",
                symbol: "terminal.fill",
                detail: kaliEnabled ? "Requires Root (Magisk) • ~200 MB in guest" : nil
            ) {
                Toggle("Kali Linux (Minimal)", isOn: Binding(
                    get: { kaliEnabled },
                    set: { enabled in
                        kaliEnabled = enabled
                        if enabled && !model.rootOn {
                            model.setRoot(true)
                        }
                    }
                ))
                .labelsHidden()
                .accessibilityIdentifier("home-kali-minimal-switch")
            }

            if kaliEnabled {
                Button { setupPresented = true } label: {
                    Label("Kali setup & launch commands", systemImage: "doc.on.doc")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 58)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home-kali-minimal-guide")
            }
        }
        .sheet(isPresented: $setupPresented) {
            KaliMinimalSheet()
        }
    }
}

/// Interactive setup & command guide for Kali Linux (Minimal) chroot inside the rooted Android guest.
struct KaliMinimalSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var copiedLabel: String?

    private let installCommand = "su -c 'curl -fsSL https://raw.githubusercontent.com/aminajafi/AppleDroid/main/scripts/install-kali-minimal.sh | sh'"
    private let launchCommand = "su -c /data/local/bin/kali"
    private let packagesCommand = "apt update && apt install -y nmap sqlmap ffuf python3 git"

    var body: some View {
        NavigationStack {
            List {
                Section("What is included") {
                    Text("Installs Kali ARM64 Minimal (~200 MB) into /data/local/nhsystem/kali-arm64 using Magisk Root, without increasing the AppleDroid IPA size.")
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
            .navigationTitle("Kali Linux (Minimal)")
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
