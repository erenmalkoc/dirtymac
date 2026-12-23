import Combine
import Foundation
import Sparkle

/// The Update button: fetches the new version, has Sparkle check its
/// signature, swaps the app and reopens it. Nothing here runs, and nothing
/// is requested, before the button is pressed: looking for new versions
/// stays with UpdateChecker and the user's consent. Homebrew installs keep
/// the brew command, so Homebrew's record matches what is installed.
@MainActor
final class UpdateInstaller: NSObject, ObservableObject {
    enum Phase: Equatable {
        case idle
        case checking
        /// Whole percent, nil while the size is unknown.
        case downloading(Int?)
        case preparing
        /// Ready, but a lock runs: a restart would end it under the user's hands.
        case waitingForUnlock
        case installing
        case failed

        var isBusy: Bool { self != .idle && self != .failed }
        /// Up to here Sparkle can still be called off.
        var canCancel: Bool {
            switch self {
            case .checking, .downloading, .waitingForUnlock: return true
            case .idle, .preparing, .installing, .failed: return false
            }
        }
    }

    static let shared = UpdateInstaller()

    @Published private(set) var phase: Phase = .idle

    /// Whether a lock or its start delay is running. Kept up to date by the AppDelegate.
    var isLocked = false {
        didSet { if !isLocked { installIfReady() } }
    }

    private let begin: ((UpdateInstaller) throws -> Void)?
    private var updater: SPUUpdater?
    private var cancellation: (() -> Void)?
    private var readyReply: ((SPUUserUpdateChoice) -> Void)?
    private var expectedBytes: UInt64 = 0
    private var receivedBytes: UInt64 = 0

    /// `begin` stands in for Sparkle in tests.
    init(begin: ((UpdateInstaller) throws -> Void)? = nil) {
        self.begin = begin
    }

    func update() {
        guard !phase.isBusy else { return }
        phase = .checking
        do {
            if let begin { try begin(self) } else { try startSparkle() }
        } catch {
            fail(error)
        }
    }

    private func startSparkle() throws {
        if updater == nil {
            let new = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: nil)
            try new.start()
            updater = new
        }
        updater?.checkForUpdates()
    }

    func cancel() {
        guard phase.canCancel else { return }
        if let reply = readyReply {
            readyReply = nil
            reply(.dismiss)
        } else {
            let stop = cancellation
            cancellation = nil
            stop?()
        }
        phase = .idle
    }

    private func installIfReady() {
        guard !isLocked, let reply = readyReply else { return }
        readyReply = nil
        phase = .installing
        reply(.install)
    }

    private func fail(_ error: Error) {
        NSLog("dirtymac: update failed: \(error.localizedDescription)")
        cancellation = nil
        readyReply = nil
        phase = .failed
    }

    private func publishProgress() {
        let percent = expectedBytes > 0 ? Int(min(1, Double(receivedBytes) / Double(expectedBytes)) * 100) : nil
        let next = Phase.downloading(percent)
        if next != phase { phase = next }
    }
}

// MARK: - What Sparkle reports

extension UpdateInstaller: SPUUserDriver {
    /// Never asked, automatic checks are off in the Info.plist. If it ever is, the answer is no.
    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: false, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        self.cancellation = cancellation
        phase = .checking
    }

    /// Pressing Update was the answer already.
    func showUpdateFound(
        with appcastItem: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void
    ) {
        cancellation = nil
        reply(.install)
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}

    /// The panel offers a version Sparkle does not find: the download page is what is left.
    func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
        fail(error)
        acknowledgement()
    }

    func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
        fail(error)
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        self.cancellation = cancellation
        expectedBytes = 0
        receivedBytes = 0
        publishProgress()
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        expectedBytes = expectedContentLength
        publishProgress()
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        receivedBytes += length
        publishProgress()
    }

    func showDownloadDidStartExtractingUpdate() {
        cancellation = nil
        phase = .preparing
    }

    func showExtractionReceivedProgress(_ progress: Double) {}

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        readyReply = reply
        if isLocked { phase = .waitingForUnlock } else { installIfReady() }
    }

    func showInstallingUpdate(
        withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void
    ) {
        phase = .installing
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        acknowledgement()
    }

    func dismissUpdateInstallation() {
        cancellation = nil
        readyReply = nil
        // A failure stays on screen until the next try.
        if phase != .failed { phase = .idle }
    }
}
