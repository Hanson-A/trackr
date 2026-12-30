import ActivityKit
import AlarmKit
import AppIntents
import Foundation

// Runs and walks: what's kept, and the maths. Nothing here touches the GPS, so it's the same on the widget and in the app.

enum RunKind: String, Codable, CaseIterable, Identifiable {
    case run, walk
    var id: String { rawValue }
    var label: String { self == .run ? "Run" : "Walk" }
    var icon: String { rawValue }
}

/// A finished run or walk. The map isn't in here: routes have their own files, so they never end up in an export.
struct RunLog: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind = RunKind.run
    var start = Date()
    var end = Date()
    /// Time spent moving, without the pauses.
    var seconds = 0.0
    var meters = 0.0
    var steps = 0
    var calories = 0
    var treadmill = false
    /// Seconds in when each 100 metres was reached. Kilometres and miles are both worked out from it.
    var hundreds: [Double] = []
    /// Treadmill only: what the phone counted before anything was corrected.
    var counted: Double?

    /// Seconds for one kilometre or mile, or nil when it's too short to say.
    func pace(miles: Bool) -> Double? { Runs.pace(meters: meters, seconds: seconds, miles: miles) }

    var name: String {
        let hour = Calendar.current.component(.hour, from: start)
        let when = hour < 5 ? "Night" : hour < 12 ? "Morning" : hour < 17 ? "Afternoon" : hour < 21 ? "Evening" : "Night"
        return "\(when) \(kind.label.lowercased())"
    }

    struct Split: Equatable { var number: Int; var meters: Double; var seconds: Double }

    /// How far in, in seconds, a distance was reached.
    func time(at distance: Double) -> Double {
        guard distance > 0 else { return 0 }
        let i = Int(distance / 100)
        let before = i == 0 ? (0.0, 0.0) : i <= hundreds.count ? (Double(i) * 100, hundreds[i - 1]) : (Double(hundreds.count) * 100, hundreds.last ?? 0)
        let after = i < hundreds.count ? (Double(i + 1) * 100, hundreds[i]) : (meters, seconds)
        guard after.0 > before.0 else { return after.1 }
        return before.1 + (after.1 - before.1) * min(1, (distance - before.0) / (after.0 - before.0))
    }

    /// Each kilometre or mile, with whatever was left over at the end.
    func splits(miles: Bool) -> [Split] {
        let unit = miles ? Runs.mile : 1000
        var out: [Split] = [], from = 0.0
        for n in 1...(Int(meters / unit) + 1) {
            let to = min(meters, Double(n) * unit)
            guard to - (Double(n) - 1) * unit > 20 else { break }
            let t = to == meters ? seconds : time(at: to)
            out.append(Split(number: n, meters: to - (Double(n) - 1) * unit, seconds: t - from))
            from = t
        }
        return out
    }

    /// The same run at a corrected distance, with the pace changes kept where they were.
    func corrected(to new: Double) -> RunLog {
        guard meters > 0, new > 0 else { return self }
        var out = self
        out.meters = new
        out.hundreds = new < 100 ? [] : (1...Int(new / 100)).map { (time(at: Double($0) * 100 * meters / new) * 10).rounded() / 10 }
        return out
    }
}

struct RoutePoint: Codable, Equatable {
    var lat: Double
    var lon: Double
    /// Goes up after each pause, so the line isn't drawn across it.
    var part: Int
}

enum Runs {
    static let mile = 1609.344

    static func distance(_ meters: Double, miles: Bool) -> String { String(format: "%.2f", locale: Locale(identifier: "en_CA"), meters / (miles ? mile : 1000)) }
    static func unit(_ miles: Bool) -> String { miles ? "mi" : "km" }

    static func pace(meters: Double, seconds: Double, miles: Bool) -> Double? {
        guard meters >= 20, seconds > 0 else { return nil }
        let pace = seconds / meters * (miles ? mile : 1000)
        return pace < 6000 ? pace : nil
    }
    /// 12:19
    static func paceText(_ seconds: Double?) -> String {
        guard let seconds else { return "--:--" }
        let s = Int(seconds.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
    /// 1:24:44, or 5:02
    static func time(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// The ACSM's walking and running equations on flat ground. A fast walk is worked out as a run, which is what it costs.
    static func calories(meters: Double, seconds: Double, kg: Double) -> Int {
        guard seconds > 0 else { return 0 }
        let speed = meters / seconds * 60
        let oxygen = 3.5 + speed * (speed > 120 ? 0.2 : 0.1)
        return Int((oxygen / 1000 * kg * 5 * seconds / 60).rounded())
    }

    /// Metres between two places. Flat maths is right to the centimetre over the few metres between points.
    static func apart(_ a: (lat: Double, lon: Double), _ b: (lat: Double, lon: Double)) -> Double {
        let k = 111_194.93
        let y = (b.lat - a.lat) * k, x = (b.lon - a.lon) * k * cos((a.lat + b.lat) / 2 * .pi / 180)
        return (x * x + y * y).squareRoot()
    }

    /// Leaves off both ends, so a shared map doesn't show a front door.
    static func hidingEnds(_ points: [RoutePoint], by wanted: Double = 200) -> [RoutePoint] {
        guard points.count > 2 else { return [] }
        var far = [0.0]
        for i in 1..<points.count {
            let step = points[i].part == points[i - 1].part ? apart((points[i - 1].lat, points[i - 1].lon), (points[i].lat, points[i].lon)) : 0
            far.append(far[i - 1] + step)
        }
        let total = far.last ?? 0, cut = min(wanted, total * 0.2)
        let first = points[0], last = points[points.count - 1]
        // Anywhere near the start or finish goes, even if the route only passes by. What's left isn't joined up across the gap.
        var out: [RoutePoint] = [], part = 0, joined = false
        for (i, p) in points.enumerated() {
            guard far[i] >= cut, far[i] <= total - cut, apart((p.lat, p.lon), (first.lat, first.lon)) >= cut * 0.6,
                  apart((p.lat, p.lon), (last.lat, last.lon)) >= cut * 0.6 else { joined = false; continue }
            if !joined || p.part != points[i - 1].part { part += 1 }
            joined = true
            out.append(RoutePoint(lat: p.lat, lon: p.lon, part: part))
        }
        return out
    }
}

/// Turns the phone's jumpy positions into a steady line. Standing still adds nothing, and wild jumps are thrown out.
struct RouteFilter {
    private var lat = 0.0, lon = 0.0, variance = -1.0, time = 0.0
    private var anchor: (lat: Double, lon: Double, time: Double)?
    private var odd = 0

    /// Gives the next point on the line and the metres it added, or nil when there's nothing worth adding.
    mutating func add(lat newLat: Double, lon newLon: Double, accuracy: Double, time now: Double) -> (lat: Double, lon: Double, meters: Double)? {
        guard accuracy > 0, accuracy <= 30 else { return nil }
        let error = max(accuracy, 3)
        guard variance >= 0, let from = anchor else { return restart(newLat, newLon, error, now) }
        let gap = now - time
        guard gap > 0 else { return nil }
        // Nobody runs 12 metres a second. If it keeps saying so, that's where you really are.
        if Runs.apart((from.lat, from.lon), (newLat, newLon)) > 12 * max(1, now - from.time) + error {
            odd += 1
            return odd < 5 ? nil : restart(newLat, newLon, error, now)
        }
        odd = 0
        variance += gap * 9
        let trust = variance / (variance + error * error)
        lat += trust * (newLat - lat); lon += trust * (newLon - lon)
        variance *= 1 - trust
        time = now
        let moved = Runs.apart((from.lat, from.lon), (lat, lon))
        guard moved >= max(4, error * 0.4) else { return nil }
        anchor = (lat, lon, now)
        return (lat, lon, moved)
    }

    private mutating func restart(_ newLat: Double, _ newLon: Double, _ error: Double, _ now: Double) -> (lat: Double, lon: Double, meters: Double) {
        lat = newLat; lon = newLon; variance = error * error; time = now; odd = 0
        anchor = (lat, lon, now)
        return (lat, lon, 0)
    }
}

/// A run that's still going. It's written to a file as it goes, so it survives the app being closed.
struct LiveRun: Codable, Equatable {
    struct Part: Codable, Equatable { var from: Date; var to: Date? }
    var id = UUID()
    var kind: RunKind
    var treadmill: Bool
    var parts: [Part]
    var meters = 0.0
    var steps = 0
    /// Metres from the step counter alone, before learning your stride.
    var counted = 0.0
    var points: [RoutePoint] = []
    var hundreds: [Double] = []
    private var lastTime = 0.0

    init(kind: RunKind, treadmill: Bool, start: Date = Date()) {
        self.kind = kind
        self.treadmill = treadmill
        parts = [Part(from: start)]
    }

    var isPaused: Bool { parts.last?.to != nil }
    func seconds(at now: Date) -> Double { parts.reduce(0) { $0 + max(0, ($1.to ?? now).timeIntervalSince($1.from)) } }

    /// Moves on to a new total distance, noting when each 100 metres went by.
    mutating func advance(to new: Double, at time: Double) {
        guard new > meters else { return }
        while Double(hundreds.count + 1) * 100 <= new {
            let mark = Double(hundreds.count + 1) * 100
            let t = lastTime + (time - lastTime) * (mark - meters) / (new - meters)
            hundreds.append((max(t, hundreds.last ?? 0) * 10).rounded() / 10)
        }
        meters = new
        lastTime = time
    }

    func log(kg: Double, at now: Date) -> RunLog {
        let seconds = seconds(at: now)
        return RunLog(id: id, kind: kind, start: parts.first?.from ?? now, end: parts.last?.to ?? now, seconds: seconds.rounded(), meters: meters, steps: steps,
                      calories: Runs.calories(meters: meters, seconds: seconds, kg: kg), treadmill: treadmill, hundreds: hundreds, counted: treadmill ? counted : nil)
    }
}

/// How well the step counter's distance fits you, learned from GPS runs and from what a treadmill says.
struct Strides: Codable, Equatable {
    var run: Double?
    var walk: Double?
    func factor(_ kind: RunKind) -> Double { (kind == .run ? run : walk) ?? 1 }
    /// `weight` is how much to believe the new measurement over the old ones.
    mutating func learn(_ kind: RunKind, counted: Double, real: Double, weight: Double) {
        guard counted > 200, real > 0 else { return }
        let new = real / counted
        guard (0.5...2).contains(new) else { return }
        let old = kind == .run ? run : walk
        let value = old.map { $0 * (1 - weight) + new * weight } ?? new
        if kind == .run { run = value } else { walk = value }
    }
}

// MARK: Lock Screen

struct RunAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var kind: RunKind
        var meters: Double
        var miles: Bool
        /// When it would have started without any pauses, so the clock can run by itself.
        var since: Date
        /// Seconds so far, while paused.
        var paused: Double?
        var look: Look
        var pace: Double?
    }
}

@MainActor enum RunRemote { static var toggle: (() async -> Void)? }

struct RunToggleIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause or resume a run"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult {
        await RunRemote.toggle?()
        return .result()
    }
}

// MARK: Reminders

/// How a reminder comes: how early, and whether it rings like an alarm.
struct Nudge: Codable, Equatable, Hashable {
    var before = 0
    var alarm = false
    static let choices = [0, 5, 10]
    static func label(_ before: Int) -> String { before == 0 ? "At the time" : "\(before) min before" }
}

/// Nothing extra goes with an alarm. AlarmKit wants a type for it anyway.
struct AlarmNote: AlarmMetadata {}
