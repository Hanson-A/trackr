import Foundation

/// Sample data for the simulator screenshots. It's never saved, and isn't in the app you install.
enum Demo {
    #if DEBUG
    static let on = ProcessInfo.processInfo.arguments.contains("-demo")
    static var tab: AppTab { AppTab(rawValue: UserDefaults.standard.string(forKey: "tab") ?? "") ?? .today }
    static var sheet: String { on ? UserDefaults.standard.string(forKey: "sheet") ?? "" : "" }

    static var data: AppData {
        var d = AppData()
        guard UserDefaults.standard.string(forKey: "empty") == nil else { return d }
        let today = Day.key(Date())
        let everyDay = Set(1...7)
        d.settings.name = "Hanson"
        d.settings.theme = ThemeID(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .lemon
        d.items = [
            PlanItem(title: "Make the bed", isRoutine: true, weekdays: everyDay, minutes: 1),
            PlanItem(title: "Reply to emails", minutes: 2),
            PlanItem(title: "Study session", note: "Chapter 4 notes, 45 min", minutes: 1430),
            PlanItem(title: "Laundry", isRoutine: true, weekdays: everyDay, minutes: 1433),
            PlanItem(title: "Read 20 pages", isRoutine: true, weekdays: everyDay, minutes: 1439)
        ]
        let med = Medicine(name: "Medicine name", dose: "1 capsule", times: [485, 1438])
        d.medicines = [med]
        d.done[today] = [d.items[0].id.uuidString: Date(), d.items[1].id.uuidString: Date(),
                         "\(med.id.uuidString)-485": Date()]
        d.foods = [
            FoodEntry(name: "Tea", kind: .drink, calories: 30, carbs: 7),
            FoodEntry(name: "Burger and drink", kind: .meal, calories: 760, protein: 48, carbs: 80, fat: 27),
            FoodEntry(name: "Yogurt", kind: .snack, calories: 385, protein: 40, carbs: 30, fat: 12),
            FoodEntry(name: "Apple", kind: .fruit, calories: 95, carbs: 25)
        ]
        d.water[today] = 5
        let push = WorkoutRoutine(name: "Push day", exercises: [Exercise(name: "Bench press"), Exercise(name: "Overhead press")],
                                  weekdays: everyDay, minutes: 1435)
        d.routines = [push, WorkoutRoutine(name: "Pull day", exercises: [Exercise(name: "Barbell row")])]
        for (back, length) in [(6, 52), (4, 48), (2, 61)] {
            let start = Date().addingTimeInterval(Double(-back * 86400))
            d.workouts.append(WorkoutLog(routineID: push.id, name: "Push day", start: start,
                                         end: start.addingTimeInterval(Double(length * 60)), exercises: [
                ExerciseLog(name: "Bench press", sets: [SetLog(weight: 145, reps: 8, done: true), SetLog(weight: 150, reps: 7, done: true)])
            ]))
        }
        if UserDefaults.standard.string(forKey: "sheet") == "train" {
            d.activeWorkout = WorkoutLog(routineID: push.id, name: "Push day", start: Date().addingTimeInterval(-1458), exercises: [
                ExerciseLog(name: "Bench press", sets: [SetLog(weight: 150, reps: 8, done: true), SetLog(weight: 152.5, reps: 7)]),
                ExerciseLog(name: "Overhead press", sets: [SetLog(weight: 40, reps: 10), SetLog(weight: 40, reps: 9)])
            ])
        }
        return d
    }
    #else
    static let on = false
    static var tab: AppTab { .today }
    static var sheet: String { "" }
    static var data: AppData { AppData() }
    #endif
}
