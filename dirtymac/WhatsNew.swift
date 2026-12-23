import SwiftUI

// MARK: - Release notes

/// One user-facing change, as shown in the What's New window. Keep these
/// short and about what the user can now do — the CHANGELOG carries the
/// engineering detail.
struct ReleaseNoteItem: Identifiable {
    let id = UUID()
    let systemImage: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
}

struct ReleaseNote: Identifiable {
    /// Marketing version (CFBundleShortVersionString) this entry ships in.
    let version: String
    let items: [ReleaseNoteItem]

    var id: String { version }
}

enum WhatsNew {
    static let lastSeenKey = "whatsNewLastSeenVersion"

    /// Newest first. Add an entry here in the same commit that bumps
    /// MARKETING_VERSION for a release with user-visible changes; a
    /// release without an entry shows no window to people who saw the
    /// one before it.
    static let catalog: [ReleaseNote] = [
        ReleaseNote(version: "1.6.0", items: [
            ReleaseNoteItem(
                systemImage: "arrow.down.circle",
                title: "Update from the panel",
                detail: "When a new version is out, press Update. dirtymac downloads it, installs it and reopens."
            ),
        ]),
        ReleaseNote(version: "1.5.3", items: [
            ReleaseNoteItem(
                systemImage: "lock.shield",
                title: "Ready for macOS 27.3",
                detail: "macOS 27.3 moved the permission dirtymac needs. The panel now shows the new place and tells you when the access is too limited."
            ),
            ReleaseNoteItem(
                systemImage: "cursorarrow.slash",
                title: "Mouse lock in both modes",
                detail: "Block mouse & trackpad now works in Basic mode as well. Turn it on in Settings."
            ),
            ReleaseNoteItem(
                systemImage: "speaker.wave.2",
                title: "New sounds",
                detail: "Locking, counting down and unlocking have soft sounds of their own. Turn them off in Settings."
            ),
        ]),
        ReleaseNote(version: "1.5.1", items: [
            ReleaseNoteItem(
                systemImage: "sun.min",
                title: "Dim before you lock",
                detail: "The panel now suggests turning the screen brightness down or off first. The white and black screen from 1.5.0 is gone."
            ),
        ]),
        ReleaseNote(version: "1.5.0", items: [
            ReleaseNoteItem(
                systemImage: "sun.max",
                title: "Keep the screen awake",
                detail: "Choose 15 minutes up to 8 hours in the panel or the right-click menu. The screen stays on, with nothing locked."
            ),
        ]),
        ReleaseNote(version: "1.4.0", items: [
            ReleaseNoteItem(
                systemImage: "arrow.triangle.2.circlepath",
                title: "Update checks",
                detail: "dirtymac stays offline unless you turn on update checks in Settings. Then it tells you when a new version is out."
            ),
        ]),
        ReleaseNote(version: "1.3.0", items: [
            ReleaseNoteItem(
                systemImage: "exclamationmark.shield",
                title: "Secure input warning",
                detail: "dirtymac now tells you when a password field or Terminal keeps it from blocking keys."
            ),
            ReleaseNoteItem(
                systemImage: "lock.open",
                title: "Safer unlocking",
                detail: "The lock ends when your Mac sleeps or locks, and holding Esc unlocks once you let go."
            ),
            ReleaseNoteItem(
                systemImage: "speaker.wave.2",
                title: "Sound cues",
                detail: "Hear when the keyboard locks, while you hold Esc and before it unlocks. Turn them off in Settings."
            ),
            ReleaseNoteItem(
                systemImage: "sparkles",
                title: "New icon",
                detail: "A fresh keycap icon, and a menu bar glyph that turns red while the keyboard is locked."
            ),
        ]),
        ReleaseNote(version: "1.2.0", items: [
            ReleaseNoteItem(
                systemImage: "command",
                title: "Global shortcut",
                detail: "Open dirtymac from any app with ⌃⌥⌘K. Pick another combination or turn it off in Settings."
            ),
            ReleaseNoteItem(
                systemImage: "magnifyingglass",
                title: "Spotlight and Shortcuts",
                detail: "Search for “Lock keyboard” in Spotlight or add it to a shortcut. It works even when dirtymac isn't running."
            ),
            ReleaseNoteItem(
                systemImage: "power",
                title: "Open at login",
                detail: "dirtymac can start with your Mac, so it's always one shortcut away."
            ),
            ReleaseNoteItem(
                systemImage: "sparkles",
                title: "What's New",
                detail: "This window appears once after each update so you never miss a change."
            ),
        ]),
    ]

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    /// Entries to show after an update: everything newer than the last
    /// version the user saw, up to the running one — so skipping a
    /// release doesn't hide its notes.
    ///
    /// `lastSeen == nil` means the user predates this window. They get the
    /// newest entry up to the running version only; replaying the whole
    /// history at them would be noise. That entry need not be the running
    /// version's own: a patch release has none, and looking for an exact
    /// match showed people coming from 1.1.x nothing on 1.3.1.
    static func notesToShow(
        current: String,
        lastSeen: String?,
        catalog: [ReleaseNote] = catalog
    ) -> [ReleaseNote] {
        let upToCurrent = catalog.filter { compare($0.version, current) != .orderedDescending }
        guard let lastSeen else {
            let newest = upToCurrent.max { compare($0.version, $1.version) == .orderedAscending }
            return newest.map { [$0] } ?? []
        }
        return upToCurrent
            .filter { compare($0.version, lastSeen) == .orderedDescending }
            .sorted { compare($0.version, $1.version) == .orderedDescending }
    }

    /// Every entry up to the running version, newest first — for opening
    /// the window by hand from Settings.
    static func allNotes(current: String, catalog: [ReleaseNote] = catalog) -> [ReleaseNote] {
        catalog
            .filter { compare($0.version, current) != .orderedDescending }
            .sorted { compare($0.version, $1.version) == .orderedDescending }
    }

    /// Numeric dotted-version comparison: "1.10.0" > "1.9.2", and missing
    /// components count as zero ("1.2" == "1.2.0").
    nonisolated static func compare(_ a: String, _ b: String) -> ComparisonResult {
        let lhs = a.split(separator: ".").map { Int($0) ?? 0 }
        let rhs = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(lhs.count, rhs.count) {
            let l = i < lhs.count ? lhs[i] : 0
            let r = i < rhs.count ? rhs[i] : 0
            if l != r { return l < r ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }

    static var lastSeenVersion: String? {
        UserDefaults.standard.string(forKey: lastSeenKey)
    }

    static func markCurrentSeen() {
        UserDefaults.standard.set(currentVersion, forKey: lastSeenKey)
    }
}

// MARK: - View

struct WhatsNewView: View {
    let notes: [ReleaseNote]
    /// Existing users are offered launch-at-login here once; it's the
    /// only place they'd otherwise discover it.
    let offerLaunchAtLogin: Bool
    /// Asked once, to whoever has never answered. The box starts empty:
    /// the network is only used for what the user ticked.
    var offerUpdateChecks = false
    var onFinish: (_ launchAtLogin: Bool, _ updateChecks: Bool) -> Void

    @State private var launchAtLogin = true
    @State private var updateChecks = UpdateCheck.enabledByDefault

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.top, 36)
                .padding(.horizontal, 32)

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ForEach(notes) { note in
                        noteSection(note)
                    }
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 20)
            }
            .frame(maxHeight: .infinity)

            if offerUpdateChecks {
                // The notes scroll above this. A rule shows where they end,
                // so a row cut by the edge reads as "more below".
                Divider()
                updateChecksOffer
                    .padding(.horizontal, 32)
                    .padding(.top, 14)
                    .padding(.bottom, 2)
            }

            footer
                .padding(.horizontal, 28)
                .padding(.vertical, 20)
        }
        // A fixed size, like onboarding. Letting the ScrollView size
        // itself to its content inside a window sized from
        // preferredContentSize sends AppKit into an endless
        // constraint-update loop that crashes the app.
        .frame(width: 460, height: 560)
        .background(.background)
    }

    private var header: some View {
        VStack(spacing: 12) {
            AppIconView(size: 64)
            Text("What's New in dirtymac")
                .font(.title2).fontWeight(.semibold)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func noteSection(_ note: ReleaseNote) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Version \(note.version)")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            ForEach(note.items) { item in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: item.systemImage)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.tint)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.headline)
                        Text(item.detail)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var updateChecksOffer: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Check for updates", isOn: $updateChecks)
                .toggleStyle(.checkbox)
            Text("dirtymac takes your privacy seriously, so it stays offline by default. If you like, you can allow it to check once a day whether a new version is out. Only the latest version number is requested from GitHub. No personal data or usage information leaves your Mac. As with any web request, GitHub can see your IP address.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        HStack {
            if offerLaunchAtLogin {
                Toggle("Open dirtymac at login", isOn: $launchAtLogin)
                    .toggleStyle(.checkbox)
            }
            Spacer()
            Button("Continue") {
                onFinish(offerLaunchAtLogin && launchAtLogin, offerUpdateChecks && updateChecks)
            }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
        }
    }
}

#Preview {
    WhatsNewView(notes: WhatsNew.catalog, offerLaunchAtLogin: true, offerUpdateChecks: true, onFinish: { _, _ in })
}
