// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

struct RabotecHomeGate: View {
    let hints: ScreenHints
    @AppStorage("rabotec.appledroid.onboarding.completed") private var completed = false
    var body: some View {
        if completed { HomeView(hints: hints) }
        else { RabotecOnboardingView { withAnimation(.easeInOut(duration: 0.3)) { completed = true } } }
    }
}

private struct RabotecOnboardingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var logoIsAlive = false
    let onContinue: () -> Void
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
                        OSChoiceCard(symbol: "cpu", title: "Android LineageOS", detail: "Android guest environment", status: "IN CURRENT BUILD", available: true)
                        OSChoiceCard(symbol: "shield.lefthalf.filled", title: "Kali NetHunter + RootFS", detail: "Rooted Android with Kali tools", status: "NOT AVAILABLE", available: false)
                        OSChoiceCard(symbol: "terminal", title: "Debian", detail: "Linux guest environment", status: "PLANNED", available: false)
                        OSChoiceCard(symbol: "terminal.fill", title: "Ubuntu", detail: "Linux guest environment", status: "PLANNED", available: false)
                    }.padding(.horizontal, 20)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("HOW TO USE").font(.caption.weight(.bold)).tracking(1.2)
                            .foregroundStyle(.secondary).padding(.leading, 5)
                        Label("Location: Use the map button next to Location on Home to pick a manual GPS coordinate, or clear it to use your iPhone’s live GPS.",
                              systemImage: "location.fill")
                        Label("Virtual Camera: Open Configure virtual scene under Camera, add your photos onto any wall, move/aim the camera, and turn on Use as Android camera.",
                              systemImage: "view.3d")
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
                Button(action: onContinue) {
                    HStack(spacing: 10) { Text("Continue with LineageOS"); Image(systemName: "arrow.right") }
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
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { logoIsAlive = true }
        }
    }
}
private struct OSChoiceCard: View {
    let symbol: String; let title: String; let detail: String; let status: String; let available: Bool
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
            .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(available ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.06)) }
            .opacity(available ? 1 : 0.72).accessibilityElement(children: .combine)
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
