import Foundation
import Combine

/// Keeps the screen on for a chosen length without locking anything.
///
/// For a recipe, a video, a dashboard or a presentation: the display does
/// not dim, go to sleep or start the screen saver until the time is up or
/// the person ends it. It is the keep-awake a lock already uses, on its own
/// and always timed, so it can never be left on by accident. macOS releases
/// the assertion by itself if the app dies.
@MainActor
final class ScreenStay: ObservableObject {
    /// 15 minutes up to 8 hours, what the panel and the menu offer.
    static let durations = [900, 1800, 3600, 7200, 14400, 28800]

    /// The longest it can run: a day.
    static let maxSeconds = 24 * 60 * 60

    /// When it ends, nil while it is off.
    @Published private(set) var endsAt: Date?
    /// Whole seconds left, 0 while it is off.
    @Published private(set) var remaining = 0

    private let wake: DisplayWakeHolding
    private let scheduler: LockScheduling
    private let now: () -> Date
    private var ticker: LockTimer?

    /// The one the app and its panel share.
    static let shared = ScreenStay()

    var isActive: Bool { endsAt != nil }

    /// `now` is the wall clock, not the scheduler's: a Mac that slept through
    /// the end must find the time up when it wakes.
    init(
        wake: DisplayWakeHolding = SystemDisplayWake(reason: SystemDisplayWake.stayReason),
        scheduler: LockScheduling = RunLoopScheduler(),
        now: @escaping () -> Date = Date.init
    ) {
        self.wake = wake
        self.scheduler = scheduler
        self.now = now
    }

    /// Keeps the screen on for `seconds` (at most a day), starting over if it
    /// already runs. False when nothing was started: no length, or macOS
    /// refused. Unlike a lock, this has no other job, so a refusal is a failure.
    @discardableResult
    func start(seconds: Int) -> Bool {
        guard seconds > 0 else { return false }
        let length = min(seconds, Self.maxSeconds)
        guard wake.hold() else {
            stop()
            return false
        }
        endsAt = now().addingTimeInterval(TimeInterval(length))
        remaining = length
        ticker?.cancel()
        ticker = scheduler.schedule(after: 1, repeats: true) { [weak self] in
            self?.tick()
        }
        return true
    }

    /// Lets the screen sleep again. Safe to call when it is off.
    func stop() {
        ticker?.cancel()
        ticker = nil
        guard endsAt != nil else { return }
        wake.release()
        endsAt = nil
        remaining = 0
    }

    private func tick() {
        guard let endsAt else { return }
        let left = Int(endsAt.timeIntervalSince(now()).rounded(.up))
        guard left > 0 else {
            stop()
            return
        }
        if left != remaining { remaining = left }
    }
}
