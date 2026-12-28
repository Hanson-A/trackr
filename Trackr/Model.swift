import Foundation

// Everything the app stores. It all lives in one file on the phone.

struct PlanItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var title = ""
    var note = ""
    var isRoutine = false
    /// 1 = Sunday ... 7 = Saturday. Only used by routines.
    var weekdays: Set<Int> = []
    /// The day a one-off task belongs to, as yyyy-MM-dd.
    var day = Day.key(Date())
    /// Minutes after midnight, or nil for any time.
    var minutes: Int?
    var remind = false
}

struct Medicine: Identifiable, Codable, Equatable {
    var id = UUID()
    var name = ""
    var dose = ""
    var times: [Int] = [8 * 60]
    var remind = true
}

enum FoodKind: String, Codable, CaseIterable, Identifiable {
    case meal, snack, fruit, drink
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .meal: return "burger"
        case .snack: return "jar"
        case .fruit: return "apple"
        case .drink: return "cup"
        }
    }
}

struct FoodEntry: Identifiable, Codable, Equatable {
    var id = UUID()
    var day = Day.key(Date())
    var name = ""
    var kind = FoodKind.meal
    var calories = 0
    var protein = 0
    var carbs = 0
    var fat = 0
}

struct Exercise: Identifiable, Codable, Equatable {
    var id = UUID()
    var name = ""
    var sets = 3
    /// Rest in seconds: nil uses the usual one from settings, 0 is off.
    var rest: Int?
}

struct WorkoutRoutine: Identifiable, Codable, Equatable {
    var id = UUID()
    var name = ""
    var exercises: [Exercise] = []
    var weekdays: Set<Int> = []
    var folder: String?
    var minutes: Int?
}

struct SetLog: Identifiable, Codable, Equatable {
    var id = UUID()
    var weight: Double = 0
    var reps = 0
    var done = false
}

struct ExerciseLog: Identifiable, Codable, Equatable {
    var id = UUID()
    var name = ""
    var sets: [SetLog] = []
    var rest: Int?
    var note: String?
}

struct WorkoutLog: Identifiable, Codable, Equatable {
    var id = UUID()
    var routineID: UUID?
    var name = ""
    var start = Date()
    var end: Date?
    var exercises: [ExerciseLog] = []

    var doneSets: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.done).count } }
    var totalSets: Int { exercises.reduce(0) { $0 + $1.sets.count } }
    var volume: Double {
        exercises.flatMap(\.sets).filter(\.done).reduce(0) { $0 + $1.weight * Double($1.reps) }
    }
    var lengthInMinutes: Int {
        guard let end else { return 0 }
        return max(1, Int(end.timeIntervalSince(start) / 60))
    }
}

struct AppSettings: Codable, Equatable {
    var name = ""
    var theme = ThemeID.lemon
    var showNutrition = true
    var showMedicine = true
    var showWater = true
    var showSteps = true
    var showWorkouts = true
    var calorieGoal = 2200
    var proteinGoal = 140
    var carbsGoal = 240
    var fatGoal = 75
    var waterGoal = 8
    var stepGoal = 8000
    var restSeconds = 90
}

struct AppData: Codable, Equatable {
    var items: [PlanItem] = []
    var medicines: [Medicine] = []
    var foods: [FoodEntry] = []
    var routines: [WorkoutRoutine] = []
    var folders: [String]?
    var workouts: [WorkoutLog] = []
    var activeWorkout: WorkoutLog?
    /// day -> row key -> when it was ticked
    var done: [String: [String: Date]] = [:]
    /// day -> row key -> new time after tapping Later
    var moved: [String: [String: Int]] = [:]
    /// day -> cups
    var water: [String: Int] = [:]
    var settings = AppSettings()
}

/// One line on the Today screen, whatever it came from.
struct DayRow: Identifiable, Equatable {
    enum Source: Equatable {
        case item(UUID), medicine(UUID), workout(UUID)
    }
    var id: String
    var source: Source
    var title: String
    var note: String
    var icon: String
    var minutes: Int?
    var doneAt: Date?
    var isDone: Bool { doneAt != nil }
}

enum Day {
    static func key(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    static func weekday(_ date: Date) -> Int {
        Calendar.current.component(.weekday, from: date)
    }
    static func minutes(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
    static func date(minutes: Int, on day: Date = Date()) -> Date {
        let start = Calendar.current.startOfDay(for: day)
        return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: start) ?? start
    }
    static func date(fromKey key: String) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
    static func time(_ minutes: Int) -> String {
        date(minutes: minutes).formatted(date: .omitted, time: .shortened)
    }
    static let letters = ["S", "M", "T", "W", "T", "F", "S"]
    static let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    static func list(_ days: Set<Int>) -> String {
        if days.count == 7 { return "Every day" }
        return days.sorted().map { names[$0 - 1] }.joined(separator: ", ")
    }
}
