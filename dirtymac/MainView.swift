import SwiftUI
import AppKit
import Combine

/// The default popover content — keyboard lock control. The settings
/// view replaces this within the same popover when the user opens
/// preferences.
struct MainView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var blocker: KeyboardBlocker
    @EnvironmentObject private var updates: UpdateChecker
    /// Keeping the screen on without a lock. Passed in so a test can use its own.
    @ObservedObject private var stay: ScreenStay
    @Binding var showingSettings: Bool
    @State private var confirmLockdown: Bool
    /// The confirmation before a lock longer than an hour (the mouse stays free).
    @State private var confirmLongLock: Bool
    /// The proof that Esc works, asked for before a long frozen-mouse lock.
    @StateObject private var escCheck = EscCheckModel()
    @Environment(\.locale) private var locale
    private let configurationOverride: LockConfiguration?

    /// `confirming` and `configuration` exist so the confirmation can be
    /// built in a test. The app uses the defaults: not confirming, and the
    /// stored settings.
    init(
        showingSettings: Binding<Bool>, confirming: Bool = false, confirmingLong: Bool = false,
        configuration: LockConfiguration? = nil, stay: ScreenStay = .shared
    ) {
        _showingSettings = showingSettings
        _stay = ObservedObject(wrappedValue: stay)
        _confirmLockdown = State(initialValue: confirming)
        _confirmLongLock = State(initialValue: confirmingLong)
        configurationOverride = configuration
    }

    private var lockConfiguration: LockConfiguration { configurationOverride ?? .current }

    // Secure input comes and goes with other apps, so re-check it every
    // second while the panel is open. The permission is given or taken in
    // System Settings, so it is re-read along with it and the panel follows
    // without being reopened. During a lock the blocker checks both.
    private let statusPoll = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            header

            Divider()

            // Not while the keyboard is locked: that screen is for one thing.
            if !blocker.isActive {
                UpdateNoticeView(openSettings: { showingSettings = true })
            }

            content
                .padding(.vertical, 22)
                .padding(.horizontal, 18)
                .animation(MotionPolicy.animation(.easeInOut(duration: 0.2), reduceMotion: reduceMotion), value: confirmLockdown)

            // Not while the keyboard is locked or a confirmation is open: those screens are for one thing.
            // While a lock waits to start the row keeps its place but is out of reach, so the panel
            // keeps its height through the countdown.
            if Self.showsScreenStay(isLocked: blocker.isActive, confirming: confirmLockdown || confirmLongLock) {
                let waiting = blocker.lockCountdown != nil
                ScreenStayRow(stay: stay)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 16)
                    .opacity(waiting ? 0 : 1)
                    .allowsHitTesting(!waiting)
                    .accessibilityHidden(waiting)
            }

            Divider()

            footer
        }
        // Defer the AX check so it doesn't block the popover's first
        // frame. The cached value from init renders immediately; if it
        // turns out stale, the view updates a tick later.
        .onAppear {
            // The app may have run for weeks: a reminder can have come due.
            updates.refreshReminder()
            DispatchQueue.main.async {
                blocker.refreshPermission()
                if !blocker.isActive { blocker.refreshSecureInput() }
            }
            syncEscCheck()
        }
        .onChange(of: confirmLockdown) { _, _ in syncEscCheck() }
        // Closing the panel ends a confirmation that was left open: it must
        // not wait there, with a stale pass, for the next click.
        .onReceive(NotificationCenter.default.publisher(for: .panelDidClose)) { _ in
            confirmLockdown = false
            confirmLongLock = false
            escCheck.stop()
            escCheck.reset()
        }
        .onDisappear { escCheck.stop() }
        .onReceive(statusPoll) { _ in
            if !blocker.isActive {
                blocker.refreshPermission()
                blocker.refreshSecureInput()
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            AppIconView(size: 36)

            VStack(alignment: .leading, spacing: 1) {
                Text("dirtymac")
                    .font(.headline)
                    .lineLimit(1)
                Text("Keyboard utility")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            StatusPill(isActive: blocker.isActive, elapsed: blocker.elapsedDisplay)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if Self.showsLockControl(isActive: blocker.isActive, hasPermission: blocker.hasPermission) {
            mainControl
        } else {
            permissionPrompt
        }
    }

    /// The row that keeps the screen on without a lock is there while nothing else
    /// is going on in the panel. (During a start delay it stays laid out, unseen.)
    static func showsScreenStay(isLocked: Bool, confirming: Bool) -> Bool {
        !isLocked && !confirming
    }

    /// A running lock always keeps its stop control, even if the
    /// permission was revoked meanwhile: stopping needs no permission.
    static func showsLockControl(isActive: Bool, hasPermission: Bool) -> Bool {
        isActive || hasPermission
    }

    @ViewBuilder
    private var mainControl: some View {
        if confirmLockdown {
            lockdownConfirm
        } else if confirmLongLock {
            longLockConfirm
        } else {
            lockControl
        }
    }

    private var lockControl: some View {
        VStack(spacing: 16) {
            GlassPowerButton(isActive: blocker.isActive) {
                handlePowerTap()
            }

            if blocker.isActive {
                activeStatus
            } else {
                // Both the ready text and the countdown are laid out and one
                // of them is hidden, so the panel is as tall as the larger
                // of the two in every language and does not jump when the
                // wait starts or is cancelled.
                ZStack(alignment: .top) {
                    idleStatus
                        .opacity(blocker.lockCountdown == nil ? 1 : 0)
                        .accessibilityHidden(blocker.lockCountdown != nil)
                    if let countdown = blocker.lockCountdown {
                        waitingToLock(countdown)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var activeStatus: some View {
        VStack(spacing: 5) {
            Text("Cleaning Mode Active")
                .font(.headline)

            if blocker.hasAutoUnlock {
                Label("Unlocks in \(blocker.autoUnlockRemainingDisplay)",
                      systemImage: "timer")
                    .font(.title3.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .contentTransition(MotionPolicy.numberTransition(reduceMotion: reduceMotion))
            }
            if blocker.secureInput != nil {
                // Esc can't reach the tap either; don't promise it.
                secureInputWarning
            } else {
                escHoldHint
            }
            // No app can catch this button, so nobody should find out
            // halfway through wiping the keys.
            Text("Pressing the power button ends the lock.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var idleStatus: some View {
        VStack(spacing: 5) {
            Text("Click to Lock Keyboard")
                .font(.headline)

            Text(idleCaption)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            // How long the lock will last, chosen before locking: the same setting as in Settings.
            AutoUnlockControl(style: .panel, mouseFrozen: lockConfiguration.effective.blockMouseAndTrackpad)
                .padding(.top, 6)

            // A suggestion, not a setting: a dark screen is up to the person, not to dirtymac. No icon:
            // the keep-awake row below carries the sun, and two suns side by side read as one.
            Text("Before you lock, turn the screen brightness down or off.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .padding(.horizontal, 6)

            secureInputWarning
                .padding(.top, 4)

            limitedPermissionWarning

            if let explanation = blocker.lastUnlockReason?.explanation(style: blocker.permissionStyle) {
                Label(explanation, systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
        }
    }

    /// The way out, and while Esc is held how long is left. The space is
    /// the same in every state, so the panel does not jump as the hold runs.
    private var escHoldHint: some View {
        VStack(spacing: 6) {
            ProgressView(value: escHoldProgress)
                .progressViewStyle(.linear)
                .opacity(escHoldIsRunning ? 1 : 0)
                .accessibilityHidden(!escHoldIsRunning)
            Group {
                switch blocker.escHold {
                case .idle:
                    Text("Hold Esc for 3 seconds to unlock.")
                case .holding(let remaining, _):
                    Text("Unlocking in \(remaining)…")
                        .monospacedDigit()
                case .letGo:
                    Text("Let go of Esc.")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 32, alignment: .top)
        }
        .padding(.horizontal, 24)
    }

    private var escHoldIsRunning: Bool {
        if case .idle = blocker.escHold { return false }
        return true
    }

    private var escHoldProgress: Double {
        switch blocker.escHold {
        case .idle: return 0
        case .holding(_, let progress): return progress
        case .letGo: return 1
        }
    }

    // Inline confirmation. A system .confirmationDialog can't be used
    // here: presenting it makes the MenuBarExtra popover resign key and
    // close, tearing the dialog down before its action runs. Keeping the
    // confirmation inside the popover avoids the focus loss entirely.
    private var lockdownConfirm: some View {
        let effective = lockConfiguration.effective
        return VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 36))
                .foregroundStyle(.orange)

            VStack(spacing: 6) {
                Text("Full Lockdown")
                    .font(.headline)
                Text("Your mouse and trackpad will be frozen too. To unlock: hold Esc for 3 seconds, or wait for the auto-unlock timer.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                // How long, spelled out, so nobody locks for an hour by accident.
                Text("The keyboard stays locked for \(LockConfiguration.unlockChoiceTitle(effective.autoUnlockSeconds, locale: locale)) unless you unlock it sooner.")
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // The way out that needs no keyboard, and for a lock of hours what it will cost.
            VStack(alignment: .leading, spacing: 4) {
                Label("Closing the lid or pressing the power button also ends the lock.", systemImage: "moon.zzz")
                if effective.autoUnlockSeconds > LockConfiguration.longLockAboveSeconds, effective.keepDisplayAwake {
                    Label("The screen stays on the whole time, which uses power.", systemImage: "bolt")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            if effective.requiresEscCheck {
                escCheckRow
            }

            // Full lockdown can't start while secure input is on: hold-Esc
            // would not get through, leaving only the timer as a way out.
            secureInputWarning

            HStack(spacing: 8) {
                Button("Cancel") { confirmLockdown = false }
                    .buttonStyle(.bordered)

                Button("Lock Keyboard", role: .destructive) {
                    confirmLockdown = false
                    // Passed along, not assumed: the blocker refuses a long
                    // frozen-mouse lock that was not checked.
                    blocker.beginLock(lockConfiguration, escVerified: escCheck.passed)
                }
                .buttonStyle(.borderedProminent)
                .disabled(Self.lockButtonDisabled(
                    secureInputOn: blocker.secureInput != nil,
                    requiresEscCheck: effective.requiresEscCheck,
                    escPassed: escCheck.passed
                ))
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .transition(.opacity)
    }

    /// A lock of many hours says so, when it ends and what can end it sooner, before it starts.
    private var longLockConfirm: some View {
        let effective = lockConfiguration.effective
        let now = Date()
        let end = LockConfiguration.unlockDate(from: now, seconds: effective.autoUnlockSeconds)
        return VStack(spacing: 14) {
            Image(systemName: "clock.badge.exclamationmark")
                .font(.system(size: 36))
                .symbolRenderingMode(.multicolor)
                .foregroundStyle(.orange)

            VStack(spacing: 6) {
                Text("Long Lock")
                    .font(.headline)
                Text("The keyboard stays locked for \(LockConfiguration.unlockChoiceTitle(effective.autoUnlockSeconds, locale: locale)), until \(AutoUnlockEntry.endTitle(end, now: now, locale: locale)), unless you unlock it sooner.")
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("To unlock sooner, click the menu bar icon or hold Esc for 3 seconds.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 4) {
                Label("The lock ends early if the Mac goes to sleep or the screen locks.", systemImage: "moon.zzz")
                if effective.keepDisplayAwake {
                    Label("The screen stays on the whole time, which uses power.", systemImage: "bolt")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            secureInputWarning

            HStack(spacing: 8) {
                Button("Cancel") { confirmLongLock = false }
                    .buttonStyle(.bordered)

                Button("Lock Keyboard") {
                    confirmLongLock = false
                    blocker.beginLock(lockConfiguration)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .transition(.opacity)
    }

    /// The bar fills while Esc is held, then says it works.
    @ViewBuilder
    private var escCheckRow: some View {
        VStack(spacing: 6) {
            if escCheck.passed {
                Label("Esc works. You can lock now.", systemImage: "checkmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.green)
            } else {
                ProgressView(value: escCheck.progress)
                    .progressViewStyle(.linear)
                    .accessibilityLabel("Hold Esc for 3 seconds to check that your way out works.")
                Text("Hold Esc for 3 seconds to check that your way out works.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 6)
    }

    /// Keys get past the tap while another app holds secure input.
    @ViewBuilder
    private var secureInputWarning: some View {
        if let status = blocker.secureInput {
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    if let name = status.ownerName {
                        Text("\(name) is using secure input, so macOS won't let dirtymac block keys.")
                    } else {
                        Text("Another app is using secure input, so macOS won't let dirtymac block keys.")
                    }
                    Text("Quit that app, or lock and unlock your screen, to clear it.")
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// macOS 27.3 and later, when "Choose Apps" was picked in System Settings.
    @ViewBuilder
    private var limitedPermissionWarning: some View {
        if blocker.hasLimitedPermission {
            VStack(spacing: 8) {
                Label {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("macOS gave dirtymac limited access, so some input may get through during a lock.")
                        Text(PermissionStyle.protectionOverride.hint)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)

                Button("Grant Access") { blocker.requestPermission() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            .padding(.top, 4)
        }
    }

    private var idleCaption: LocalizedStringKey {
        lockConfiguration.blockMouseAndTrackpad
            ? "Mouse and trackpad will be frozen too."
            : "Mouse and trackpad stay enabled."
    }

    /// The check listens while, and only while, a long lock is being confirmed.
    private func syncEscCheck() {
        if Self.escCheckShouldListen(confirming: confirmLockdown, configuration: lockConfiguration) {
            if !escCheck.isListening { escCheck.start() }
        } else {
            escCheck.stop()
            escCheck.reset()
        }
    }

    static func escCheckShouldListen(confirming: Bool, configuration: LockConfiguration) -> Bool {
        confirming && configuration.effective.requiresEscCheck
    }

    /// The Lock button waits for the secure-input warning to clear and, for
    /// a long frozen-mouse lock, for the Esc check.
    static func lockButtonDisabled(secureInputOn: Bool, requiresEscCheck: Bool, escPassed: Bool) -> Bool {
        secureInputOn || (requiresEscCheck && !escPassed)
    }

    /// What a click on the power button does.
    enum PowerTapAction: Equatable {
        case stop, cancelWait, confirmLockdown, confirmLongLock, beginLock
    }

    /// A click while a lock runs unlocks it, a click while the start delay
    /// counts down cancels it, otherwise it starts a lock (after the
    /// confirmation when the mouse would be frozen).
    static func powerTapAction(isActive: Bool, isWaiting: Bool, mouseLocked: Bool, longLock: Bool = false) -> PowerTapAction {
        if isActive { return .stop }
        if isWaiting { return .cancelWait }
        if mouseLocked { return .confirmLockdown }
        return longLock ? .confirmLongLock : .beginLock
    }

    private func handlePowerTap() {
        switch Self.powerTapAction(
            isActive: blocker.isActive,
            isWaiting: blocker.lockCountdown != nil,
            mouseLocked: lockConfiguration.blockMouseAndTrackpad,
            longLock: lockConfiguration.effective.requiresLongLockConfirm
        ) {
        case .stop: blocker.stop(reason: .clicked)
        case .cancelWait: blocker.cancelPendingLock()
        case .confirmLockdown: confirmLockdown = true
        case .confirmLongLock: confirmLongLock = true
        case .beginLock: blocker.beginLock(lockConfiguration)
        }
    }

    /// While the start delay runs: the seconds, and the way to call it off.
    private func waitingToLock(_ seconds: Int) -> some View {
        VStack(spacing: 6) {
            Text("Locking in \(seconds)…")
                .font(.headline)
                .monospacedDigit()
                .contentTransition(MotionPolicy.numberTransition(reduceMotion: reduceMotion))
            Button("Cancel") { blocker.cancelPendingLock() }
                .buttonStyle(.bordered)
                .controlSize(.mini)
        }
        .accessibilityElement(children: .contain)
    }

    private var permissionPrompt: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.shield")
                .font(.system(size: 32))
                .foregroundStyle(.secondary)

            VStack(spacing: 4) {
                Text(blocker.permissionStyle.requiredTitle)
                    .font(.headline)

                Text("dirtymac needs permission to intercept keyboard events while you clean.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                Button("Grant Access") {
                    blocker.requestPermission()
                }
                .buttonStyle(.borderedProminent)

                Button("Open Settings") {
                    blocker.openAccessibilitySettings()
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 2)

            Text(blocker.permissionStyle.hint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 0)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                showingSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.body)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel("Settings")

            Text(versionString)
                .font(.caption)
                .foregroundStyle(.tertiary)
                .monospacedDigit()

            Spacer()

            Button("Quit", role: .destructive) {
                blocker.stop(reason: .quit)
                NSApp.terminate(nil)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var versionString: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        return "v\(short)"
    }
}

extension UnlockReason {
    /// Locks the system ended, rather than the user, are explained in
    /// the panel until the next lock.
    func explanation(style: PermissionStyle) -> LocalizedStringKey? {
        switch self {
        case .systemSleep:
            return "The keyboard unlocked when your Mac went to sleep."
        case .screenLocked, .userSwitched:
            return "The keyboard unlocked when your screen was locked."
        case .systemSettings:
            return "The keyboard unlocked because System Settings opened."
        case .permissionRevoked:
            return style.revokedExplanation
        case .secureInput:
            return "The keyboard unlocked because another app turned on secure input."
        case .clicked, .escHeld, .autoUnlock, .quit:
            return nil
        }
    }
}

/// The texts that name the permission, for the System Settings the Mac has.
extension PermissionStyle {
    var requiredTitle: LocalizedStringKey {
        self == .accessibility ? "Accessibility Access Required" : "Permission Required"
    }

    var grantTitle: LocalizedStringKey {
        self == .accessibility ? "Grant Accessibility Access" : "Grant Access"
    }

    var reason: LocalizedStringKey {
        self == .accessibility
            ? "dirtymac needs Accessibility access to intercept keyboard events while you clean. Nothing is recorded, logged, or sent anywhere."
            : "dirtymac needs permission to intercept keyboard events while you clean. Nothing is recorded, logged, or sent anywhere."
    }

    var hint: LocalizedStringKey {
        self == .accessibility
            ? "Already switched on in System Settings? Grant Access removes the old entry so you can switch it on again."
            : "In System Settings, add dirtymac under System & App Protection Override and choose Override System Protections."
    }

    func status(granted: Bool) -> LocalizedStringKey {
        switch (self, granted) {
        case (.accessibility, true): return "Accessibility access granted"
        case (.accessibility, false): return "Accessibility access not granted yet"
        case (.protectionOverride, true): return "Permission granted"
        case (.protectionOverride, false): return "Permission not granted yet"
        }
    }

    var revokedExplanation: LocalizedStringKey {
        self == .accessibility
            ? "The keyboard unlocked because Accessibility access was turned off."
            : "The keyboard unlocked because the permission was turned off."
    }
}
