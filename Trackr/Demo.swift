import Foundation

/// Sample data for the simulator screenshots. It's never saved, and isn't in the app you install.
enum Demo {
    #if DEBUG
    static let on = ProcessInfo.processInfo.arguments.contains("-demo")
    static let fast = ProcessInfo.processInfo.arguments.contains("-fast")
    /// Lets the widget test tick something while the sample data is in use.
    static let taps = ProcessInfo.processInfo.arguments.contains("-taps")
    static let runs = ProcessInfo.processInfo.arguments.contains("-runs")
    /// A loop around Quidi Vidi Lake, for the pictures.
    static let route: [RoutePoint] = (0...220).map { i in
        let a = Double(i) / 220 * 2 * .pi, wobble = 1 + 0.06 * sin(a * 5) + 0.03 * cos(a * 11)
        let x = 0.0098 * cos(a) * wobble, y = 0.0016 * sin(a) * wobble
        return RoutePoint(lat: 47.5788 + y + x * 0.36, lon: -52.6925 + x, part: 1)
    }
    static var page: YouPage? { on ? UserDefaults.standard.string(forKey: "page").flatMap(YouPage.init) : nil }
    static var tab: AppTab { AppTab(rawValue: UserDefaults.standard.string(forKey: "tab") ?? "") ?? .today }
    /// Holds the opening animation still at this many seconds, to take its picture.
    static var splash: Double? { UserDefaults.standard.string(forKey: "splash").flatMap(Double.init) }
    static var sheet: String { on ? UserDefaults.standard.string(forKey: "sheet") ?? "" : "" }

    /// A file written by version 0.4, to check that updating keeps everything.
    private static let old = #"""
    {"items":[{"id":"6F1D3C5E-0B1A-4C57-9C57-0A1B2C3D4E5F","title":"Old routine","note":"","isRoutine":true,"weekdays":[1,2,3,4,5,6,7],"day":"2026-12-20","minutes":600,"remind":false}],"medicines":[],"foods":[{"id":"6F1D3C5E-0B1A-4C57-9C57-0A1B2C3D4E60","day":"TODAY","name":"Old lunch","kind":"meal","calories":640,"protein":30,"carbs":70,"fat":20}],"routines":[{"id":"6F1D3C5E-0B1A-4C57-9C57-0A1B2C3D4E61","name":"Old push day","exercises":[{"id":"6F1D3C5E-0B1A-4C57-9C57-0A1B2C3D4E62","name":"Chest Press (Machine)","sets":3}],"weekdays":[]}],"workouts":[{"id":"6F1D3C5E-0B1A-4C57-9C57-0A1B2C3D4E63","name":"Old push day","start":820000000,"end":820003000,"exercises":[{"id":"6F1D3C5E-0B1A-4C57-9C57-0A1B2C3D4E64","name":"Chest Press (Machine)","sets":[{"id":"6F1D3C5E-0B1A-4C57-9C57-0A1B2C3D4E65","weight":130,"reps":12,"done":true}]}]}],"done":{},"moved":{},"water":{"TODAY":3},"settings":{"name":"Hanson","theme":"dark","showNutrition":true,"showMedicine":true,"showWater":true,"showSteps":true,"showWorkouts":true,"calorieGoal":2500,"proteinGoal":150,"carbsGoal":250,"fatGoal":80,"waterGoal":8,"stepGoal":8000,"restSeconds":90}}
    """#

    static var data: AppData {
        var d = AppData()
        if UserDefaults.standard.string(forKey: "old") != nil {
            let text = old.replacingOccurrences(of: "TODAY", with: Day.key(Date()))
            return (try? JSONDecoder().decode(AppData.self, from: Data(text.utf8))) ?? d
        }
        guard UserDefaults.standard.string(forKey: "empty") == nil else { return d }
        let today = Day.key(Date())
        let everyDay = Set(1...7)
        let morning = DayRoutine(name: "Morning"), evening = DayRoutine(name: "Evening")
        d.dayRoutines = [morning, evening, DayRoutine(name: "Clean up", weekdays: [1, 4])]
        d.settings.name = "Hanson"
        // "ember" is light, "ember-dark" is dark, "ember-phone" follows the phone.
        let look = (UserDefaults.standard.string(forKey: "theme") ?? "").split(separator: "-")
        d.settings.theme = look.first.flatMap { ThemeID(rawValue: String($0)) } ?? .lemon
        d.settings.shade = look.last == "dark" ? .dark : look.last == "phone" ? .phone : .light
        d.items = [
            PlanItem(title: "Make the bed", minutes: 1, routine: morning.id),
            PlanItem(title: "Reply to emails", minutes: 2),
            PlanItem(title: "Finish the lab report", minutes: 1436, priority: .high),
            PlanItem(title: "Book the dentist", priority: .medium),
            PlanItem(title: "Study session", note: "Chapter 4 notes, 45 min", minutes: 1430, priority: .high),
            PlanItem(title: "Laundry", minutes: 1433, routine: evening.id),
            PlanItem(title: "Read 20 pages", isRoutine: true, weekdays: everyDay, minutes: 1439, routine: evening.id),
            PlanItem(title: "Call the bank", day: Day.add(-1, to: today))
        ]
        if UserDefaults.standard.string(forKey: "alarm") != nil {
            d.items.append(PlanItem(title: "Pack your bag", minutes: Day.minutes(Date()) + 1))
            d.items.append(PlanItem(title: "Leave for class", minutes: Day.minutes(Date()) + 4))
        }
        for item in d.items { d.remember(item) }
        for title in ["Get groceries", "Water the plants", "Get groceries"] { d.remember(PlanItem(title: title, day: Day.add(-3, to: today), minutes: 1080)) }
        let med = Medicine(name: "Medicine name", dose: "1 capsule", times: [485, 1438])
        d.medicines = [med]
        d.done[today] = [d.items[0].id.uuidString: Date(), d.items[1].id.uuidString: Date(),
                         "\(med.id.uuidString)-485": Date()]
        d.foods = [
            FoodEntry(name: "Tea", kind: .drink, calories: 30, carbs: 7, meal: .breakfast),
            FoodEntry(name: "Burger and drink", kind: .fastFood, calories: 760, protein: 48, carbs: 80, fat: 27, meal: .lunch),
            FoodEntry(name: "Yogurt", kind: .snack, calories: 385, protein: 40, carbs: 30, fat: 12, meal: .breakfast),
            FoodEntry(name: "Apple", kind: .fruit, calories: 95, carbs: 25, meal: .snacks)
        ]
        for back in 1...13 {
            let day = Day.add(-back, to: today)
            let kcal = 1850 + (back * 137) % 520
            d.foods.insert(FoodEntry(day: day, name: "Chicken and rice", calories: kcal, protein: 110 + back * 3, carbs: 210 + back, fat: 60, meal: .dinner), at: 0)
            if back % 3 == 0 { d.weights.insert(WeightEntry(day: day, kg: 74 + Double(back) * 0.12), at: 0) }
        }
        for (back, minutes) in [(0, 50), (1, 75), (3, 100), (4, 25), (6, 125)] {
            d.focusLog.append(FocusLog(day: Day.add(-back, to: today), end: Date(), minutes: minutes, title: "Study session"))
        }
        d.settings.focus.rounds = 4
        d.waterLog[today] = [Sip(ml: 500, at: .now.addingTimeInterval(-9000)), Sip(ml: 750, at: .now.addingTimeInterval(-3000))]
        let push = WorkoutRoutine(name: "Full Body", exercises: ["Chest Press (Machine)", "Seated Shoulder Press (Machine)",
                                  "Preacher Curl (Machine)", "Leg Press (Machine)"].map { Exercise(name: $0, sets: 2, rest: 0) },
                                  weekdays: everyDay, minutes: 1435)
        d.routines = [push, WorkoutRoutine(name: "Pull day", exercises: [Exercise(name: "Chest Supported Row (Machine)"), Exercise(name: "Lat Pulldown (Cable)"), Exercise(name: "Seated Row (Cable)")])]
        for (back, length) in [(6, 52), (4, 48), (2, 61)] {
            let start = Date().addingTimeInterval(Double(-back * 86400))
            d.workouts.append(WorkoutLog(routineID: push.id, name: "Full Body", start: start,
                                         end: start.addingTimeInterval(Double(length * 60)), exercises: [
                ExerciseLog(name: "Chest Press (Machine)", sets: [SetLog(weight: 130, reps: 12, done: true), SetLog(weight: 130, reps: 8, done: true)]),
                ExerciseLog(name: "Seated Shoulder Press (Machine)", sets: [SetLog(weight: 80, reps: 12, done: true), SetLog(weight: 80, reps: 8, done: true)])
            ]))
        }
        for (back, kind, km, pace, tread) in [(1, RunKind.walk, 6.87, 739.0, false), (2, .run, 5.02, 348, false), (4, .run, 3.4, 372, true), (6, .walk, 4.1, 702, false)] {
            let seconds = km * pace, start = Date().addingTimeInterval(Double(-back) * 86400)
            let hundreds = (1...Int(km * 10)).map { n in Double(n) * pace / 10 * (1 + 0.05 * sin(Double(n) / 6)) }
            d.runs.append(RunLog(kind: kind, start: start, end: start.addingTimeInterval(seconds), seconds: seconds, meters: km * 1000, steps: Int(km * (kind == .run ? 980 : 1340)),
                                 calories: Runs.calories(meters: km * 1000, seconds: seconds, kg: 74), treadmill: tread, hundreds: hundreds, counted: tread ? 3250 : nil))
        }
        // Friendlier sample names for the pictures in the guide.
        if UserDefaults.standard.string(forKey: "guide") != nil {
            d.settings.name = "Sam"
            d.medicines[0].name = "Vitamin D"; d.medicines[0].dose = "1 tablet"
            d.foods.removeAll { $0.day == today }
            d.foods += [
                FoodEntry(name: "Oatmeal with berries", kind: .meal, calories: 320, protein: 11, carbs: 54, fat: 7, meal: .breakfast),
                FoodEntry(name: "Orange juice", kind: .drink, calories: 110, protein: 2, carbs: 26, meal: .breakfast),
                FoodEntry(name: "Chicken wrap", kind: .fastFood, calories: 480, protein: 34, carbs: 46, fat: 17, meal: .lunch),
                FoodEntry(name: "Apple", kind: .fruit, calories: 95, carbs: 25, meal: .snacks)
            ]
            d.foods[d.foods.count - 2].fromPlan = true
            d.plannedFoods = [FoodEntry(name: "Salmon and rice", kind: .meal, calories: 610, protein: 42, carbs: 58, fat: 22, meal: .dinner),
                              FoodEntry(name: "Greek yogurt", kind: .snack, calories: 150, protein: 15, carbs: 12, fat: 4, meal: .snacks)]
            let next = Day.add(1, to: today)
            d.plannedFoods += [FoodEntry(day: next, name: "Eggs and toast", kind: .meal, calories: 340, protein: 19, carbs: 30, fat: 16, meal: .breakfast),
                               FoodEntry(day: next, name: "Turkey sandwich", kind: .meal, calories: 430, protein: 29, carbs: 48, fat: 13, meal: .lunch),
                               FoodEntry(day: next, name: "Pasta with chicken", kind: .meal, calories: 640, protein: 41, carbs: 78, fat: 17, meal: .dinner)]
        }
        if UserDefaults.standard.string(forKey: "sheet") == "train" {
            d.activeWorkout = WorkoutLog(routineID: push.id, name: "Full Body", start: Date().addingTimeInterval(-1458), exercises: [
                ExerciseLog(name: "Chest Press (Machine)", sets: [SetLog(weight: 130, reps: 12, done: true), SetLog(weight: 130, reps: 8)], rest: 0),
                ExerciseLog(name: "Seated Shoulder Press (Machine)", sets: [SetLog(weight: 80, reps: 12), SetLog(weight: 80, reps: 8)], rest: 90),
                ExerciseLog(name: "Preacher Curl (Machine)", sets: [SetLog()])
            ])
        }
        return d
    }
    #else
    static let on = false
    static let runs = false
    static let route: [RoutePoint] = []
    static let fast = false
    static let taps = false
    static let page: YouPage? = nil
    static var tab: AppTab { .today }
    static let splash: Double? = nil
    static var sheet: String { "" }
    static var data: AppData { AppData() }
    #endif
}
