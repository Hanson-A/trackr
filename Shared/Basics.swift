import AppIntents
import SwiftUI

let outlineWidth: CGFloat = 1.4

struct Icon: View {
    /// Every icon in the app, a step smaller than the design's numbers.
    static let scale: CGFloat = 0.86
    var name: String
    var size: CGFloat = 24
    init(_ name: String, size: CGFloat = 24) {
        self.name = name
        self.size = size
    }
    var body: some View {
        Image("icon-" + name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size * Self.scale, height: size * Self.scale)
            .accessibilityHidden(true)
    }
}

/// Files the app and its widgets can both reach.
enum SharedFiles {
    /// Signing tools rename the app, so the shared folder's name is worked out from whatever it's called now.
    static let folder: URL? = {
        var id = Bundle.main.bundleIdentifier ?? "com.hanson.trackr"
        if id.hasSuffix(".widgets") { id.removeLast(".widgets".count) }
        var names = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        names += ["group." + id, "group.com.hanson.trackr"]
        for name in names {
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: name) { return url }
        }
        return nil
    }()

    struct Steps: Codable {
        var day: String
        var count: Int
    }

    static func write(_ data: AppData) {
        guard let folder, let raw = try? JSONEncoder().encode(data) else { return }
        try? raw.write(to: folder.appending(path: "widgets.json"),
                       options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func read() -> AppData? {
        guard let folder, let raw = try? Data(contentsOf: folder.appending(path: "widgets.json")) else { return nil }
        guard var data = try? JSONDecoder().decode(AppData.self, from: raw) else { return nil }
        for tap in taps() { data.apply(tap) }
        return data
    }

    /// A task ticked on a widget. It waits here until the app opens and keeps it.
    struct Tap: Codable, Equatable {
        var day: String
        var key: String
        var done: Date?
    }

    private static var tapFile: URL? { folder?.appending(path: "taps.json") }

    static func taps() -> [Tap] {
        guard let tapFile, let raw = try? Data(contentsOf: tapFile) else { return [] }
        return (try? JSONDecoder().decode([Tap].self, from: raw)) ?? []
    }

    static func add(_ tap: Tap) {
        guard let tapFile, let raw = try? JSONEncoder().encode(taps() + [tap]) else { return }
        try? raw.write(to: tapFile, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func clearTaps() {
        if let tapFile { try? FileManager.default.removeItem(at: tapFile) }
    }

    static func write(_ steps: Steps) {
        guard let folder, let raw = try? JSONEncoder().encode(steps) else { return }
        try? raw.write(to: folder.appending(path: "steps.json"),
                       options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func readSteps() -> Steps? {
        guard let folder, let raw = try? Data(contentsOf: folder.appending(path: "steps.json")) else { return nil }
        return try? JSONDecoder().decode(Steps.self, from: raw)
    }
}

extension AppData {
    mutating func apply(_ tap: SharedFiles.Tap) { done[tap.day, default: [:]][tap.key] = tap.done }
}

/// The circles on the tasks widget. They work without opening the app.
struct TickIntent: AppIntent {
    static let title: LocalizedStringResource = "Tick off a task"
    static let isDiscoverable = false
    @Parameter(title: "Task") var key: String
    @Parameter(title: "Day") var day: String
    @Parameter(title: "Done") var done: Bool

    init() {}
    init(_ row: DayRow, day: String) {
        key = row.id
        self.day = day
        done = !row.isDone
    }

    func perform() async throws -> some IntentResult {
        SharedFiles.add(SharedFiles.Tap(day: day, key: key, done: done ? Date() : nil))
        return .result()
    }
}

/// A tick that can be drawn on with `trim`.
struct CheckShape: Shape {
    func path(in r: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: r.minX + r.width * 0.12, y: r.minY + r.height * 0.55))
        path.addLine(to: CGPoint(x: r.minX + r.width * 0.39, y: r.minY + r.height * 0.82))
        path.addLine(to: CGPoint(x: r.minX + r.width * 0.90, y: r.minY + r.height * 0.22))
        return path
    }
}
