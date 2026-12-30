import ActivityKit
import Combine
import CoreLocation
import CoreMotion
import Foundation
import os

/// The lines on the map, one file per run. They stay on this phone and aren't part of the export.
enum Routes {
    private static let folder = URL.documentsDirectory.appending(path: "routes")
    private static func file(_ id: UUID) -> URL { folder.appending(path: id.uuidString + ".json") }

    static func save(_ points: [RoutePoint], for id: UUID) {
        guard !Demo.on, !points.isEmpty, let raw = try? JSONEncoder().encode(points) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? raw.write(to: file(id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    static func load(_ id: UUID) -> [RoutePoint] {
        if Demo.on { return Demo.route }
        guard let raw = try? Data(contentsOf: file(id)) else { return [] }
        return (try? JSONDecoder().decode([RoutePoint].self, from: raw)) ?? []
    }
    static func delete(_ id: UUID) { if !Demo.on { try? FileManager.default.removeItem(at: file(id)) } }
    static func deleteAll() { if !Demo.on { try? FileManager.default.removeItem(at: folder) } }
}

/// Follows a run or walk while it's going: GPS outside, the step counter on a treadmill.
@MainActor final class RunEngine: NSObject, ObservableObject {
    enum Signal { case good, searching, weak, blocked, rough, noSteps }

    static let shared = RunEngine()

    @Published private(set) var live: LiveRun?
    @Published private(set) var signal = Signal.good
    @Published var showing = false
    /// The one that just finished, shown until you close it.
    @Published var finished: RunLog?

    private lazy var manager: CLLocationManager = {
        let m = CLLocationManager()
        m.delegate = self
        m.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        m.distanceFilter = kCLDistanceFilterNone
        m.activityType = .fitness
        m.pausesLocationUpdatesAutomatically = false
        m.showsBackgroundLocationIndicator = true
        return m
    }()
    private var pedometer: CMPedometer?
    private var filter = RouteFilter()
    /// Steps and counted metres from before this part.
    private var before = (steps: 0, counted: 0.0)
    private var saved = Date.distantPast
    private var told = (meters: -100.0, at: Date.distantPast)
    private var demo: Timer?

    private var store: Store { Store.shared }
    private static let draft = URL.documentsDirectory.appending(path: "run-now.json")

    override init() {
        super.init()
        guard !Demo.on, let raw = try? Data(contentsOf: Self.draft), var old = try? JSONDecoder().decode(LiveRun.self, from: raw) else { return }
        // The app was closed in the middle of it. It waits, paused at the last moment it knew about.
        if !old.isPaused {
            let last = (try? FileManager.default.attributesOfItem(atPath: Self.draft.path(percentEncoded: false))[.modificationDate]) as? Date
            old.parts[old.parts.count - 1].to = max(old.parts[old.parts.count - 1].from, last ?? Date())
        }
        live = old
    }

    private static let log = Logger(subsystem: "com.hanson.trackr", category: "run")

    // MARK: The buttons

    func start(_ kind: RunKind, treadmill: Bool) {
        guard live == nil else { showing = true; return }
        finished = nil
        live = LiveRun(kind: kind, treadmill: treadmill)
        showing = true
        listen()
    }

    func toggle() async {
        guard let run = live else { return }
        if run.isPaused {
            live?.parts.append(.init(from: Date(), to: nil))
            listen()
        } else {
            await pause()
        }
        tell(force: true)
        save(force: true)
    }

    private func pause() async {
        guard let run = live, !run.isPaused, let from = run.parts.last?.from else { return }
        let now = Date()
        live?.parts[run.parts.count - 1].to = now
        quiet()
        // The counter runs a little behind, so it's asked once more for the whole part.
        if let last = await Self.count(from: from, to: now) { counted(last.steps, last.meters, at: now) }
    }

    /// Ends it and keeps it, unless nothing happened.
    func finish() async {
        await pause()
        guard let run = live else { return }
        let kg = store.data.weights.last?.kg ?? 75
        let log = run.log(kg: kg, at: Date())
        if !run.treadmill, run.meters > 1000 { store.data.settings.strides.learn(run.kind, counted: run.counted, real: run.meters, weight: 0.3) }
        Routes.save(run.points, for: log.id)
        store.data.runs.append(log)
        finished = log
        clear()
        if store.settings.health { await HealthSync.shared.askForRuns(store) }
    }

    func discard() {
        quiet()
        clear()
        showing = false
    }

    private func clear() {
        live = nil
        try? FileManager.default.removeItem(at: Self.draft)
        tell(force: true)
    }

    // MARK: Listening

    private func listen() {
        guard let run = live else { return }
        filter = RouteFilter()
        before = (run.steps, run.counted)
        if Demo.on { return pretend() }
        if run.treadmill {
            // Keeps the clock and the Lock Screen right while the phone sits on the treadmill.
            StayAwake.shared.start("run")
        } else {
            signal = .searching
            switch manager.authorizationStatus {
            case .notDetermined: manager.requestWhenInUseAuthorization()
            case .denied, .restricted: signal = .blocked
            default: follow()
            }
        }
        guard CMPedometer.isStepCountingAvailable(), CMPedometer.authorizationStatus() != .denied else {
            if run.treadmill { signal = .noSteps }
            return
        }
        if run.treadmill { signal = .good }
        let counter = CMPedometer()
        pedometer = counter
        counter.startUpdates(from: run.parts.last?.from ?? Date()) { [weak self] data, error in
            let steps = data?.numberOfSteps.intValue, meters = data?.distance?.doubleValue
            Task { @MainActor in
                guard let self, self.pedometer === counter else { return }
                if let steps { self.counted(steps, meters, at: Date()) } else if error != nil, self.live?.treadmill == true { self.signal = .noSteps }
            }
        }
    }

    private func follow() {
        guard let run = live, !run.treadmill, !run.isPaused else { return }
        signal = manager.accuracyAuthorization == .reducedAccuracy ? .rough : .searching
        manager.allowsBackgroundLocationUpdates = true
        manager.startUpdatingLocation()
    }

    private func quiet() {
        pedometer?.stopUpdates()
        pedometer = nil
        demo?.invalidate()
        demo = nil
        StayAwake.shared.stop("run")
        guard !Demo.on, live?.treadmill == false else { return }
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
    }

    private static func count(from: Date, to: Date) async -> (steps: Int, meters: Double?)? {
        guard !Demo.on, CMPedometer.isStepCountingAvailable(), CMPedometer.authorizationStatus() == .authorized else { return nil }
        let pedometer = CMPedometer()
        return await withCheckedContinuation { done in
            pedometer.queryPedometerData(from: from, to: to) { data, _ in
                _ = pedometer
                done.resume(returning: data.map { ($0.numberOfSteps.intValue, $0.distance?.doubleValue) })
            }
        }
    }

    /// Totals from the step counter for this part.
    private func counted(_ steps: Int, _ meters: Double?, at now: Date) {
        guard var run = live else { return }
        run.steps = max(run.steps, before.steps + steps)
        // A phone that can't tell distance gets a usual step for its owner's height.
        let step = store.settings.body.cm / 100 * (run.kind == .run ? 0.6 : 0.414)
        run.counted = max(run.counted, before.counted + (meters ?? Double(steps) * step))
        if run.treadmill { run.advance(to: run.counted * store.settings.strides.factor(run.kind), at: run.seconds(at: now)) }
        live = run
        tell()
        save()
    }

    fileprivate func moved(_ places: [CLLocation]) {
        guard var run = live, !run.treadmill, !run.isPaused, let from = run.parts.last?.from else { return }
        for place in places where place.timestamp >= from && abs(place.timestamp.timeIntervalSinceNow) < 60 {
            signal = place.horizontalAccuracy < 0 || place.horizontalAccuracy > 30 ? .weak : .good
            guard let next = filter.add(lat: place.coordinate.latitude, lon: place.coordinate.longitude,
                                        accuracy: place.horizontalAccuracy, time: place.timestamp.timeIntervalSinceReferenceDate) else { continue }
            run.points.append(RoutePoint(lat: next.lat, lon: next.lon, part: run.parts.count))
            run.advance(to: run.meters + next.meters, at: run.seconds(at: place.timestamp))
        }
        if manager.accuracyAuthorization == .reducedAccuracy { signal = .rough }
        live = run
        tell()
        save()
    }

    fileprivate func allowed() {
        guard let run = live, !run.treadmill, !run.isPaused else { return }
        switch manager.authorizationStatus {
        case .notDetermined: break
        case .denied, .restricted: signal = .blocked
        default: follow()
        }
    }

    // MARK: Keeping up

    private func save(force: Bool = false) {
        guard !Demo.on, let run = live, force || Date().timeIntervalSince(saved) > 10 else { return }
        saved = Date()
        guard let raw = try? JSONEncoder().encode(run) else { return }
        try? raw.write(to: Self.draft, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// The Lock Screen. The clock runs by itself there, so it only hears about distance now and then.
    private func tell(force: Bool = false) {
        guard force || (live.map { abs($0.meters - told.meters) >= 10 } ?? true && Date().timeIntervalSince(told.at) > 4) else { return }
        told = (live?.meters ?? -100, Date())
        let run = live, now = Date()
        let state = run.map { run in
            let seconds = run.seconds(at: now)
            return RunAttributes.ContentState(kind: run.kind, meters: run.meters, miles: store.settings.miles, since: now.addingTimeInterval(-seconds),
                                              paused: run.isPaused ? seconds : nil, look: store.settings.look,
                                              pace: Runs.pace(meters: run.meters, seconds: seconds, miles: store.settings.miles))
        }
        Task {
            let open = Activity<RunAttributes>.activities
            guard let state else {
                for one in open { await one.end(nil, dismissalPolicy: .immediate) }
                return
            }
            let content = ActivityContent(state: state, staleDate: nil)
            if let one = open.first(where: { $0.activityState == .active || $0.activityState == .stale }) {
                await one.update(content)
            } else if ActivityAuthorizationInfo().areActivitiesEnabled {
                do { _ = try Activity.request(attributes: RunAttributes(), content: content) }
                catch { Self.log.error("Lock Screen run: \(error, privacy: .public)") }
            } else { Self.log.error("Lock Screen run: turned off in Settings") }
        }
    }

    /// Follows the sample route, for the pictures.
    private func pretend() {
        signal = .good
        var i = live?.points.count ?? 0
        demo = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, var run = self.live, !run.isPaused else { return }
                let time = run.seconds(at: Date())
                run.steps += 6
                if run.treadmill { run.counted += 5; run.advance(to: run.counted, at: time) }
                else if i < Demo.route.count {
                    let p = Demo.route[i]
                    let step = run.points.last.map { Runs.apart(($0.lat, $0.lon), (p.lat, p.lon)) } ?? 0
                    run.points.append(RoutePoint(lat: p.lat, lon: p.lon, part: run.parts.count))
                    run.advance(to: run.meters + step, at: time)
                    i += 1
                }
                self.live = run
                self.tell()
            }
        }
        tell(force: true)
    }

    /// What the treadmill said. It fixes this run, and teaches the app your stride for the next one.
    func correct(_ log: RunLog, to meters: Double) {
        guard meters > 0, let i = store.data.runs.firstIndex(where: { $0.id == log.id }) else { return }
        var new = store.data.runs[i].corrected(to: meters)
        new.calories = Runs.calories(meters: meters, seconds: new.seconds, kg: store.data.weights.last?.kg ?? 75)
        store.data.runs[i] = new
        if finished?.id == new.id { finished = new }
        if let counted = new.counted { store.data.settings.strides.learn(new.kind, counted: counted, real: meters, weight: 0.6) }
    }

    func delete(_ log: RunLog) {
        store.data.runs.removeAll { $0.id == log.id }
        Routes.delete(log.id)
    }
}

extension RunEngine: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated { moved(locations) }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated { allowed() }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // It keeps trying by itself, for example inside a tunnel.
        MainActor.assumeIsolated { if signal == .good { signal = .searching } }
    }
}
