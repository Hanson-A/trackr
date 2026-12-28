import ActivityKit
import AppIntents
import Foundation

struct FocusBlock: Codable, Hashable {
    enum Kind: String, Codable { case focus, short, long }
    var kind: Kind
    var seconds: Int
    var label: String {
        switch kind {
        case .focus: return "Focus"
        case .short: return "Break"
        case .long: return "Long break"
        }
    }
}

struct FocusSettings: Codable, Equatable {
    var focus = 25
    var short = 5
    var long = 15
    var rounds = 4
    /// A long break replaces the short one after this many focus blocks.
    var longEvery = 4
    var keepUpdated = true

    /// Focus blocks with a break between each. Nothing comes after the last one.
    var blocks: [FocusBlock] {
        var out: [FocusBlock] = []
        for round in 1...max(1, rounds) {
            out.append(FocusBlock(kind: .focus, seconds: focus * 60))
            guard round < rounds else { break }
            let isLong = round % max(1, longEvery) == 0
            out.append(FocusBlock(kind: isLong ? .long : .short, seconds: (isLong ? long : short) * 60))
        }
        return out
    }
}

struct FocusSession: Codable, Equatable {
    var id = UUID()
    var title = ""
    var item: UUID?
    var blocks: [FocusBlock]
    var index = 0
    /// When the current block ends, if it's running.
    var end: Date
    /// Seconds left in the current block while paused.
    var pausedLeft: Double?

    var block: FocusBlock { blocks[min(index, blocks.count - 1)] }
    var isPaused: Bool { pausedLeft != nil }
    func left(at now: Date) -> Double { pausedLeft ?? max(0, end.timeIntervalSince(now)) }

    /// Start time of each block, if it carries on from now.
    func starts(at now: Date) -> [Date] {
        var out = Array(repeating: now, count: blocks.count)
        let end = pausedLeft.map { now.addingTimeInterval($0) } ?? end
        out[index] = end.addingTimeInterval(-Double(blocks[index].seconds))
        var next = end
        for i in blocks.indices where i > index { out[i] = next; next.addTimeInterval(Double(blocks[i].seconds)) }
        for i in blocks.indices.reversed() where i < index { out[i] = out[i + 1].addingTimeInterval(-Double(blocks[i].seconds)) }
        return out
    }
}

struct FocusLog: Codable, Equatable, Identifiable {
    var id = UUID()
    var day: String
    var end: Date
    var minutes: Int
    var title: String
}

struct FocusAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var blocks: [FocusBlock]
        var index: Int
        var end: Date
        var pausedLeft: Double?
        var theme: ThemeID

        /// The phone redraws the Live Activity when a block runs out, even if the app is asleep.
        /// By then the next block has started, so that's the one to show.
        func shown(stale: Bool) -> ContentState? {
            guard stale, pausedLeft == nil else { return self }
            guard index + 1 < blocks.count else { return nil }
            var next = self
            next.index += 1
            next.end = end.addingTimeInterval(Double(blocks[index + 1].seconds))
            return next
        }
        var block: FocusBlock { blocks[min(index, blocks.count - 1)] }
        var start: Date { end.addingTimeInterval(-Double(block.seconds)) }
        /// Focus blocks still to come, not counting this one.
        var blocksLeft: Int { blocks.dropFirst(index + 1).filter { $0.kind == .focus }.count }
        var leftText: String {
            switch blocksLeft {
            case 0: return block.kind == .focus ? "Last block" : "Nothing after this"
            case 1: return "1 block left"
            default: return "\(blocksLeft) blocks left"
            }
        }
    }
}

enum FocusCommand { case toggle, skip, end }

/// The buttons on the Lock Screen run inside the app, which fills this in when it starts.
@MainActor enum FocusRemote {
    static var run: ((FocusCommand) async -> Void)?
}

struct FocusToggleIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause or resume focus"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult {
        await FocusRemote.run?(.toggle)
        return .result()
    }
}

struct FocusSkipIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip to the next block"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult {
        await FocusRemote.run?(.skip)
        return .result()
    }
}
