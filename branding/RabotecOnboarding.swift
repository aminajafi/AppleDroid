// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

private enum RabotecEnvironmentChoice {
    case lineage
    case kali
}

struct RabotecHomeGate: View {
    let hints: ScreenHints
    @AppStorage("rabotec.appledroid.onboarding.completed") private var completed = false
    @AppStorage("rabotec.appledroid.installReported") private var installReported = false
    @AppStorage("rabotec.appledroid.installId") private var installId = ""

    var body: some View {
        Group {
            if completed { HomeView(hints: hints) }
            else { RabotecOnboardingView { withAnimation(.easeInOut(duration: 0.3)) { completed = true } } }
        }
        .task { await reportInstallIfNeeded() }
    }

    private func reportInstallIfNeeded() async {
        guard !installReported else { return }
        if installId.isEmpty {
            installId = UUID().uuidString.lowercased()
        }
        guard let url = URL(string: "https://rabotec.ir/appi/appledroid-install.php") else { return }
        let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
        let build = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "1"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "id": installId,
            "version": "\(version) (\(build))",
        ])
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                installReported = true
            }
        } catch {
            // Offline or unreachable; will retry once on a future launch with the same installId.
        }
    }
}

private struct RabotecOnboardingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @AppStorage("rabotec.kaliMinimal.enabled") private var kaliEnabled = false
    @AppStorage("rabotec.kaliMinimal.profile") private var kaliProfile = "off"
    @State private var selected: RabotecEnvironmentChoice = .lineage
    @State private var logoIsAlive = false
    let onContinue: () -> Void

    private let debianRequestURL = URL(string: "https://github.com/aminajafi/AppleDroid/issues/new?title=Request%3A+Debian+Guest+Environment&body=I+would+like+to+request+Debian+Linux+guest+support+in+RABOTEC+AppleDroid.")!
    private let ubuntuRequestURL = URL(string: "https://github.com/aminajafi/AppleDroid/issues/new?title=Request%3A+Ubuntu+Guest+Environment&body=I+would+like+to+request+Ubuntu+Linux+guest+support+in+RABOTEC+AppleDroid.")!

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            RadialGradient(colors: [Color(red: 0.42, green: 0.88, blue: 0.02).opacity(0.18), .clear],
                           center: .top, startRadius: 24, endRadius: 440).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 26) {
                    Spacer(minLength: 30)
                    RabotecBrandMark(animated: logoIsAlive).frame(width: 156, height: 156)
                    VStack(spacing: 7) {
                        Text("RABOTEC").font(.system(size: 30, weight: .black, design: .rounded)).tracking(3.2)
                        Text("AppleDroid").font(.system(size: 21, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(red: 0.35, green: 0.76, blue: 0.02))
                        Text("YOUR IPHONE. YOUR SYSTEMS.").font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(2).foregroundStyle(.secondary)
                    }
                    VStack(spacing: 10) {
                        Text("A new way to run Android on iPhone").font(.title3.weight(.bold)).multilineTextAlignment(.center)
                        Text("Run Android in a dedicated guest environment on your iPhone. More environments will become available in future releases.")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }.padding(.horizontal, 22)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("CHOOSE YOUR ENVIRONMENT").font(.caption.weight(.bold)).tracking(1.2)
                            .foregroundStyle(.secondary).padding(.leading, 5)
                        Button { selected = .lineage } label: {
                            OSChoiceCard(
                                symbol: "cpu",
                                title: "Android LineageOS",
                                detail: "Android guest environment",
                                status: "IN CURRENT BUILD",
                                available: true,
                                selected: selected == .lineage
                            )
                        }
                        .buttonStyle(.plain)

                        Button { selected = .kali } label: {
                            OSChoiceCard(
                                symbol: "shield.lefthalf.filled",
                                title: "Kali NetHunter + RootFS",
                                detail: "Rooted Android with Kali Minimal (~200 MB)",
                                status: "MINIMAL ROOTFS",
                                available: true,
                                selected: selected == .kali
                            )
                        }
                        .buttonStyle(.plain)

                        Button { openURL(debianRequestURL) } label: {
                            OSChoiceCard(
                                symbol: "terminal",
                                title: "Debian",
                                detail: "Linux guest environment",
                                status: "REQUEST ->",
                                available: false,
                                selected: false
                            )
                        }
                        .buttonStyle(.plain)

                        Button { openURL(ubuntuRequestURL) } label: {
                            OSChoiceCard(
                                symbol: "terminal.fill",
                                title: "Ubuntu",
                                detail: "Linux guest environment",
                                status: "REQUEST ->",
                                available: false,
                                selected: false
                            )
                        }
                        .buttonStyle(.plain)
                    }.padding(.horizontal, 20)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("HOW TO USE").font(.caption.weight(.bold)).tracking(1.2)
                            .foregroundStyle(.secondary).padding(.leading, 5)
                        Label("Location: Use the map button next to Location on Home to pick a manual GPS coordinate, or clear it to use your iPhone’s live GPS.",
                              systemImage: "location.fill")
                        Label("Virtual Camera: Pick Virtual Scene under Camera before booting, open Configure virtual scene, and place photos on any wall.",
                              systemImage: "view.3d")
                        Label("Kali + RootFS: Enables Magisk Root and provides the Kali Minimal (~200 MB) setup commands under Root on Home.",
                              systemImage: "terminal.fill")
                        Label("For smoother performance, run one guest operating system at a time. Installed environments can be managed separately.",
                              systemImage: "speedometer")
                    }
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18)).padding(.horizontal, 20)
                    VStack(spacing: 6) {
                        Text("RABOTEC AppleDroid").font(.caption.weight(.semibold))
                        Text("Company: RABOTEC · ReBuild By Amin Najafi").font(.caption2).foregroundStyle(.secondary)
                        Link(destination: URL(string: "https://github.com/aminajafi/AppleDroid")!) {
                            Label("GitHub Repository", systemImage: "chevron.left.forwardslash.chevron.right")
                                .font(.caption2.weight(.medium))
                        }
                    }.padding(.bottom, 16)
                }.frame(maxWidth: 520).frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    if selected == .kali {
                        kaliEnabled = true
                        kaliProfile = "minimal"
                    } else {
                        kaliEnabled = false
                        kaliProfile = "off"
                    }
                    onContinue()
                } label: {
                    HStack(spacing: 10) {
                        Text(selected == .kali ? "Continue with Kali + RootFS" : "Continue with LineageOS")
                        Image(systemName: "arrow.right")
                    }
                    .font(.body.weight(.semibold)).frame(maxWidth: .infinity).frame(height: 52)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.34, green: 0.76, blue: 0.02))
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .background(.bar)
            }
        }.statusBarHidden(false).onAppear {
            if kaliEnabled { selected = .kali }
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { logoIsAlive = true }
        }
    }
}
private struct OSChoiceCard: View {
    let symbol: String; let title: String; let detail: String; let status: String; let available: Bool; let selected: Bool
    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: symbol).font(.system(size: 22, weight: .semibold))
                .foregroundStyle(available ? Color.accentColor : Color.secondary).frame(width: 46, height: 46)
                .background((available ? Color.accentColor : Color.secondary).opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            Text(status).font(.system(size: 9, weight: .bold, design: .rounded)).tracking(0.4)
                .foregroundStyle(available ? Color.accentColor : Color.secondary)
                .multilineTextAlignment(.trailing).frame(maxWidth: 104, alignment: .trailing)
        }.padding(13).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 19))
            .overlay {
                RoundedRectangle(cornerRadius: 19).strokeBorder(
                    selected ? Color.accentColor : (available ? Color.accentColor.opacity(0.25) : Color.primary.opacity(0.06)),
                    lineWidth: selected ? 2 : 1
                )
            }
            .opacity(available ? 1 : 0.78).accessibilityElement(children: .combine)
    }
}
private struct RabotecBrandMark: View {
    @Environment(\.colorScheme) private var colorScheme
    let animated: Bool
    var body: some View {
        Image(colorScheme == .dark ? "RabotecBrandMarkMono" : "RabotecBrandLogo")
            .resizable().scaledToFit()
            .scaleEffect(animated ? 1.025 : 0.985)
            .shadow(color: Color(red: 0.36, green: 0.82, blue: 0.02).opacity(0.22), radius: animated ? 20 : 10, y: 6)
            .accessibilityLabel("RABOTEC AppleDroid")
    }
}
