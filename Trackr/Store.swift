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
        didSet { if data != oldValue { save() } }
    }
    @Published var now = Date()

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

    var theme: Theme { Theme.of(data.settings.theme) }
    var settings: AppSettings { data.settings }
    var today: String { Day.key(now) }

    // MARK: Today

    var rows: [DayRow] {
        let weekday = Day.weekday(now)
        let ticks = data.done[today] ?? [:]
        let later = data.moved[today] ?? [:]
        var out: [DayRow] = []

        for item in data.items {
            let isToday = item.isRoutine ? item.weekdays.contains(weekday) : showsOneOff(item)
            guard isToday else { continue }
            let key = item.id.uuidString
            out.append(DayRow(id: key, source: .item(item.id), title: item.title, note: item.note,
                              icon: item.isRoutine ? "repeat" : "list",
                              minutes: later[key] ?? item.minutes, doneAt: ticks[key]))
        }
        if settings.showMedicine {
            for dose in doses {
                var row = dose
                row.minutes = later[dose.id] ?? dose.minutes
                out.append(row)
            }
        }
        if settings.showWorkouts {
            for routine in data.routines where routine.weekdays.contains(weekday) {
                let key = routine.id.uuidString
                let count = routine.exercises.count
                let note = count == 1 ? "1 exercise" : "\(count) exercises"
                out.append(DayRow(id: key, source: .workout(routine.id), title: routine.name, note: note,
                                  icon: "dumbbell", minutes: later[key] ?? routine.minutes, doneAt: ticks[key]))
            }
        }
        return out.sorted { ($0.minutes ?? 9999, $0.title) < ($1.minutes ?? 9999, $1.title) }
    }

    /// A one-off task shows on its day, and carries over until it's done.
    private func showsOneOff(_ item: PlanItem) -> Bool {
        if item.day == today { return true }
        guard item.day < today else { return false }
        let key = item.id.uuidString
        return !data.done.contains { $0.key != today && $0.value[key] != nil }
    }

    var doses: [DayRow] {
        let ticks = data.done[today] ?? [:]
        var out: [DayRow] = []
        for med in data.medicines {
            for time in med.times {
                let key = "\(med.id.uuidString)-\(time)"
                out.append(DayRow(id: key, source: .medicine(med.id), title: med.name, note: med.dose,
                                  icon: "pill", minutes: time, doneAt: ticks[key]))
            }
        }
        return out.sorted { ($0.minutes ?? 0) < ($1.minutes ?? 0) }
    }

    func toggle(_ row: DayRow) {
        var ticks = data.done[today] ?? [:]
        ticks[row.id] = row.isDone ? nil : Date()
        data.done[today] = ticks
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

    var foodsToday: [FoodEntry] { data.foods.filter { $0.day == today } }
    var cups: Int { data.water[today] ?? 0 }

    func total(_ value: KeyPath<FoodEntry, Int>) -> Int {
        foodsToday.reduce(0) { $0 + $1[keyPath: value] }
    }

    /// Tapping the last filled cup empties it, any other cup fills up to there.
    func tapCup(_ index: Int) {
        data.water[today] = cups == index + 1 ? index : index + 1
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

    /// Minutes trained on each of the last seven days, oldest first.
    var week: [(date: Date, minutes: Int)] {
        let start = Calendar.current.startOfDay(for: now)
        return (0..<7).reversed().compactMap { back -> (date: Date, minutes: Int)? in
            guard let date = Calendar.current.date(byAdding: .day, value: -back, to: start) else { return nil }
            let key = Day.key(date)
            let total = data.workouts.filter { Day.key($0.start) == key }.reduce(0) { $0 + $1.lengthInMinutes }
            return (date, total)
        }
    }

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
