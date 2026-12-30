import Foundation
import HealthKit

/// Sends food, water, weight and workouts to Apple Health, and reads steps and weight back.
@MainActor
final class HealthSync: ObservableObject {
    static let shared = HealthSync()

    @Published var problem: String?
    /// What the simulator test reads back.
    @Published var check: String?

    private let health = HKHealthStore()
    private var busy = false
    private static let key = "TrackrID"

    /// What's already in Health: our name for it, and what it said.
    private var sent: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "health.sent") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "health.sent") }
    }

    private static let food: [(HKQuantityTypeIdentifier, HKUnit, (Nutrients) -> Double?)] = [
        (.dietaryEnergyConsumed, .kilocalorie(), { $0.kcal }), (.dietaryProtein, .gram(), { $0.protein }),
        (.dietaryCarbohydrates, .gram(), { $0.carbs }), (.dietaryFatTotal, .gram(), { $0.fat }), (.dietaryFiber, .gram(), { $0.fiber }),
        (.dietarySugar, .gram(), { $0.sugar }), (.dietaryFatSaturated, .gram(), { $0.satFat }),
        (.dietarySodium, .gramUnit(with: .milli), { $0.sodium })
    ]
    private static let writes: Set<HKSampleType> = Set(food.map { HKQuantityType($0.0) as HKSampleType } + [HKQuantityType(.dietaryWater), HKQuantityType(.bodyMass), HKWorkoutType.workoutType(), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.activeEnergyBurned)] as [HKSampleType])
    private static let reads: Set<HKObjectType> = [HKQuantityType(.stepCount), HKQuantityType(.bodyMass)]

    /// Shows Apple's own screen, where each kind of data can be switched on or off.
    func turnOn(_ store: Store) async {
        problem = nil
        guard HKHealthStore.isHealthDataAvailable() else { return fail(store, "Apple Health isn't available on this device.") }
        do {
            try await health.requestAuthorization(toShare: Self.writes, read: Self.reads)
        } catch {
            return fail(store, "Apple Health didn't open. This copy of Trackr may have been signed without Health access.")
        }
        if store.settings.healthFrom == nil { store.data.settings.healthFrom = store.today }
        await sync(store.data)
        await readWeight(into: store)
    }

    private func fail(_ store: Store, _ text: String) {
        problem = text
        store.data.settings.health = false
    }

    // MARK: Sending

    private struct Item {
        var says: String
        var types: [HKSampleType]
        var samples: [HKQuantitySample] = []
        var workout: WorkoutLog?
        var run: RunLog?
    }

    private func items(_ data: AppData) -> [String: Item] {
        guard let from = data.settings.healthFrom else { return [:] }
        let now = Date()
        var out: [String: Item] = [:]

        func moment(_ day: String, _ minutes: Int) -> Date { min(now, Day.date(minutes: minutes, on: Day.date(fromKey: day) ?? now)) }
        func sample(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ value: Double, _ key: String, _ date: Date, _ name: String? = nil) -> HKQuantitySample {
            var about: [String: Any] = [Self.key: key]
            if let name { about[HKMetadataKeyFoodType] = name }
            return HKQuantitySample(type: HKQuantityType(id), quantity: HKQuantity(unit: unit, doubleValue: value), start: date, end: date, metadata: about)
        }

        for entry in data.foods where entry.day >= from {
            // The diary keeps meals rather than times, so each meal gets a usual time.
            let minutes = [Meal.breakfast: 8 * 60, .lunch: 12 * 60 + 30, .dinner: 18 * 60 + 30, .snacks: 15 * 60 + 30][entry.slot] ?? 720
            let n = entry.nutrients, key = "food-\(entry.id)", date = moment(entry.day, minutes)
            var item = Item(says: "\(entry.day) \(entry.slot) \(entry.name) \(Self.food.map { "\($0.2(n) ?? -1)" }.joined(separator: " "))",
                            types: Self.food.map { HKQuantityType($0.0) })
            item.samples = Self.food.compactMap { id, unit, value in
                guard let v = value(n), v > 0 else { return nil }
                return sample(id, unit, v, key, date, entry.name)
            }
            out[key] = item
        }
        for day in data.waterLog.keys where day >= from && data.water(on: day) > 0 {
            let key = "water-\(day)"
            let ml = data.water(on: day).rounded()
            out[key] = Item(says: "\(ml)", types: [HKQuantityType(.dietaryWater)],
                            samples: [sample(.dietaryWater, .literUnit(with: .milli), ml, key, moment(day, 12 * 60))])
        }
        for weight in data.weights where weight.day >= from && weight.fromHealth != true {
            let key = "weight-\(weight.day)"
            out[key] = Item(says: "\(weight.kg)", types: [HKQuantityType(.bodyMass)],
                            samples: [sample(.bodyMass, .gramUnit(with: .kilo), weight.kg, key, moment(weight.day, 8 * 60))])
        }
        for log in data.workouts where Day.key(log.start) >= from {
            guard let end = log.end, end > log.start else { continue }
            out["workout-\(log.id)"] = Item(says: "\(log.start.timeIntervalSince1970) \(end.timeIntervalSince1970) \(log.name)",
                                            types: [HKWorkoutType.workoutType()], workout: log)
        }
        for run in data.runs where Day.key(run.start) >= from && run.end > run.start {
            out["run-\(run.id)"] = Item(says: "\(run.start.timeIntervalSince1970) \(run.end.timeIntervalSince1970) \(run.meters) \(run.calories)",
                                        types: [HKWorkoutType.workoutType(), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.activeEnergyBurned)], run: run)
        }
        return out
    }

    /// Distance and calories weren't asked for before there were runs. Apple only shows its screen if something's new.
    func askForRuns(_ store: Store) async {
        guard store.settings.health, HKHealthStore.isHealthDataAvailable() else { return }
        try? await health.requestAuthorization(toShare: Self.writes, read: Self.reads)
        await sync(store.data)
    }

    /// Sends what's new or changed since last time, and removes what you deleted.
    func sync(_ data: AppData) async {
        guard data.settings.health, !busy, HKHealthStore.isHealthDataAvailable() else { return }
        busy = true
        defer { busy = false }
        let wanted = items(data)
        var done = sent
        let every = Self.writes
        for key in done.keys where wanted[key] == nil {
            if await remove(key, from: key.hasPrefix("food-") ? Self.food.map { HKQuantityType($0.0) } : Array(every)) { done[key] = nil }
        }
        for (key, item) in wanted where done[key] != item.says {
            if done[key] != nil {
                guard await remove(key, from: item.types) else { continue }
                done[key] = nil
            }
            // Types you switched off in Health are skipped.
            let allowed = item.samples.filter { health.authorizationStatus(for: $0.sampleType) == .sharingAuthorized }
            do {
                if let log = item.workout {
                    guard health.authorizationStatus(for: HKWorkoutType.workoutType()) == .sharingAuthorized else { continue }
                    try await save(log, key)
                } else if let run = item.run {
                    guard health.authorizationStatus(for: HKWorkoutType.workoutType()) == .sharingAuthorized else { continue }
                    try await save(run, key)
                } else {
                    guard !allowed.isEmpty else { continue }
                    try await health.save(allowed)
                }
                done[key] = item.says
            } catch { continue }
        }
        sent = done
        if Demo.on { await readBack() }
    }

    private func remove(_ key: String, from types: [HKSampleType]) async -> Bool {
        let ours = HKQuery.predicateForObjects(withMetadataKey: Self.key, allowedValues: [key])
        for type in types where health.authorizationStatus(for: type) == .sharingAuthorized {
            do { _ = try await health.deleteObjects(of: type, predicate: ours) }
            catch let error as HKError where error.code == .errorNoData { continue }
            catch { return false }
        }
        return true
    }

    private func save(_ log: WorkoutLog, _ key: String) async throws {
        guard let end = log.end else { return }
        let kind = HKWorkoutConfiguration()
        kind.activityType = .traditionalStrengthTraining
        kind.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: health, configuration: kind, device: .local())
        try await builder.beginCollection(at: log.start)
        try await builder.addMetadata([Self.key: key, HKMetadataKeyWorkoutBrandName: log.name])
        try await builder.endCollection(at: end)
        _ = try await builder.finishWorkout()
    }

    /// The run with its distance and calories. The map stays in Trackr.
    private func save(_ run: RunLog, _ key: String) async throws {
        let kind = HKWorkoutConfiguration()
        kind.activityType = run.kind == .run ? .running : .walking
        kind.locationType = run.treadmill ? .indoor : .outdoor
        let builder = HKWorkoutBuilder(healthStore: health, configuration: kind, device: .local())
        try await builder.beginCollection(at: run.start)
        let samples = [(HKQuantityTypeIdentifier.distanceWalkingRunning, HKUnit.meter(), run.meters), (.activeEnergyBurned, .kilocalorie(), Double(run.calories))]
            .filter { $0.2 > 0 && health.authorizationStatus(for: HKQuantityType($0.0)) == .sharingAuthorized }
            .map { HKQuantitySample(type: HKQuantityType($0.0), quantity: HKQuantity(unit: $0.1, doubleValue: $0.2), start: run.start, end: run.end, metadata: [Self.key: key]) }
        if !samples.isEmpty { try await builder.addSamples(samples) }
        // Pauses count as pauses, so Health shows the same time and pace.
        let paused = run.end.timeIntervalSince(run.start) - run.seconds
        if paused > 1 {
            let stop = run.end.addingTimeInterval(-paused)
            try await builder.addWorkoutEvents([HKWorkoutEvent(type: .pause, dateInterval: DateInterval(start: stop, duration: 0), metadata: nil),
                                                HKWorkoutEvent(type: .resume, dateInterval: DateInterval(start: run.end, duration: 0), metadata: nil)])
        }
        try await builder.addMetadata([Self.key: key, HKMetadataKeyIndoorWorkout: run.treadmill])
        try await builder.endCollection(at: run.end)
        _ = try await builder.finishWorkout()
    }

    // MARK: Reading

    private func sum(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, on date: Date) async -> Double? {
        let start = Calendar.current.startOfDay(for: date)
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return nil }
        let query = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(id), predicate: HKQuery.predicateForSamples(withStart: start, end: end)),
                                                options: .cumulativeSum)
        return try? await query.result(for: health)?.sumQuantity()?.doubleValue(for: unit)
    }

    /// Includes an Apple Watch, which the phone's own counter can't see.
    func steps(on date: Date) async -> Int? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        return await sum(.stepCount, .count(), on: date).map { Int($0) }
    }

    /// Weigh-ins from a scale or another app, for days without one here.
    func readWeight(into store: Store) async {
        guard store.settings.health, let from = store.settings.healthFrom, let start = Day.date(fromKey: from) else { return }
        let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.bodyMass), predicate: HKQuery.predicateForSamples(withStart: start, end: nil))],
                                            sortDescriptors: [SortDescriptor(\.startDate)])
        guard let found = try? await query.result(for: health) else { return }
        for sample in found where sample.sourceRevision.source != .default() {
            let day = Day.key(sample.startDate), kg = (sample.quantity.doubleValue(for: .gramUnit(with: .kilo)) * 10).rounded() / 10
            let old = store.data.weights.first { $0.day == day }
            if old == nil || (old?.fromHealth == true && old?.kg != kg) { store.logWeight(kg, on: day, fromHealth: true) }
        }
    }

    private func readBack() async {
        let kcal = await sum(.dietaryEnergyConsumed, .kilocalorie(), on: Date()) ?? 0
        let water = await sum(.dietaryWater, .literUnit(with: .milli), on: Date()) ?? 0
        check = "Health has \(Int(kcal.rounded())) Cals and \(Int(water)) ml today"
    }
}
