import SwiftUI

let outlineWidth: CGFloat = 1.6

struct Icon: View {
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
            .frame(width: size, height: size)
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
        return try? JSONDecoder().decode(AppData.self, from: raw)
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
