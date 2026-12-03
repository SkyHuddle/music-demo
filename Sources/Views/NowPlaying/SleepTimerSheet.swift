import SwiftUI

/// Sleep timer (E14): 15/30/45/60 min, end of track, end of queue, turn off.
struct SleepTimerSheet: View {
    let timer: SleepTimer

    @Environment(\.dismiss) private var dismiss
    @State private var taps = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.Space.l) {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        VStack(spacing: 6) {
                            Text(Self.bigText(timer: timer, now: context.date))
                                .font(.system(size: 56, weight: .bold).monospacedDigit())
                                .foregroundStyle(timer.isActive ? DS.text1 : DS.text3)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                            Text(Self.caption(timer: timer, now: context.date))
                                .font(.subheadline)
                                .foregroundStyle(DS.text2)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .combine)
                    }
                    .padding(.top, DS.Space.s)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DS.Space.s), count: 4), spacing: DS.Space.s) {
                        ForEach(SleepTimer.presetMinutes, id: \.self) { minutes in
                            option("\(minutes) min", isSelected: isSelected(minutes: minutes)) {
                                timer.set(minutes: minutes)
                            }
                        }
                    }

                    HStack(spacing: DS.Space.s) {
                        option("End of track", systemImage: "music.note", isSelected: timer.mode == .endOfTrack) {
                            timer.setEndOfTrack()
                        }
                        option("End of queue", systemImage: "list.bullet", isSelected: timer.mode == .endOfQueue) {
                            timer.setEndOfQueue()
                        }
                    }

                    if timer.isActive {
                        Button(role: .destructive) {
                            taps += 1
                            timer.cancel()
                        } label: {
                            Text("Turn Off Timer")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(DS.danger)
                                .frame(maxWidth: .infinity, minHeight: DS.Size.minTap)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, DS.gutter)
                .padding(.bottom, DS.Space.l)
            }
            .navigationTitle("Sleep Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sensoryFeedback(.selection, trigger: taps)
        }
        .tint(DS.text1)
        .presentationDetents([.medium, .large])
    }

    private func isSelected(minutes: Int) -> Bool {
        if case .until(_, let selected) = timer.mode { return selected == minutes }
        return false
    }

    private func option(_ title: String, systemImage: String? = nil, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            taps += 1
            action()
        } label: {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title).lineLimit(1).minimumScaleFactor(0.75)
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(isSelected ? DS.accent : DS.text1)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(isSelected ? DS.accentSoft : Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? DS.accent : Color.white.opacity(0.08), lineWidth: isSelected ? 1.5 : 0.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    static func bigText(timer: SleepTimer, now: Date) -> String {
        switch timer.mode {
        case .off: return "Off"
        case .until:
            let seconds = Int((timer.remaining(at: now) ?? 0).rounded(.up))
            return String(format: "%d:%02d", seconds / 60, seconds % 60)
        case .endOfTrack: return "End of track"
        case .endOfQueue: return "End of queue"
        }
    }

    static func caption(timer: SleepTimer, now: Date) -> String {
        switch timer.mode {
        case .off:
            return "Pick when playback should stop."
        case .until(let end, _):
            return "Music stops at \(end.formatted(date: .omitted, time: .shortened))"
        case .endOfTrack:
            return "Music stops when this song ends."
        case .endOfQueue:
            return "Music stops when the queue runs out."
        }
    }

    /// One-line status for the queue's sleep row.
    static func statusText(timer: SleepTimer, now: Date) -> String {
        switch timer.mode {
        case .off: return "Off"
        case .until:
            let minutes = Int(((timer.remaining(at: now) ?? 0) / 60).rounded(.up))
            return "\(max(minutes, 1)) min left"
        case .endOfTrack: return "End of track"
        case .endOfQueue: return "End of queue"
        }
    }
}
