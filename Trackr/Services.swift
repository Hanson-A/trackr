import Combine
import Foundation
import CoreMotion
import UserNotifications
import WidgetKit

/// Reads today's steps from the phone's motion chip. No account needed.
@MainActor
final class StepCounter: ObservableObject {
    @Published var steps = 0
    @Published var blocked = false
    private let pedometer = CMPedometer()
    private var day = ""
    fileprivate var shared = 0
    /// Today's steps in Apple Health, which can include a watch.
    private var health = 0

    func start(for date: Date) {
        guard !Demo.on else { steps = 6480; return }
        let key = Day.key(date)
        let status = CMPedometer.authorizationStatus()
        blocked = status == .denied || status == .restricted || !CMPedometer.isStepCountingAvailable()
        guard key != day, !blocked else { return }
        day = key
        steps = 0
        health = 0
        pedometer.stopUpdates()
        pedometer.startUpdates(from: Calendar.current.startOfDay(for: date)) { [weak self] result, _ in
            guard let count = result?.numberOfSteps.intValue else { return }
            Task { @MainActor in
                guard let self else { return }
                self.steps = max(count, self.health)
                self.share(key, self.steps)
            }
        }
    }

    /// Whichever has counted more is the one you were wearing.
    func readHealth(_ store: Store) async {
        guard !Demo.on, store.settings.health, store.settings.showSteps, let count = await HealthSync.shared.steps(on: store.now) else { return }
        health = count
        if count > steps { steps = count; share(store.today, count) }
    }
}

extension StepCounter {
    /// Lets the widget know, without redrawing it for every step.
    func share(_ day: String, _ count: Int) {
        guard abs(count - shared) >= 100 || count < shared else { return }
        shared = count
        SharedFiles.write(SharedFiles.Steps(day: day, count: count))
        WidgetCenter.shared.reloadTimelines(ofKind: "steps")
    }

    /// Steps for a day in the last week, from the phone's own history.
    static func count(on date: Date) async -> Int? {
        guard !Demo.on, CMPedometer.isStepCountingAvailable(), CMPedometer.authorizationStatus() == .authorized else { return nil }
        let start = Calendar.current.startOfDay(for: date)
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return nil }
        let pedometer = CMPedometer()
        return await withCheckedContinuation { done in
            pedometer.queryPedometerData(from: start, to: end) { result, _ in
                _ = pedometer
                done.resume(returning: result?.numberOfSteps.intValue)
            }
        }
    }
}

/// Reminders are scheduled on the phone itself, so they work offline.
enum Reminders {
    static func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func refresh(_ data: AppData) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0 != "rest" && !$0.hasPrefix("focus-") }
        center.removePendingNotificationRequests(withIdentifiers: old)

        var requests: [UNNotificationRequest] = []
        if data.settings.showMedicine {
            for med in data.medicines where med.remind {
                for time in med.times {
                    // The medicine's name stays off the Lock Screen on purpose.
                    requests.append(make("med-\(med.id)-\(time)", "Time for your medicine",
                                         "Open the app to tick it off.", clock(time), true))
                }
            }
        }
        if data.settings.showNutrition {
            for time in data.settings.foodReminders {
                requests.append(make("food-\(time)", "Log your food", "Add what you've had so far today.", clock(time), true))
            }
        }
        if data.settings.planReminder {
            // One for each day of the week, so it can say what that day's routines already hold.
            for weekday in 1...7 {
                var parts = clock(data.settings.planAt)
                parts.weekday = weekday
                requests.append(make("plan-\(weekday)", "Plan your day", planText(data, weekday), parts, true))
            }
        }
        for item in data.items where item.remind {
            guard let time = item.minutes else { continue }
            if item.routine != nil {
                guard let days = data.routine(of: item)?.weekdays else { continue }
                if days.count == 7 {
                    requests.append(make("item-\(item.id)", item.title, item.note, clock(time), true))
                } else {
                    for weekday in days {
                        var parts = clock(time)
                        parts.weekday = weekday
                        requests.append(make("item-\(item.id)-\(weekday)", item.title, item.note, parts, true))
                    }
                }
            } else if let day = Day.date(fromKey: item.day), Day.date(minutes: time, on: day) > Date(),
                      data.done[item.day]?[item.id.uuidString] == nil {
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute],
                                                            from: Day.date(minutes: time, on: day))
                requests.append(make("item-\(item.id)", item.title, item.note, parts, false))
            }
        }
        // iOS keeps at most 64 pending reminders. Medicine is first in the list, so it always fits.
        for request in requests.prefix(60) { try? await center.add(request) }
    }

    static func planText(_ data: AppData, _ weekday: Int) -> String {
        let days = Set(data.dayRoutines.filter { $0.weekdays.contains(weekday) }.map(\.id))
        let count = data.items.filter { $0.routine.map(days.contains) ?? false }.count
        switch count {
        case 0: return "What do you want to get done today?"
        case 1: return "1 task from your routines today. Anything to add?"
        default: return "\(count) tasks from your routines today. Anything to add?"
        }
    }

    static func rest(after seconds: Int) {
        let content = UNMutableNotificationContent()
        content.title = "Rest is over"
        content.body = "Time for your next set."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Double(max(1, seconds)), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "rest", content: content, trigger: trigger))
    }

    static func cancelRest() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rest"])
    }

    private static func clock(_ minutes: Int) -> DateComponents {
        DateComponents(hour: minutes / 60, minute: minutes % 60)
    }

    private static func make(_ id: String, _ title: String, _ body: String,
                             _ parts: DateComponents, _ repeats: Bool) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        return UNNotificationRequest(identifier: id, content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: repeats))
    }
}

/// Tapping the morning reminder opens the planning screen.
final class Notices: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notices()

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        if response.notification.request.identifier.hasPrefix("plan-") {
            Task { @MainActor in Store.shared.planning = true }
        }
        done()
    }
}
