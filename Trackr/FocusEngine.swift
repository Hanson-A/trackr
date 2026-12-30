import ActivityKit
import AVFoundation
import UserNotifications

extension Store {
    // MARK: Focus

    func startFocus(_ title: String, item: UUID?) {
        // The tests run minutes as seconds.
        let blocks = Demo.fast ? settings.focus.blocks.map { FocusBlock(kind: $0.kind, seconds: $0.seconds / 60) } : settings.focus.blocks
        data.focus = FocusSession(title: title, item: item, blocks: blocks, end: Date().addingTimeInterval(Double(blocks[0].seconds)))
        focusDone = nil
        Task {
            if !Demo.on { _ = await Reminders.ask() }
            FocusAlerts.schedule(data.focus)
        }
        armFocus()
    }

    func run(_ command: FocusCommand) async {
        syncFocus()
        guard var session = data.focus else { return }
        switch command {
        case .toggle:
            if let left = session.pausedLeft {
                session.end = Date().addingTimeInterval(left)
                session.pausedLeft = nil
            } else {
                session.pausedLeft = session.left(at: Date())
            }
            data.focus = session
        case .skip:
            record(session, minutes: elapsed(session), at: Date())
            guard session.index + 1 < session.blocks.count else { finish(session); break }
            session.index += 1
            session.pausedLeft = nil
            session.end = Date().addingTimeInterval(Double(session.block.seconds))
            data.focus = session
        case .end:
            record(session, minutes: elapsed(session), at: Date())
            data.focus = nil
        }
        FocusAlerts.schedule(data.focus)
        armFocus()
        await FocusLive.shared.show(data.focus, look: settings.look)
    }

    /// Catches up with the clock. Blocks that ran out while the app was asleep still count.
    func syncFocus() {
        guard var session = data.focus, !session.isPaused else { return }
        while session.end <= Date() {
            record(session, minutes: session.block.seconds / 60, at: session.end)
            guard session.index + 1 < session.blocks.count else { return finish(session) }
            session.index += 1
            session.end.addTimeInterval(Double(session.block.seconds))
        }
        if session != data.focus { data.focus = session }
    }

    private func finish(_ session: FocusSession) {
        focusDone = session
        data.focus = nil
    }

    private func elapsed(_ session: FocusSession) -> Int {
        Int((Double(session.block.seconds) - session.left(at: Date())) / 60)
    }

    private func record(_ session: FocusSession, minutes: Int, at end: Date) {
        guard session.block.kind == .focus, minutes > 0 else { return }
        data.focusLog.append(FocusLog(day: Day.key(end), end: end, minutes: minutes, title: session.title))
    }

    /// Wakes up at the end of the block to move on to the next one.
    func armFocus() {
        focusTimer?.cancel()
        syncFocus()
        let session = data.focus
        Task { await FocusLive.shared.show(session, look: settings.look) }
        guard let session, !session.isPaused else { return StayAwake.shared.stop("focus") }
        if settings.focus.keepUpdated { StayAwake.shared.start("focus") } else { StayAwake.shared.stop("focus") }
        focusTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0.05, session.end.timeIntervalSinceNow + 0.05)))
            guard !Task.isCancelled else { return }
            self?.armFocus()
        }
    }
}

/// The timer on the Lock Screen and in the Dynamic Island.
@MainActor final class FocusLive {
    static let shared = FocusLive()

    func show(_ session: FocusSession?, look: Look) async {
        let running = Activity<FocusAttributes>.activities
        guard let session else {
            for activity in running { await activity.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let state = FocusAttributes.ContentState(title: session.title, blocks: session.blocks, index: session.index,
                                                 end: session.end, pausedLeft: session.pausedLeft, look: look)
        let content = ActivityContent(state: state, staleDate: session.isPaused ? nil : session.end)
        if let activity = running.first(where: { $0.activityState == .active || $0.activityState == .stale }) {
            if activity.content.state != state { await activity.update(content) }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            _ = try? Activity.request(attributes: FocusAttributes(), content: content)
        }
    }
}

/// A sound and a banner at the end of each block. Set up ahead, so they come even if the app is closed.
enum FocusAlerts {
    static func schedule(_ session: FocusSession?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: (0..<40).map { "focus-\($0)" })
        guard let session, !session.isPaused, !Demo.on else { return }
        let starts = session.starts(at: Date())
        for i in session.index..<min(session.blocks.count, session.index + 20) {
            let block = session.blocks[i]
            let wait = starts[i].addingTimeInterval(Double(block.seconds)).timeIntervalSinceNow
            guard wait > 0 else { continue }
            let content = UNMutableNotificationContent()
            if i + 1 < session.blocks.count {
                let next = session.blocks[i + 1]
                content.title = next.kind == .focus ? "Back to focus" : "Time for a break"
                content.body = "\(next.seconds / 60) minutes" + (next.kind == .focus && !session.title.isEmpty ? " on \(session.title)" : "")
            } else {
                content.title = "Session done"
                content.body = "That was your last block."
            }
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            center.add(UNNotificationRequest(identifier: "focus-\(i)", content: content,
                                             trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)))
        }
    }
}

/// Plays silence during a session, so iOS doesn't put the app to sleep before the next block.
/// It mixes with music and stops as soon as the session does.
@MainActor final class StayAwake: NSObject {
    static let shared = StayAwake()
    private var player: AVAudioPlayer?
    /// Who needs it: a focus session, a treadmill run, or both.
    private var users: Set<String> = []

    override init() {
        super.init()
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard raw == AVAudioSession.InterruptionType.ended.rawValue else { return }
            Task { @MainActor in
                guard let player = StayAwake.shared.player else { return }
                try? AVAudioSession.sharedInstance().setActive(true)
                player.play()
            }
        }
    }

    func start(_ who: String) {
        users.insert(who)
        guard player == nil else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(data: Self.silence)
        player?.numberOfLoops = -1
        player?.play()
    }

    func stop(_ who: String) {
        users.remove(who)
        guard users.isEmpty, player != nil else { return }
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Two seconds of nothing, as a WAV file.
    private static let silence: Data = {
        let rate: UInt32 = 8000, bytes = rate * 2 * 2
        var d = Data()
        func add<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); add(36 + bytes); d.append(contentsOf: Array("WAVEfmt ".utf8))
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(rate); add(rate * 2); add(UInt16(2)); add(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); add(bytes); d.append(Data(count: Int(bytes)))
        return d
    }()
}
