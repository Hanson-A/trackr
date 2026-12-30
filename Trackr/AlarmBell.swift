import AlarmKit
import SwiftUI

/// Real alarms, through Apple's AlarmKit: they ring until you stop them, even on silent or in a Focus.
enum AlarmBell {
    struct Ring {
        var key: String
        var title: String
        var hour: Int
        var minute: Int
        /// Days of the week it comes back on, or none for once.
        var days: Set<Int> = []
        var date: Date?
        /// Its moment has come. It may be ringing now, so it's left alone.
        var started = false
        var says: String { "\(title) \(hour) \(minute) \(days.sorted()) \(date?.timeIntervalSince1970 ?? 0)" }
    }

    static var allowed: Bool { AlarmManager.shared.authorizationState == .authorized }
    static var refused: Bool { AlarmManager.shared.authorizationState == .denied }

    static func ask() async -> Bool {
        if allowed { return true }
        return (try? await AlarmManager.shared.requestAuthorization()) == .authorized
    }

    /// What's set now: our name for it, its id, and what it said.
    private struct Known: Codable { var id: UUID; var says: String }
    private static var known: [String: Known] {
        get { UserDefaults.standard.data(forKey: "alarms").flatMap { try? JSONDecoder().decode([String: Known].self, from: $0) } ?? [:] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "alarms") }
    }

    private static let weekdays: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]

    /// Sets, changes and removes alarms until they match. Gives back the ones that couldn't be set.
    static func match(_ rings: [Ring]) async -> Set<String> {
        guard allowed else { return Set(rings.map(\.key)) }
        var now = known, failed: Set<String> = []
        let live = (try? AlarmManager.shared.alarms).map { Set($0.map(\.id)) }
        let wanted = Dictionary(rings.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        for (key, old) in now where wanted[key].map({ !$0.started && $0.says != old.says }) ?? true {
            try? AlarmManager.shared.cancel(id: old.id)
            now[key] = nil
        }
        for ring in rings where !ring.started {
            if let old = now[ring.key], live?.contains(old.id) != false { continue }
            let id = UUID()
            do {
                _ = try await AlarmManager.shared.schedule(id: id, configuration: setup(ring))
                now[ring.key] = Known(id: id, says: ring.says)
            } catch { failed.insert(ring.key) }
        }
        known = now
        return failed
    }

    private static func setup(_ ring: Ring) -> AlarmManager.AlarmConfiguration<AlarmNote> {
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: ring.title),
            stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle"),
            secondaryButton: AlarmButton(text: "Snooze", textColor: .white, systemImageName: "zzz"),
            secondaryButtonBehavior: .countdown)
        let snoozing = AlarmPresentation.Countdown(title: "Snoozed")
        let look = AlarmAttributes(presentation: AlarmPresentation(alert: alert, countdown: snoozing), metadata: AlarmNote(), tintColor: Color(hex: 0x7A5BE0))
        let schedule: Alarm.Schedule = ring.date.map { .fixed($0) }
            ?? .relative(.init(time: .init(hour: ring.hour, minute: ring.minute), repeats: .weekly(ring.days.sorted().map { weekdays[$0 - 1] })))
        return .init(countdownDuration: .init(preAlert: nil, postAlert: 5 * 60), schedule: schedule, attributes: look, sound: .default)
    }
}

/// Whether to be reminded, how early, and whether it rings.
struct NudgeRows: View {
    @Environment(\.theme) private var theme
    @Binding var remind: Bool
    @Binding var nudge: Nudge?
    @State private var refused = false

    private var now: Nudge { nudge ?? Nudge() }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Remind me", isOn: $remind).font(.headline)
            if remind {
                Choices(options: Nudge.choices.map { ($0, Nudge.label($0)) },
                        value: Binding(get: { now.before }, set: { new in var n = now; n.before = new; nudge = n }))
                Choices(options: [(false, "Notification"), (true, "Alarm")], value: Binding(get: { now.alarm }, set: { new in
                    var n = now; n.alarm = new; nudge = n
                    guard new else { return refused = false }
                    Task { refused = await !AlarmBell.ask() }
                }))
                Text(refused ? "Alarms are off for Trackr, so this comes as a notification. You can allow them in your iPhone's Settings, under Trackr."
                     : now.alarm ? "Rings until you stop or snooze it, even on silent." : "A normal notification.")
                    .font(.footnote).foregroundStyle(theme.secondary)
            }
        }
        .animation(.snappy, value: remind)
        .onAppear { refused = now.alarm && AlarmBell.refused }
    }
}
