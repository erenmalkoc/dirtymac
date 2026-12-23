import SwiftUI
import Combine

/// First-launch guided setup. Three steps: welcome, Accessibility
/// permission (with live status), and a short how-to. Hosted in an
/// AppKit-managed window by AppDelegate.
struct OnboardingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var blocker: KeyboardBlocker

    /// Called when the user finishes or skips. AppDelegate persists the
    /// "hasOnboarded" flag and closes the window.
    var onFinish: () -> Void

    @State private var step: Step
    /// Offered on by default — a cleaning tool is only handy if it's
    /// already running when the crumbs land. Applied on Done only; when
    /// the screen is reopened from Settings it shows the real state.
    @State private var launchAtLogin = LaunchAtLogin.wasOffered ? LaunchAtLogin.isEnabled : true

    init(step: Step = .welcome, onFinish: @escaping () -> Void) {
        _step = State(initialValue: step)
        self.onFinish = onFinish
    }

    enum Step: Int, CaseIterable {
        case welcome, permission, ready
    }

    // Re-check permission once a second while the permission step is
    // shown — the user grants it outside the app (system prompt or
    // System Settings), so we poll to reflect it live.
    private let pollTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 36)
                .padding(.top, 44)

            footer
                .padding(.horizontal, 28)
                .padding(.vertical, 22)
        }
        .frame(width: 460, height: 560)
        .background(.background)
        .onReceive(pollTimer) { _ in
            if step == .permission { blocker.refreshPermission() }
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch step {
        case .welcome:     welcomeStep
        case .permission:  permissionStep
        case .ready:       readyStep
        }
    }

    private var welcomeStep: some View {
        VStack(spacing: 18) {
            AppIconView(size: 84)

            VStack(spacing: 8) {
                Text("Welcome to dirtymac")
                    .font(.title).fontWeight(.semibold)

                Text("A menu bar utility that locks your keyboard so you can clean it — without typing nonsense or launching apps.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Label("dirtymac lives in your menu bar, up here.", systemImage: "arrow.up.forward")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(.regularMaterial, in: .capsule)
                .overlay(Capsule().strokeBorder(.separator.opacity(0.4), lineWidth: 0.5))
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
    }

    private var permissionStep: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.shield")
                .font(.system(size: 52))
                .foregroundStyle(.tint)

            VStack(spacing: 8) {
                Text(blocker.permissionStyle.grantTitle)
                    .font(.title2).fontWeight(.semibold)

                Text(blocker.permissionStyle.reason)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            statusRow
                .padding(.top, 2)

            HStack(spacing: 10) {
                Button("Grant Access") { blocker.requestPermission() }
                    .buttonStyle(.borderedProminent)

                Button("Open Settings") { blocker.openAccessibilitySettings() }
                    .buttonStyle(.bordered)
            }
            .padding(.top, 2)

            Text(blocker.permissionStyle.hint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
        }
        .frame(maxWidth: .infinity)
    }

    /// Access to chosen apps only does not tick the box.
    private var fullyGranted: Bool { blocker.hasPermission && !blocker.hasLimitedPermission }

    private var statusRow: some View {
        HStack(spacing: 8) {
            Image(systemName: fullyGranted ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(fullyGranted ? .green : .secondary)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))

            Text(blocker.permissionStyle.status(granted: fullyGranted))
                .font(.callout)
                .foregroundStyle(fullyGranted ? .primary : .secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.regularMaterial, in: .capsule)
        .overlay(Capsule().strokeBorder(.separator.opacity(0.4), lineWidth: 0.5))
        .animation(MotionPolicy.animation(.easeInOut(duration: 0.25), reduceMotion: reduceMotion), value: fullyGranted)
    }

    private var readyStep: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 52))
                .foregroundStyle(.green)

            Text("You're all set")
                .font(.title2).fontWeight(.semibold)

            VStack(alignment: .leading, spacing: 14) {
                tip("1", "menubar.rectangle", "Click the dirtymac icon in your menu bar.")
                tip("2", "power", "Press the power button to lock the keyboard.")
                if LockConfiguration.current.blockMouseAndTrackpad {
                    tip("3", "cursorarrow.rays", "Mouse will be frozen. Hold Esc for 3s to force unlock.")
                } else {
                    tip("3", "cursorarrow.rays", "Mouse and trackpad keep working — click the icon again to unlock.")
                }
                if HotKeyPreset.current != .off {
                    tip("4", "command", "Press \(HotKeyPreset.current.symbols) in any app to open dirtymac.")
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: .rect(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(.separator.opacity(0.4), lineWidth: 0.5)
            )
            .padding(.top, 4)

            Toggle("Open dirtymac at login", isOn: $launchAtLogin)
                .toggleStyle(.checkbox)
                .font(.callout)
        }
        .frame(maxWidth: .infinity)
    }

    private func tip(_ number: String, _ icon: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.tint)
                .frame(width: 24, alignment: .center)

            Text(text)
                .font(.callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            if step != .welcome {
                Button {
                    withAnimation(MotionPolicy.animation(.easeInOut(duration: 0.2), reduceMotion: reduceMotion)) {
                        step = Step(rawValue: step.rawValue - 1) ?? .welcome
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.medium))
                        .frame(width: 28, height: 28)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
            }

            Spacer()

            ProgressDots(count: Step.allCases.count, index: step.rawValue)

            Spacer()

            Button(primaryTitle) { advance() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
        }
    }

    private var primaryTitle: LocalizedStringKey {
        switch step {
        case .welcome:    "Get Started"
        case .permission: fullyGranted ? "Continue" : "Skip for Now"
        case .ready:      "Done"
        }
    }

    private func advance() {
        switch step {
        case .welcome:
            withAnimation(MotionPolicy.animation(.easeInOut(duration: 0.2), reduceMotion: reduceMotion)) { step = .permission }
        case .permission:
            withAnimation(MotionPolicy.animation(.easeInOut(duration: 0.2), reduceMotion: reduceMotion)) { step = .ready }
        case .ready:
            LaunchAtLogin.set(launchAtLogin)
            LaunchAtLogin.markOffered()
            onFinish()
        }
    }
}

// MARK: - Progress Dots

private struct ProgressDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var count: Int
    var index: Int

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<count, id: \.self) { i in
                Circle()
                    .fill(i == index ? Color.primary : Color.secondary.opacity(0.3))
                    .frame(width: 6, height: 6)
                    .animation(MotionPolicy.animation(.easeInOut(duration: 0.2), reduceMotion: reduceMotion), value: index)
            }
        }
    }
}

#Preview {
    OnboardingView(onFinish: {})
        .environmentObject(KeyboardBlocker())
}
