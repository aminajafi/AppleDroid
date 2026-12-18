// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI

/// The first-run product introduction. The existing guest home remains intact
/// and is shown after the user completes this short introduction.
struct RabotecHomeGate: View {
    let hints: ScreenHints
    @AppStorage("rabotec.appledroid.onboarding.completed") private var completed = false

    var body: some View {
        if completed {
            HomeView(hints: hints)
        } else {
            RabotecOnboardingView {
                withAnimation(.easeInOut(duration: 0.3)) {
                    completed = true
                }
            }
        }
    }
}

private struct RabotecOnboardingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var logoIsAlive = false
    let onContinue: () -> Void

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            RadialGradient(
                colors: [Color.accentColor.opacity(0.20), .clear],
                center: .top,
                startRadius: 24,
                endRadius: 440
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 26) {
                    Spacer(minLength: 30)

                    RabotecBrandMark(animated: logoIsAlive)
                        .frame(width: 132, height: 132)
                        .padding(.bottom, 4)

                    VStack(spacing: 7) {
                        Text("RABOTEC")
                            .font(.system(size: 30, weight: .black, design: .rounded))
                            .tracking(3.2)
                        Text("AppleDroid")
                            .font(.system(size: 21, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.accentColor)
                        Text("YOUR IPHONE. YOUR SYSTEMS.")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(2.0)
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 10) {
                        Text("A new way to run Android on iPhone")
                            .font(.title3.weight(.bold))
                            .multilineTextAlignment(.center)
                        Text("Choose and manage a guest operating environment on your iPhone. The app keeps its core lightweight while system images and additional environments can be introduced separately as the platform evolves.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 22)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("CHOOSE YOUR ENVIRONMENT")
                            .font(.caption.weight(.bold))
                            .tracking(1.2)
                            .foregroundStyle(.secondary)
                            .padding(.leading, 5)

                        OSChoiceCard(
                            symbol: "cpu",
                            title: "Android LineageOS",
                            detail: "Android guest environment",
                            status: "IN CURRENT BUILD",
                            available: true
                        )

                        OSChoiceCard(
                            symbol: "shield.lefthalf.filled",
                            title: "Kali NetHunter + RootFS",
                            detail: "Rooted Android with Kali tools",
                            status: "NOT INTEGRATED YET",
                            available: false
                        )

                        OSChoiceCard(
                            symbol: "terminal",
                            title: "Debian",
                            detail: "Linux guest environment",
                            status: "COMING SOON",
                            available: false
                        )

                        OSChoiceCard(
                            symbol: "terminal.fill",
                            title: "Ubuntu",
                            detail: "Linux guest environment",
                            status: "COMING SOON",
                            available: false
                        )
                    }
                    .padding(.horizontal, 20)

                    Label(
                        "For smoother performance, run one guest operating system at a time. Installed environments can be managed separately.",
                        systemImage: "speedometer"
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
                    .padding(.horizontal, 20)

                    Button(action: onContinue) {
                        HStack(spacing: 10) {
                            Text("Continue with LineageOS")
                            Image(systemName: "arrow.right")
                        }
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.horizontal, 20)

                    VStack(spacing: 4) {
                        Text("RABOTEC AppleDroid")
                            .font(.caption.weight(.semibold))
                        Text("ReBuild By: Amin Najafi")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 28)
                }
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
        }
        .statusBarHidden(false)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                logoIsAlive = true
            }
        }
    }
}

private struct OSChoiceCard: View {
    let symbol: String
    let title: String
    let detail: String
    let status: String
    let available: Bool

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(available ? Color.accentColor : Color.secondary)
                .frame(width: 46, height: 46)
                .background(
                    (available ? Color.accentColor : Color.secondary).opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 13)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 6)

            Text(status)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(0.4)
                .foregroundStyle(available ? Color.accentColor : Color.secondary)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 104, alignment: .trailing)
        }
        .padding(13)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 19))
        .overlay {
            RoundedRectangle(cornerRadius: 19)
                .strokeBorder(available ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.06))
        }
        .opacity(available ? 1 : 0.72)
        .accessibilityElement(children: .combine)
    }
}

private struct RabotecBrandMark: View {
    let animated: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.accentColor.opacity(0.20), lineWidth: 1.5)
                .padding(3)
                .scaleEffect(animated ? 1.04 : 0.92)

            Circle()
                .trim(from: 0.08, to: 0.92)
                .stroke(
                    AngularGradient(
                        colors: [Color.accentColor.opacity(0.18), Color.accentColor, Color.accentColor.opacity(0.35)],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                )
                .rotationEffect(.degrees(animated ? 28 : -18))
                .padding(13)

            RoundedRectangle(cornerRadius: 27)
                .fill(
                    LinearGradient(
                        colors: [Color.accentColor, Color.accentColor.opacity(0.68)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 76, height: 76)
                .shadow(color: Color.accentColor.opacity(0.30), radius: animated ? 22 : 12, y: 7)
                .rotationEffect(.degrees(animated ? 4 : -3))

            Image(systemName: "cpu")
                .font(.system(size: 38, weight: .medium))
                .foregroundStyle(.white)
                .symbolRenderingMode(.hierarchical)
                .scaleEffect(animated ? 1.04 : 0.96)
        }
        .accessibilityLabel("RABOTEC AppleDroid")
    }
}
