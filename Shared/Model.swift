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
    var priority: Priority?
}

enum Priority: Int, Codable, CaseIterable, Identifiable {
    case high = 3, medium = 2, low = 1
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .high: return "High"
        case .medium: return "Medium"
        case .low: return "Low"
        }
    }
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
    /// Older entries don't have any of these.
    var meal: Meal?
    /// Everything on the label, before rounding.
    var full: Nutrients?
    /// What it was made from, so the amount can be changed later.
    var food: FoodItem?
    var portion: Portion?
    var amount: Double?

    var nutrients: Nutrients {
        full ?? Nutrients(kcal: Double(calories), protein: Double(protein), carbs: Double(carbs), fat: Double(fat))
    }
    var slot: Meal { meal ?? .snacks }

    mutating func set(_ n: Nutrients) {
        full = n
        calories = Int(n.kcal.rounded()); protein = Int(n.protein.rounded())
        carbs = Int(n.carbs.rounded()); fat = Int(n.fat.rounded())
    }

    init(id: UUID = UUID(), day: String = Day.key(Date()), name: String = "", kind: FoodKind = .meal, calories: Int = 0,
         protein: Int = 0, carbs: Int = 0, fat: Int = 0, meal: Meal? = nil) {
        self.id = id; self.day = day; self.name = name; self.kind = kind; self.calories = calories
        self.protein = protein; self.carbs = carbs; self.fat = fat; self.meal = meal
    }

    init(_ food: FoodItem, portion: Portion, amount: Double = 1, meal: Meal, day: String) {
        self.init(day: day, name: food.name, kind: food.kind, meal: meal)
        self.food = food
        self.portion = portion
        self.amount = amount
        set(food.per100 * (portion.grams * amount / 100))
    }

    var amountText: String? {
        guard let portion, let amount else { return nil }
        return portion.text(amount)
    }
}

enum Meal: String, Codable, CaseIterable, Identifiable {
    case breakfast, lunch, dinner, snacks
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    static func now(_ date: Date = Date()) -> Meal {
        switch Calendar.current.component(.hour, from: date) {
        case 4..<11: return .breakfast
        case 11..<16: return .lunch
        case 17..<22: return .dinner
        default: return .snacks
        }
    }
}

struct Nutrients: Codable, Equatable {
    var kcal = 0.0
    var protein = 0.0
    var carbs = 0.0
    var fat = 0.0
    var fiber: Double?
    var sugar: Double?
    var satFat: Double?
    /// Milligrams.
    var sodium: Double?

    static func * (n: Nutrients, x: Double) -> Nutrients {
        Nutrients(kcal: n.kcal * x, protein: n.protein * x, carbs: n.carbs * x, fat: n.fat * x, fiber: n.fiber.map { $0 * x },
                  sugar: n.sugar.map { $0 * x }, satFat: n.satFat.map { $0 * x }, sodium: n.sodium.map { $0 * x })
    }
    static func + (a: Nutrients, b: Nutrients) -> Nutrients {
        func sum(_ x: Double?, _ y: Double?) -> Double? { x == nil && y == nil ? nil : (x ?? 0) + (y ?? 0) }
        return Nutrients(kcal: a.kcal + b.kcal, protein: a.protein + b.protein, carbs: a.carbs + b.carbs, fat: a.fat + b.fat,
                         fiber: sum(a.fiber, b.fiber), sugar: sum(a.sugar, b.sugar), satFat: sum(a.satFat, b.satFat),
                         sodium: sum(a.sodium, b.sodium))
    }
}

struct Portion: Codable, Equatable, Hashable {
    var label: String
    var grams: Double
    static let gram = Portion(label: "g", grams: 1)
    static let ounce = Portion(label: "oz", grams: 28.35)

    func text(_ amount: Double) -> String {
        let n = amount.formatted(.number.precision(.fractionLength(0...2)))
        if self == .gram || self == .ounce { return "\(n) \(label)" }
        return amount == 1 ? label : "\(n) x \(label.hasPrefix("1 ") ? String(label.dropFirst(2)) : label)"
    }
}

struct FoodItem: Codable, Equatable, Identifiable {
    enum Source: String, Codable { case usda, openFoodFacts, mine }
    var id: String
    var name: String
    var brand: String?
    var kind = FoodKind.meal
    var per100 = Nutrients()
    var portions: [Portion] = []
    var source = Source.usda
    var isCommon: Bool?

    /// Foods typed in by hand are per serving, so weighing them makes no sense.
    var choices: [Portion] { source == .mine ? portions : portions + [.gram, .ounce] }
    var usual: Portion { portions.first ?? Portion(label: "100 g", grams: 100) }
}

/// Several foods logged together, like a recipe or a usual breakfast.
struct SavedMeal: Identifiable, Codable, Equatable {
    var id = UUID()
    var name = ""
    var servings = 1.0
    var items: [FoodEntry] = []

    var perServing: Nutrients { items.reduce(Nutrients()) { $0 + $1.nutrients } * (1 / max(0.25, servings)) }
    var food: FoodItem {
        FoodItem(id: "meal-" + id.uuidString, name: name, kind: .meal, per100: perServing,
                 portions: [Portion(label: "1 serving", grams: 100)], source: .mine)
    }
}

struct WeightEntry: Codable, Equatable, Identifiable {
    var id: String { day }
    var day: String
    var kg: Double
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
    var showFocus = true
    var calorieGoal = 2200
    var proteinGoal = 140
    var carbsGoal = 240
    var fatGoal = 75
    var waterGoal = 8
    var stepGoal = 8000
    var restSeconds = 90
    /// Adds an estimate of what steps and workouts burn to the calorie goal.
    var addBurned = false
    var weightInKg = false
    var goalWeight: Double?
    /// Minutes after midnight for each "log your food" reminder.
    var foodReminders: [Int] = []
    var focus = FocusSettings()
    var body = BodyInfo()
}

/// What the goal calculator needs.
struct BodyInfo: Codable, Equatable {
    enum Sex: String, Codable, CaseIterable { case male, female }
    enum Activity: String, Codable, CaseIterable, Identifiable {
        case low, light, active, high
        var id: String { rawValue }
        var label: String {
            switch self {
            case .low: return "Mostly sitting"
            case .light: return "Lightly active"
            case .active: return "Active"
            case .high: return "Very active"
            }
        }
        var factor: Double {
            switch self {
            case .low: return 1.2
            case .light: return 1.375
            case .active: return 1.55
            case .high: return 1.725
            }
        }
    }
    enum Aim: String, Codable, CaseIterable, Identifiable {
        case lose, slowLose, keep, gain
        var id: String { rawValue }
        var label: String {
            switch self {
            case .lose: return "Lose 1 lb a week"
            case .slowLose: return "Lose 0.5 lb a week"
            case .keep: return "Stay the same"
            case .gain: return "Gain 0.5 lb a week"
            }
        }
        /// About 3,500 calories to a pound.
        var calories: Double {
            switch self {
            case .lose: return -500
            case .slowLose: return -250
            case .keep: return 0
            case .gain: return 250
            }
        }
    }
    var sex = Sex.male
    var age = 25
    var cm = 175.0
    var activity = Activity.light
    var aim = Aim.keep

    struct Plan: Equatable { var calories: Int; var protein: Int; var carbs: Int; var fat: Int }

    /// Mifflin-St Jeor for what the body uses, then 1.6 g of protein per kg, 28% fat, and carbs for the rest.
    func plan(kg: Double) -> Plan {
        let rest = 10 * kg + 6.25 * cm - 5 * Double(age) + (sex == .male ? 5 : -161)
        let floor = sex == .male ? 1500.0 : 1200.0
        let kcal = (max(floor, rest * activity.factor + aim.calories) / 10).rounded() * 10
        let protein = (kg * 1.6).rounded()
        let fat = (kcal * 0.28 / 9).rounded()
        return Plan(calories: Int(kcal), protein: Int(protein), carbs: Int(max(0, (kcal - protein * 4 - fat * 9) / 4).rounded()), fat: Int(fat))
    }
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
    var savedFoods: [FoodItem] = []
    var savedMeals: [SavedMeal] = []
    var weights: [WeightEntry] = []
    /// day -> steps, for days that are over
    var steps: [String: Int] = [:]
    var focus: FocusSession?
    var focusLog: [FocusLog] = []
}

// Reading older files: anything that wasn't there yet keeps its normal starting value.

extension AppSettings {
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) throws { value = try c.decodeIfPresent(T.self, forKey: key) ?? value }
        try read(.name, &name)
        theme = (try? c.decodeIfPresent(ThemeID.self, forKey: .theme)) ?? theme
        try read(.showNutrition, &showNutrition); try read(.showMedicine, &showMedicine)
        try read(.showWater, &showWater); try read(.showSteps, &showSteps)
        try read(.showWorkouts, &showWorkouts); try read(.showFocus, &showFocus)
        try read(.calorieGoal, &calorieGoal); try read(.proteinGoal, &proteinGoal)
        try read(.carbsGoal, &carbsGoal); try read(.fatGoal, &fatGoal)
        try read(.waterGoal, &waterGoal); try read(.stepGoal, &stepGoal); try read(.restSeconds, &restSeconds)
        try read(.addBurned, &addBurned); try read(.weightInKg, &weightInKg)
        goalWeight = try c.decodeIfPresent(Double.self, forKey: .goalWeight)
        try read(.foodReminders, &foodReminders); try read(.focus, &focus); try read(.body, &body)
    }
}

extension AppData {
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) throws { value = try c.decodeIfPresent(T.self, forKey: key) ?? value }
        try read(.items, &items); try read(.medicines, &medicines); try read(.foods, &foods); try read(.routines, &routines)
        folders = try c.decodeIfPresent([String].self, forKey: .folders)
        try read(.workouts, &workouts)
        activeWorkout = try c.decodeIfPresent(WorkoutLog.self, forKey: .activeWorkout)
        try read(.done, &done); try read(.moved, &moved); try read(.water, &water); try read(.settings, &settings)
        try read(.savedFoods, &savedFoods); try read(.savedMeals, &savedMeals); try read(.weights, &weights); try read(.steps, &steps)
        focus = try c.decodeIfPresent(FocusSession.self, forKey: .focus)
        try read(.focusLog, &focusLog)
    }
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
    var priority = 0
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
    /// The last few days including today, oldest first.
    static func last(_ count: Int, to now: Date) -> [Date] {
        let start = Calendar.current.startOfDay(for: now)
        return (0..<count).reversed().compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: start) }
    }
    static func add(_ days: Int, to key: String) -> String {
        guard let date = date(fromKey: key), let new = Calendar.current.date(byAdding: .day, value: days, to: date) else { return key }
        return Day.key(new)
    }
    static let letters = ["S", "M", "T", "W", "T", "F", "S"]
    static let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    static func list(_ days: Set<Int>) -> String {
        if days.count == 7 { return "Every day" }
        return days.sorted().map { names[$0 - 1] }.joined(separator: ", ")
    }
}

extension AppData {
    /// Everything that belongs on a day, in order.
    func rows(on now: Date) -> [DayRow] {
        let today = Day.key(now)
        let weekday = Day.weekday(now)
        let ticks = done[today] ?? [:]
        let later = moved[today] ?? [:]
        var out: [DayRow] = []

        for item in items {
            let isToday = item.isRoutine ? item.weekdays.contains(weekday) : showsOneOff(item, today)
            guard isToday else { continue }
            let key = item.id.uuidString
            out.append(DayRow(id: key, source: .item(item.id), title: item.title, note: item.note,
                              icon: item.isRoutine ? "repeat" : "list",
                              minutes: later[key] ?? item.minutes, doneAt: ticks[key], priority: item.priority?.rawValue ?? 0))
        }
        if settings.showMedicine {
            for dose in doses(on: now) {
                var row = dose
                row.minutes = later[dose.id] ?? dose.minutes
                out.append(row)
            }
        }
        if settings.showWorkouts {
            for routine in routines where routine.weekdays.contains(weekday) {
                let key = routine.id.uuidString
                let count = routine.exercises.count
                let note = count == 1 ? "1 exercise" : "\(count) exercises"
                out.append(DayRow(id: key, source: .workout(routine.id), title: routine.name, note: note,
                                  icon: "dumbbell", minutes: later[key] ?? routine.minutes, doneAt: ticks[key]))
            }
        }
        return out.sorted { ($0.minutes ?? 9999, -$0.priority, $0.title) < ($1.minutes ?? 9999, -$1.priority, $1.title) }
    }

    /// Open tasks and routines, most important first.
    func topTasks(on now: Date) -> [DayRow] {
        rows(on: now).filter { if case .item = $0.source { return !$0.isDone } else { return false } }
            .sorted { (-$0.priority, $0.minutes ?? 9999, $0.title) < (-$1.priority, $1.minutes ?? 9999, $1.title) }
    }

    /// A one-off task shows on its day, and carries over until it's done.
    private func showsOneOff(_ item: PlanItem, _ today: String) -> Bool {
        if item.day == today { return true }
        guard item.day < today else { return false }
        let key = item.id.uuidString
        return !done.contains { $0.key != today && $0.value[key] != nil }
    }

    func doses(on now: Date) -> [DayRow] {
        let ticks = done[Day.key(now)] ?? [:]
        var out: [DayRow] = []
        for med in medicines {
            for time in med.times {
                let key = "\(med.id.uuidString)-\(time)"
                out.append(DayRow(id: key, source: .medicine(med.id), title: med.name, note: med.dose,
                                  icon: "pill", minutes: time, doneAt: ticks[key]))
            }
        }
        return out.sorted { ($0.minutes ?? 0) < ($1.minutes ?? 0) }
    }

    func eaten(on day: String) -> Nutrients {
        foods.filter { $0.day == day }.reduce(Nutrients()) { $0 + $1.nutrients }
    }

    /// Minutes trained on each of the last seven days, oldest first.
    func trainedWeek(to now: Date) -> [(date: Date, minutes: Int)] {
        Day.last(7, to: now).map { date in
            let key = Day.key(date)
            return (date, workouts.filter { Day.key($0.start) == key }.reduce(0) { $0 + $1.lengthInMinutes })
        }
    }

    func focusMinutes(on day: String) -> Int { focusLog.filter { $0.day == day }.reduce(0) { $0 + $1.minutes } }
}
