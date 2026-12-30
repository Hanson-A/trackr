import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Everything in the app as one file, for keeping somewhere safe.
struct Backup: Transferable {
    var data: Data
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { backup in
            let url = URL.temporaryDirectory.appending(path: "Trackr backup \(Day.key(Date())).json")
            try backup.data.write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

@MainActor
final class Store: ObservableObject {
    @Published var data: AppData {
        didSet {
            if data.foodIcons != oldValue.foodIcons { FoodIcons.custom = data.foodIcons }
            if data != oldValue { save() }
        }
    }
    @Published var now = Date()
    /// The session that just finished, until you close it.
    @Published var focusDone: FocusSession?
    /// A task to start focusing on, sent from Today.
    @Published var focusOn: DayRow?
    /// The day open on the Nutrition screen, when it isn't today.
    @Published var foodDay: String?
    /// The Plan your day screen, opened by the morning reminder or from Today.
    @Published var planning = false
    /// A tab to jump to, and the page open on You.
    @Published var goTo: AppTab?
    @Published var youPages: [YouPage] = []
    var focusTimer: Task<Void, Never>?

    static let shared = Store()

    private let file: URL

    init() {
        let folder = URL.documentsDirectory
        file = folder.appending(path: "trackr.json")
        var loaded = AppData()
        if Demo.on {
            loaded = Demo.data
        } else if let raw = try? Data(contentsOf: file) {
            if let decoded = try? JSONDecoder().decode(AppData.self, from: raw) {
                loaded = decoded
            } else {
                // Never overwrite data this version can't read. Keep a copy instead.
                let stamp = Int(Date().timeIntervalSince1970)
                try? raw.write(to: folder.appending(path: "trackr-backup-\(stamp).json"))
            }
        }
        data = loaded
        FoodIcons.custom = loaded.foodIcons
        if let page = Demo.page { youPages = [page] }
    }

    private func save() {
        guard !Demo.on else { return }
        guard let raw = try? JSONEncoder().encode(data) else { return }
        try? raw.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    var backup: Backup { Backup(data: (try? JSONEncoder().encode(data)) ?? Data()) }

    /// Reads a backup file, or returns nil if it isn't one.
    static func readBackup(_ url: URL) -> AppData? {
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        guard let raw = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(AppData.self, from: raw)
    }

    /// Whether the phone is in dark mode. Only kept up to date while the app matches the phone.
    @Published var phoneDark = false
    /// Nil leaves the choice to the phone, which is also how the app finds out what the phone is set to.
    var scheme: ColorScheme? { data.settings.matchPhone ? nil : data.settings.dark ? .dark : .light }

    var theme: Theme { Theme.of(data.settings.look, phone: phoneDark) }
    var settings: AppSettings { data.settings }
    var today: String { Day.key(now) }

    // MARK: Today

    var rows: [DayRow] { data.rows(on: now) }
    var doses: [DayRow] { data.doses(on: now) }

    func toggle(_ row: DayRow) {
        var ticks = data.done[today] ?? [:]
        ticks[row.id] = row.isDone ? nil : Date()
        data.done[today] = ticks
    }

    /// Keeps what was ticked on a widget while the app was closed.
    func takeTaps() {
        let taps = SharedFiles.taps()
        guard !Demo.on || Demo.taps, !taps.isEmpty else { return }
        var new = data
        for tap in taps { new.apply(tap) }
        data = new
        // The widgets read this file, so it has to be right before the taps go.
        SharedFiles.write(new)
        SharedFiles.clearTaps()
    }

    /// A one-off task for today, typed on the planning screen.
    func plan(_ title: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        // Typed the same as before: it keeps the time, note and priority it had.
        let old = data.knownTasks?.first { $0.id == KnownTask.key(title) }
        let item = PlanItem(title: title, note: old?.note ?? "", day: today, minutes: old?.minutes, priority: old?.priority)
        var new = data
        new.items.append(item)
        new.remember(item)
        data = new
    }

    /// Saves a routine and its tasks in one go.
    func save(_ routine: DayRoutine, tasks: [PlanItem]) {
        var new = data
        if let i = new.dayRoutines.firstIndex(where: { $0.id == routine.id }) { new.dayRoutines[i] = routine } else { new.dayRoutines.append(routine) }
        let kept = Set(tasks.map(\.id))
        new.items.removeAll { $0.routine == routine.id && !kept.contains($0.id) }
        for var task in tasks {
            task.routine = routine.id
            if let i = new.items.firstIndex(where: { $0.id == task.id }) { new.items[i] = task } else { new.items.append(task); new.remember(task) }
        }
        data = new
    }

    func deleteRoutine(_ id: UUID) {
        var new = data
        new.dayRoutines.removeAll { $0.id == id }
        new.items.removeAll { $0.routine == id }
        data = new
    }

    func later(_ row: DayRow) {
        let base = max(Day.minutes(now), row.minutes ?? 0)
        let next = min(23 * 60 + 55, (base + 60) / 5 * 5)
        data.moved[today, default: [:]][row.id] = next
    }

    func delete(_ row: DayRow) {
        switch row.source {
        case .item(let id): data.items.removeAll { $0.id == id }
        case .medicine(let id): data.medicines.removeAll { $0.id == id }
        case .workout(let id): data.routines.removeAll { $0.id == id }
        }
    }

    // MARK: Food and water

    func cups(on day: String) -> Int { data.water[day] ?? 0 }

    /// Millilitres in one drop.
    func dropSize(on day: String) -> Double {
        let now = Double(settings.waterTarget) / Double(Water.drops)
        return day == today ? now : data.waterDrop[day] ?? now
    }

    /// Tapping the last filled cup empties it, any other cup fills up to there.
    func tapCup(_ index: Int, on day: String) {
        // Today follows the goal. Older days keep the size they were logged with.
        if day == today || data.waterDrop[day] == nil { data.waterDrop[day] = dropSize(on: day) }
        data.water[day] = cups(on: day) == index + 1 ? index : index + 1
    }

    // MARK: Workouts

    func start(_ routine: WorkoutRoutine?) {
        var log = WorkoutLog(routineID: routine?.id, name: routine?.name ?? "Workout")
        for exercise in routine?.exercises ?? [] {
            let last = lastSets(exercise.name)
            var sets: [SetLog] = []
            for i in 0..<max(1, exercise.sets) {
                let old = i < last.count ? last[i] : last.last
                sets.append(SetLog(weight: old?.weight ?? 0, reps: old?.reps ?? 0))
            }
            log.exercises.append(ExerciseLog(name: exercise.name, sets: sets, rest: exercise.rest))
        }
        data.activeWorkout = log
    }

    func finishWorkout() {
        guard var log = data.activeWorkout else { return }
        data.activeWorkout = nil
        for i in log.exercises.indices { log.exercises[i].sets.removeAll { !$0.done } }
        log.exercises.removeAll { $0.sets.isEmpty }
        guard !log.exercises.isEmpty else { return }
        log.end = Date()
        data.workouts.append(log)
        if let id = log.routineID { data.done[today, default: [:]][id.uuidString] = Date() }
    }

    func lastSets(_ exercise: String) -> [SetLog] {
        for log in data.workouts.reversed() {
            if let match = log.exercises.first(where: { same($0.name, exercise) }) { return match.sets }
        }
        return []
    }

    /// The exercises you use most recently, newest first.
    var recentExercises: [String] {
        var seen = Set<String>()
        let names = data.workouts.reversed().flatMap { $0.exercises.map(\.name) } + data.routines.flatMap { $0.exercises.map(\.name) }
        return Array(names.filter { !$0.isEmpty && seen.insert(Library.key($0)).inserted }.prefix(8))
    }

    /// Adds exercises to the workout in progress, filled in from last time.
    func add(_ names: [String]) {
        for name in names {
            let last = lastSets(name)
            let sets = last.isEmpty ? [SetLog()] : last.map { SetLog(weight: $0.weight, reps: $0.reps) }
            data.activeWorkout?.exercises.append(ExerciseLog(name: name, sets: sets))
        }
    }

    /// Changing the rest in a workout also changes it in the routine it came from.
    func setRest(_ seconds: Int, for exercise: ExerciseLog) {
        guard let i = data.activeWorkout?.exercises.firstIndex(where: { $0.id == exercise.id }) else { return }
        data.activeWorkout?.exercises[i].rest = seconds
        guard let r = data.routines.firstIndex(where: { $0.id == data.activeWorkout?.routineID }) else { return }
        for e in data.routines[r].exercises.indices where same(data.routines[r].exercises[e].name, exercise.name) {
            data.routines[r].exercises[e].rest = seconds
        }
    }

    private func same(_ a: String, _ b: String) -> Bool {
        a.trimmingCharacters(in: .whitespaces).lowercased() == b.trimmingCharacters(in: .whitespaces).lowercased()
    }

    var week: [(date: Date, minutes: Int)] { data.trainedWeek(to: now) }

    struct Record: Identifiable {
        var id: String { name }
        var name: String
        var best: SetLog
        var date: Date
    }

    var records: [Record] {
        var best: [String: Record] = [:]
        for log in data.workouts {
            for exercise in log.exercises {
                for set in exercise.sets where set.weight > 0 {
                    let key = exercise.name.trimmingCharacters(in: .whitespaces).lowercased()
                    if let old = best[key], old.best.weight >= set.weight { continue }
                    best[key] = Record(name: exercise.name, best: set, date: log.start)
                }
            }
        }
        return best.values.sorted { $0.date > $1.date }
    }
}
