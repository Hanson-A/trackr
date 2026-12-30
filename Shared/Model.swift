import Foundation

// Everything the app stores. It all lives in one file on the phone.

struct PlanItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var title = ""
    var note = ""
    /// Only in files from before 0.7, when each repeating task carried its own days.
    var isRoutine = false
    var weekdays: Set<Int> = []
    /// The day a one-off task belongs to, as yyyy-MM-dd.
    var day = Day.key(Date())
    /// Minutes after midnight, or nil for any time.
    var minutes: Int?
    var remind = false
    var priority: Priority?
    /// The routine that repeats it. Nil means it's just for its day.
    var routine: UUID?
    /// How early the reminder comes, and if it rings. Nil is a notification at the time.
    var nudge: Nudge?
}

/// A task you've added before, so it can go on another day without typing it again.
struct KnownTask: Identifiable, Codable, Equatable {
    var id: String { Self.key(title) }
    var title: String
    var note = ""
    var minutes: Int?
    var priority: Priority?
    var uses = 1
    var last: String

    static func key(_ title: String) -> String { title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
}

/// A set of tasks that comes back on the days you pick.
struct DayRoutine: Identifiable, Codable, Equatable {
    var id = UUID()
    var name = ""
    /// 1 = Sunday ... 7 = Saturday
    var weekdays: Set<Int> = Set(1...7)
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
    var nudge: Nudge?
}

enum FoodKind: String, Codable, CaseIterable, Identifiable {
    case meal, fastFood, snack, fruit, drink
    var id: String { rawValue }
    var label: String { self == .fastFood ? "Fast food" : rawValue.capitalized }
    var icon: String {
        switch self {
        case .meal: return "bowl"
        case .fastFood: return "burger"
        case .snack: return "chips"
        case .fruit: return "apple"
        case .drink: return "soda"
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
    /// The foods in a meal that was logged as one thing.
    var items: [FoodEntry]?
    /// Came from the plan, so its tick can be taken back.
    var fromPlan: Bool?
    /// The repeating plan that put it there.
    var planID: UUID?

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

    /// Several foods as one line in the diary.
    init(id: UUID = UUID(), name: String = "", items: [FoodEntry], meal: Meal, day: String) {
        self.init(id: id, day: day, name: name.isEmpty ? Self.name(for: items) : name, kind: .meal, meal: meal)
        self.items = items
        set(items.reduce(Nutrients()) { $0 + $1.nutrients })
    }

    /// "Egg white and 2 more", for meals without a name.
    static func name(for items: [FoodEntry]) -> String {
        switch items.count {
        case 0: return "Meal"
        case 1: return items[0].name
        case 2: return "\(items[0].name) and \(items[1].name.prefix(1).lowercased() + items[1].name.dropFirst())"
        default: return "\(items[0].name) and \(items.count - 1) more"
        }
    }

    /// The same food in a different amount.
    func scaled(_ x: Double) -> FoodEntry {
        var new = self
        new.id = UUID()
        new.amount = amount.map { $0 * x }
        new.items = items.map { $0.map { $0.scaled(x) } }
        new.set(nutrients * x)
        return new
    }

    var amountText: String? {
        if let items { return items.count == 1 ? "1 food" : items.map(\.name).joined(separator: ", ") }
        guard let portion, let amount else { return nil }
        return portion.text(amount)
    }

    /// The line under the name: where it's from if it's off a menu, and how much.
    var detail: String? {
        guard food?.source == .menu, let brand = food?.brand else { return amountText }
        return amountText == "1 serving" ? brand : [brand, amountText].compactMap { $0 }.joined(separator: ", ")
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

    var isWeight: Bool { self == .gram || self == .ounce }

    private static let counted: Set<String> = ["cup", "slice", "piece", "serving", "scoop", "bowl", "can", "bottle", "bar"]

    func text(_ amount: Double) -> String {
        if isWeight { return "\(amount.formatted(.number.precision(.fractionLength(0...2)))) \(label)" }
        if amount == 1 { return label }
        let n = Amount.text(amount)
        guard label.hasPrefix("1 ") else { return "\(n) x \(label)" }
        // "3⅓ cups" rather than "3⅓ x cup"
        var words = label.dropFirst(2).split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard let first = words.first, Self.counted.contains(first) else { return "\(n) x \(label.dropFirst(2))" }
        if amount > 1 { words[0] = first + "s" }
        return "\(n) \(words.joined(separator: " "))"
    }
}

/// Always eight drops. What each one holds comes from the goal.
enum Water {
    /// Water used to be logged in eight drops. Only read to move old files over.
    static let drops = 8

    /// "1.25 / 2 L", and it keeps counting past the goal.
    static func progress(_ ml: Double, of goal: Double) -> String {
        func litres(_ x: Double) -> String { (x / 1000).formatted(.number.precision(.fractionLength(0...2))) }
        return "\(litres(ml)) / \(litres(goal)) L"
    }

    /// "750 ml", "1.25 L"
    static func text(_ ml: Double) -> String {
        ml < 999.5 ? "\(Int(ml.rounded())) ml" : "\((ml / 1000).formatted(.number.precision(.fractionLength(0...2)))) L"
    }
}

/// Amounts the way a recipe writes them: 3⅓ instead of 3.33.
enum Amount {
    static let parts: [(value: Double, text: String)] = [(0.25, "¼"), (1.0 / 3, "⅓"), (0.5, "½"), (2.0 / 3, "⅔"), (0.75, "¾")]

    static func text(_ n: Double) -> String {
        let whole = n.rounded(.down)
        if let part = parts.first(where: { abs(n - whole - $0.value) < 0.006 }) { return (whole > 0 ? "\(Int(whole))" : "") + part.text }
        return n.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
}

struct FoodItem: Codable, Equatable, Identifiable {
    enum Source: String, Codable { case usda, openFoodFacts, mine, menu }
    var id: String
    var name: String
    var brand: String?
    var kind = FoodKind.meal
    var per100 = Nutrients()
    var portions: [Portion] = []
    var source = Source.usda
    var isCommon: Bool?

    /// Foods typed in by hand or off a menu are per serving, so weighing them makes no sense.
    var choices: [Portion] { source == .mine || source == .menu ? portions : portions + [.gram, .ounce] }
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
        FoodItem(id: Self.prefix + id.uuidString, name: name, kind: .meal, per100: perServing,
                 portions: [Portion(label: "1 serving", grams: 100)], source: .mine)
    }
    static let prefix = "meal-"
}

struct WeightEntry: Codable, Equatable, Identifiable {
    var id: String { day }
    var day: String
    var kg: Double
    /// Came from Apple Health, so it isn't sent back there.
    var fromHealth: Bool?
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
    var dark = false
    var matchPhone = true
    var look: Look { Look(theme: theme, dark: dark, auto: matchPhone) }

    enum Shade { case phone, light, dark }
    var shade: Shade {
        get { matchPhone ? .phone : dark ? .dark : .light }
        set {
            matchPhone = newValue == .phone
            if newValue != .phone { dark = newValue == .dark }
        }
    }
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
    /// Cups of 250 ml, from before the goal was in millilitres. Only read to move old files over.
    var waterGoal = 8
    /// Millilitres a day, shared out over eight drops. Nil in files from before 0.6.
    var waterMl: Int?
    var waterTarget: Int { waterMl ?? waterGoal * 250 }
    var stepGoal = 8000
    var restSeconds = 90
    /// Adds an estimate of what steps and workouts burn to the calorie goal.
    var addBurned = false
    var weightInKg = false
    /// Runs and walks in miles instead of kilometres.
    var miles = false
    var strides = Strides()
    var goalWeight: Double?
    /// Minutes after midnight for each "log your food" reminder.
    var foodReminders: [Int] = []
    /// A nudge every morning to add anything extra for the day.
    var planReminder = true
    var planAt = 5 * 60
    var focus = FocusSettings()
    var body = BodyInfo()
    /// Shares with Apple Health, from this day on.
    var health = false
    var healthFrom: String?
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
        /// Steps are a guide, not a rule.
        var detail: String {
            switch self {
            case .low: return "A desk job or classes, and little or no exercise. Under 5,000 steps a day."
            case .light: return "On your feet part of the day, or light exercise 1 to 3 days a week. About 5,000 to 7,500 steps."
            case .active: return "On the move most of the day, or a proper workout 3 to 5 days a week. About 7,500 to 12,500 steps."
            case .high: return "A physical job, or hard training 6 to 7 days a week. Over 12,500 steps."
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
    /// Pounds a week, below zero to lose. Nil in files from before 0.12, which had a fixed list.
    var pace: Double?

    /// The fastest the app will plan for, either way.
    static let fastestLoss = 2.0, fastestGain = 1.0
    static let poundsInKg = 2.20462
    var weekly: Double { min(Self.fastestGain, max(-Self.fastestLoss, pace ?? aim.calories / 500)) }
    var lowest: Double { sex == .male ? 1500 : 1200 }

    /// What you'd eat to stay the same.
    func upkeep(kg: Double) -> Double {
        (10 * kg + 6.25 * cm - 5 * Double(age) + (sex == .male ? 5 : -161)) * activity.factor
    }
    /// The pace that's left when the calories can't go any lower.
    func realPace(kg: Double) -> Double { (max(lowest, upkeep(kg: kg) + weekly * 500) - upkeep(kg: kg)) / 500 }

    struct Plan: Equatable { var calories: Int; var protein: Int; var carbs: Int; var fat: Int }

    /// Mifflin-St Jeor for what the body uses, then 1.6 g of protein per kg, 28% fat, and carbs for the rest.
    func plan(kg: Double) -> Plan {
        // About 3,500 calories to a pound, so 500 a day for each pound a week.
        let kcal = (max(lowest, upkeep(kg: kg) + weekly * 500) / 10).rounded() * 10
        let protein = (kg * 1.6).rounded()
        let fat = (kcal * 0.28 / 9).rounded()
        return Plan(calories: Int(kcal), protein: Int(protein), carbs: Int(max(0, (kcal - protein * 4 - fat * 9) / 4).rounded()), fat: Int(fat))
    }
}

/// Water you drank. Amounts from before 0.12 have no time.
struct Sip: Identifiable, Codable, Equatable {
    var id = UUID()
    var ml: Double
    var at: Date?
}

/// A week of food that repeats, or two that take turns.
struct FoodPlan: Identifiable, Codable, Equatable {
    /// One food in a plan, on every day or on one weekday (1 is Sunday).
    struct Item: Identifiable, Codable, Equatable {
        var id = UUID()
        var weekday: Int?
        var entry: FoodEntry
    }
    static let longest = 12
    var id = UUID()
    var start: String
    var weeks = 4
    var first: [Item] = []
    /// The other week, when two take turns.
    var second: [Item]?

    var end: String { Day.add(weeks * 7 - 1, to: start) }

    /// The foods for a day, as new entries. The first week starts on the first day, whatever weekday that is.
    func foods(on day: String) -> [FoodEntry] {
        guard day >= start, day <= end, let from = Day.date(fromKey: start), let date = Day.date(fromKey: day) else { return [] }
        let days = Calendar.current.dateComponents([.day], from: from, to: date).day ?? 0
        let week = days / 7 % 2 == 1 ? second ?? first : first
        let weekday = Calendar.current.component(.weekday, from: date)
        return week.filter { $0.weekday == nil || $0.weekday == weekday }.map { item in
            var new = item.entry
            new.id = UUID(); new.day = day; new.fromPlan = nil; new.planID = id
            return new
        }
    }
}

struct AppData: Codable, Equatable {
    var items: [PlanItem] = []
    var dayRoutines: [DayRoutine] = []
    /// Nil in files from before 0.7.
    var knownTasks: [KnownTask]?
    var medicines: [Medicine] = []
    var foods: [FoodEntry] = []
    /// Food planned for a day but not eaten yet. Kept apart, so nothing counts it.
    var plannedFoods: [FoodEntry] = []
    var foodPlans: [FoodPlan] = []
    /// food -> the icon you chose for it
    var foodIcons: [String: String] = [:]
    var routines: [WorkoutRoutine] = []
    var folders: [String]?
    var workouts: [WorkoutLog] = []
    var activeWorkout: WorkoutLog?
    var runs: [RunLog] = []
    /// day -> row key -> when it was ticked
    var done: [String: [String: Date]] = [:]
    /// day -> row key -> new time after tapping Later
    var moved: [String: [String: Int]] = [:]
    /// day -> each amount of water
    var waterLog: [String: [Sip]] = [:]
    /// day -> full drops, out of eight. From before 0.12, and empty once moved over.
    var water: [String: Int] = [:]
    /// day -> millilitres in one drop, so changing the goal doesn't rewrite older days
    var waterDrop: [String: Double] = [:]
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
        if let name = try c.decodeIfPresent(String.self, forKey: .theme) {
            // Before 0.8, "dark" was lemon on black, and the brighter themes only came dark.
            theme = name == "dark" ? .lemon : ThemeID(rawValue: name) ?? theme
            // Someone who already picked a look keeps it.
            matchPhone = false
            dark = ["dark", "ember", "cobalt", "sunset", "mint", "signal"].contains(name)
        }
        try read(.dark, &dark); try read(.matchPhone, &matchPhone)
        try read(.showNutrition, &showNutrition); try read(.showMedicine, &showMedicine)
        try read(.showWater, &showWater); try read(.showSteps, &showSteps)
        try read(.showWorkouts, &showWorkouts); try read(.showFocus, &showFocus)
        try read(.calorieGoal, &calorieGoal); try read(.proteinGoal, &proteinGoal)
        try read(.carbsGoal, &carbsGoal); try read(.fatGoal, &fatGoal)
        try read(.waterGoal, &waterGoal); waterMl = try c.decodeIfPresent(Int.self, forKey: .waterMl); try read(.stepGoal, &stepGoal); try read(.restSeconds, &restSeconds)
        try read(.addBurned, &addBurned); try read(.weightInKg, &weightInKg); try read(.miles, &miles); try read(.strides, &strides)
        goalWeight = try c.decodeIfPresent(Double.self, forKey: .goalWeight)
        try read(.foodReminders, &foodReminders); try read(.focus, &focus); try read(.body, &body)
        try read(.planReminder, &planReminder); try read(.planAt, &planAt)
        try read(.health, &health)
        healthFrom = try c.decodeIfPresent(String.self, forKey: .healthFrom)
    }
}

extension AppData {
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) throws { value = try c.decodeIfPresent(T.self, forKey: key) ?? value }
        try read(.items, &items); try read(.dayRoutines, &dayRoutines); try read(.medicines, &medicines); try read(.foods, &foods); try read(.plannedFoods, &plannedFoods); try read(.foodPlans, &foodPlans); try read(.foodIcons, &foodIcons); try read(.routines, &routines)
        groupOldRoutines()
        knownTasks = try c.decodeIfPresent([KnownTask].self, forKey: .knownTasks)
        if knownTasks == nil { for item in items.sorted(by: { $0.day < $1.day }) { remember(item) } }
        folders = try c.decodeIfPresent([String].self, forKey: .folders)
        try read(.workouts, &workouts); try read(.runs, &runs)
        activeWorkout = try c.decodeIfPresent(WorkoutLog.self, forKey: .activeWorkout)
        try read(.done, &done); try read(.moved, &moved); try read(.water, &water); try read(.settings, &settings)
        try read(.waterDrop, &waterDrop)
        if settings.waterMl == nil {
            let goal = max(1, settings.waterGoal)
            settings.waterMl = goal * 250
            for (day, cups) in water {
                water[day] = min(Water.drops, Int((Double(cups * Water.drops) / Double(goal)).rounded()))
                waterDrop[day] = Double(goal * 250) / Double(Water.drops)
            }
        }
        try read(.waterLog, &waterLog)
        for (day, drops) in water where drops > 0 && waterLog[day] == nil {
            let size = day == Day.key(Date()) ? Double(settings.waterTarget) / Double(Water.drops) : waterDrop[day] ?? Double(settings.waterTarget) / Double(Water.drops)
            waterLog[day] = [Sip(ml: (Double(drops) * size).rounded())]
        }
        water = [:]; waterDrop = [:]
        try read(.savedFoods, &savedFoods); try read(.savedMeals, &savedMeals); try read(.weights, &weights); try read(.steps, &steps)
        focus = try c.decodeIfPresent(FocusSession.self, forKey: .focus)
        try read(.focusLog, &focusLog)
    }
}

extension AppData {
    /// Repeating tasks used to carry their own days. Ones with the same days now share a routine.
    mutating func groupOldRoutines() {
        for i in items.indices where items[i].isRoutine {
            let days = items[i].weekdays
            if let same = dayRoutines.first(where: { $0.weekdays == days }) {
                items[i].routine = same.id
            } else {
                let new = DayRoutine(name: Day.list(days), weekdays: days)
                dayRoutines.append(new)
                items[i].routine = new.id
            }
            items[i].isRoutine = false
            items[i].weekdays = []
        }
    }

    func routine(of item: PlanItem) -> DayRoutine? { item.routine.flatMap { id in dayRoutines.first { $0.id == id } } }
    func tasks(in routine: UUID) -> [PlanItem] {
        items.filter { $0.routine == routine }.sorted { ($0.minutes ?? 9999, $0.title) < ($1.minutes ?? 9999, $1.title) }
    }

    mutating func remember(_ item: PlanItem) {
        let key = KnownTask.key(item.title)
        guard !key.isEmpty else { return }
        var all = knownTasks ?? []
        let old = all.first { $0.id == key }
        all.removeAll { $0.id == key }
        all.append(KnownTask(title: item.title, note: item.note, minutes: item.minutes, priority: item.priority,
                             uses: (old?.uses ?? 0) + 1, last: item.day))
        // Newest at the end, so the oldest go first when it's full.
        knownTasks = Array(all.suffix(300))
    }

    mutating func forgetTask(_ id: String) { knownTasks?.removeAll { $0.id == id } }

    /// Tasks from before that fit what's typed, the ones you use most first. Leaves out `titles`.
    func suggestions(for text: String, without titles: [String] = [], limit: Int = 12) -> [KnownTask] {
        let typed = KnownTask.key(text), skip = Set(titles.map(KnownTask.key))
        let found = (knownTasks ?? []).enumerated().filter { _, task in
            !skip.contains(task.id) && task.id != typed && (typed.isEmpty || task.id.contains(typed))
        }
        return found.sorted { a, b in
            let first = typed.isEmpty || a.element.id.hasPrefix(typed) == b.element.id.hasPrefix(typed)
            return first ? (a.element.uses, a.offset) > (b.element.uses, b.offset) : a.element.id.hasPrefix(typed)
        }
        .prefix(limit).map(\.element)
    }

    /// One-off tasks from the last two weeks that never got done. They don't move to today by themselves.
    func unfinished(before day: String) -> [PlanItem] {
        let oldest = Day.add(-14, to: day)
        return items.filter { item in
            item.routine == nil && item.day < day && item.day >= oldest && !done.values.contains { $0[item.id.uuidString] != nil }
        }
        .sorted { $0.day > $1.day }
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
    /// The name of the routine it came from.
    var routine: String?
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
        if days == [2, 3, 4, 5, 6] { return "Weekdays" }
        if days == [1, 7] { return "Weekends" }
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
            let routine = self.routine(of: item)
            // One-off tasks stay on their own day. Only routines bring tasks back.
            guard item.routine == nil ? item.day == today : routine?.weekdays.contains(weekday) == true else { continue }
            let key = item.id.uuidString
            out.append(DayRow(id: key, source: .item(item.id), title: item.title, note: item.note,
                              icon: routine == nil ? "list" : "repeat",
                              minutes: later[key] ?? item.minutes, doneAt: ticks[key], priority: item.priority?.rawValue ?? 0,
                              routine: routine?.name))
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

    /// Everything still open today for the widget: what's due by now, then high priority, then by time.
    func nextUp(on now: Date) -> [DayRow] {
        let soon = Day.minutes(now) + 30
        func rank(_ row: DayRow) -> Int { (row.minutes ?? 9999) <= soon ? 0 : row.priority == 3 ? 1 : 2 }
        return rows(on: now).filter { !$0.isDone }
            .sorted { (rank($0), $0.minutes ?? 9999, -$0.priority, $0.title) < (rank($1), $1.minutes ?? 9999, -$1.priority, $1.title) }
    }

    /// Open tasks, most important first.
    func topTasks(on now: Date) -> [DayRow] {
        rows(on: now).filter { if case .item = $0.source { return !$0.isDone } else { return false } }
            .sorted { (-$0.priority, $0.minutes ?? 9999, $0.title) < (-$1.priority, $1.minutes ?? 9999, $1.title) }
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

    /// Adds a medicine or changes one. A dose already taken today stays taken when its time moves.
    mutating func save(_ medicine: Medicine, today: String) {
        guard let i = medicines.firstIndex(where: { $0.id == medicine.id }) else { return medicines.append(medicine) }
        let old = medicines[i].times.sorted(), new = medicine.times.sorted()
        if old != new, old.count == new.count {
            let ticks = done[today] ?? [:], later = moved[today] ?? [:]
            for from in old { done[today]?["\(medicine.id.uuidString)-\(from)"] = nil; moved[today]?["\(medicine.id.uuidString)-\(from)"] = nil }
            for (from, to) in zip(old, new) {
                if let at = ticks["\(medicine.id.uuidString)-\(from)"] { done[today, default: [:]]["\(medicine.id.uuidString)-\(to)"] = at }
                // A time put off with Later only makes sense for the time it had.
                if from == to, let at = later["\(medicine.id.uuidString)-\(from)"] { moved[today, default: [:]]["\(medicine.id.uuidString)-\(to)"] = at }
            }
        }
        medicines[i] = medicine
    }

    /// Puts a repeating plan on its days. Days that are over, and today once a plan has started, keep what they have.
    mutating func save(_ plan: FoodPlan, today: String) {
        let old = foodPlans.first { $0.id == plan.id }
        let from = max(plan.start, old.map { $0.start <= today } == true ? Day.add(1, to: today) : today)
        clear(plan.id, from: old.map { $0.start <= today } == true ? Day.add(1, to: today) : today)
        for n in 0..<max(0, plan.weeks * 7) {
            let day = Day.add(n, to: plan.start)
            if day >= from { plannedFoods += plan.foods(on: day) }
        }
        if let i = foodPlans.firstIndex(where: { $0.id == plan.id }) { foodPlans[i] = plan } else { foodPlans.append(plan) }
    }

    mutating func delete(plan id: UUID, today: String) {
        clear(id, from: today)
        foodPlans.removeAll { $0.id == id }
    }

    private mutating func clear(_ plan: UUID, from day: String) { plannedFoods.removeAll { $0.planID == plan && $0.day >= day } }

    /// Millilitres so far.
    func water(on day: String) -> Double { waterLog[day, default: []].reduce(0) { $0 + $1.ml } }

    func planned(on day: String) -> Nutrients {
        plannedFoods.filter { $0.day == day }.reduce(Nutrients()) { $0 + $1.nutrients }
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
