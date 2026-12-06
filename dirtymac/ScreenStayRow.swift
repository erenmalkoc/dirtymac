import SwiftUI

/// The panel's way to keep the screen on without locking: a menu of
/// lengths while it is off, and the time left with a Stop button while it
/// runs. Both states are one row high, so the panel does not jump when it
/// starts or ends.
struct ScreenStayRow: View {
    @ObservedObject var stay: ScreenStay
    @Environment(\.locale) private var locale

    static let height: CGFloat = 28

    var body: some View {
        HStack(spacing: 10) {
            if stay.isActive {
                Label("Screen awake for \(LockStatusTitle.clock(stay.remaining)) more", systemImage: "sun.max")
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .contentTransition(.identity)
                Button("Stop") { stay.stop() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            } else {
                Menu {
                    ForEach(ScreenStay.durations, id: \.self) { seconds in
                        Button(LockConfiguration.unlockChoiceTitle(seconds, locale: locale)) {
                            stay.start(seconds: seconds)
                        }
                    }
                } label: {
                    Label("Keep screen awake…", systemImage: "sun.max")
                }
                .menuStyle(.button)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize()
            }
        }
        .frame(maxWidth: .infinity, minHeight: Self.height)
    }
}
