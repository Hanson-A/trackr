import SwiftUI

struct FocusView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State private var title = ""
    @State private var item: UUID?
    @State private var tuning = false

    private var settings: FocusSettings { store.settings.focus }

    var body: some View {
        Page {
            PageTitle(title: "Focus", subtitle: subtitle)
            if let session = store.data.focus {
                running(session)
            } else {
                if let done = store.focusDone { finished(done) }
                setup
            }
            history
        }
        .animation(.spring(duration: 0.45, bounce: 0.2), value: store.data.focus?.id)
        .animation(.spring(duration: 0.45, bounce: 0.2), value: store.data.focus?.index)
        .onAppear {
            guard let row = store.focusOn else { return }
            title = row.title
            if case .item(let id) = row.source { item = id }
            store.focusOn = nil
        }
    }

    private var subtitle: String? {
        let minutes = store.data.focusMinutes(on: store.today)
        return minutes > 0 ? "\(minutes.asHours) today" : nil
    }

    // MARK: Setting up

    private var setup: some View {
        VStack(alignment: .leading, spacing: 18) {
            dial(share: 0) {
                Text(String(format: "%d:00", settings.focus)).font(.system(size: 40, weight: .bold)).monospacedDigit()
                Text(settings.rounds == 1 ? "1 block" : "\(settings.rounds) blocks").foregroundStyle(theme.secondary)
            }
            task
            Choices(options: [(25, "25 / 5"), (50, "50 / 10"), (90, "90 / 20"), (0, "Custom")], value: preset)
            if tuning || preset.wrappedValue == 0 { custom }
            Button { store.startFocus(title.trimmingCharacters(in: .whitespaces), item: item) } label: {
                Label { Text("Start") } icon: { Icon("play", size: 20) }
            }
            .buttonStyle(FlatButton())
            timeline(settings.blocks, starts: starts(settings.blocks), current: nil)
        }
    }

    private var preset: Binding<Int> {
        Binding(get: {
            guard !tuning else { return 0 }
            switch (settings.focus, settings.short) {
            case (25, 5): return 25
            case (50, 10): return 50
            case (90, 20): return 90
            default: return 0
            }
        }, set: { new in
            tuning = new == 0
            switch new {
            case 25: set(25, 5, 15)
            case 50: set(50, 10, 30)
            case 90: set(90, 20, 30)
            default: break
            }
        })
    }

    private func set(_ focus: Int, _ short: Int, _ long: Int) {
        store.data.settings.focus.focus = focus
        store.data.settings.focus.short = short
        store.data.settings.focus.long = long
    }

    private var custom: some View {
        VStack(spacing: 0) {
            stepper("Focus", "\(settings.focus) min", $store.data.settings.focus.focus, 5...120, 5)
            Line()
            stepper("Break", "\(settings.short) min", $store.data.settings.focus.short, 1...30, 1)
            Line()
            stepper("Long break", "\(settings.long) min", $store.data.settings.focus.long, 5...60, 5)
            Line()
            stepper("Long break after", settings.longEvery == 1 ? "1 block" : "\(settings.longEvery) blocks", $store.data.settings.focus.longEvery, 2...6, 1)
            Line()
            stepper("Blocks", "\(settings.rounds)", $store.data.settings.focus.rounds, 1...12, 1)
        }
    }

    private func stepper(_ name: String, _ value: String, _ to: Binding<Int>, _ range: ClosedRange<Int>, _ step: Int) -> some View {
        Stepper(value: to, in: range, step: step) {
            HStack { Text(name).font(.headline); Spacer(); Text(value).font(.headline) }
        }
        .frame(minHeight: 46)
    }

    /// Type anything, or pick something from today.
    private var task: some View {
        let open = store.data.topTasks(on: store.now)
        return HStack(spacing: 10) {
            TextField("Working on", text: $title, prompt: Text("What are you working on?").foregroundStyle(theme.secondary))
                .font(.headline).submitLabel(.done)
                .onChange(of: title) { _, new in
                    if let item, store.data.items.first(where: { $0.id == item })?.title != new { self.item = nil }
                }
            if !open.isEmpty {
                Menu {
                    ForEach(open) { row in
                        Button(row.title) {
                            title = row.title
                            if case .item(let id) = row.source { item = id }
                        }
                    }
                } label: {
                    Icon("list", size: 22).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Pick a task from today")
            }
        }
        .padding(.leading, 18).padding(.trailing, 8)
        .frame(minHeight: 48)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(theme.outline, lineWidth: outlineWidth) }
    }

    // MARK: Running

    private func running(_ session: FocusSession) -> some View {
        let state = FocusAttributes.ContentState(title: session.title, blocks: session.blocks, index: session.index,
                                                 end: session.end, pausedLeft: session.pausedLeft, theme: store.settings.theme)
        return VStack(alignment: .leading, spacing: 18) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let left = session.left(at: context.date)
                let whole = Int(left.rounded(.up))
                dial(share: 1 - left / Double(max(1, session.block.seconds))) {
                    Text(session.isPaused ? "Paused" : session.block.label).font(.headline).foregroundStyle(theme.secondary)
                    Text(String(format: "%d:%02d", whole / 60, whole % 60)).font(.system(size: 40, weight: .bold)).monospacedDigit()
                        .contentTransition(.numericText(countsDown: true)).animation(.snappy, value: whole)
                    Text(state.leftText).foregroundStyle(theme.secondary)
                }
            }
            if !session.title.isEmpty { Text(session.title).font(.title3.bold()).frame(maxWidth: .infinity).multilineTextAlignment(.center) }
            HStack(spacing: 10) {
                Button { command(.toggle) } label: {
                    Label { Text(session.isPaused ? "Resume" : "Pause") } icon: { Icon(session.isPaused ? "play" : "pause", size: 20) }
                }
                .buttonStyle(FlatButton())
                Button { command(.skip) } label: { Icon("skip", size: 22) }
                    .buttonStyle(FlatButton(quiet: true)).frame(width: 62).accessibilityLabel("Skip this block")
                Button { command(.end) } label: { Icon("stop", size: 22) }
                    .buttonStyle(FlatButton(quiet: true)).frame(width: 62).accessibilityLabel("End session")
            }
            timeline(session.blocks, starts: session.starts(at: store.now), current: session.index)
        }
    }

    private func command(_ command: FocusCommand) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        Task { await store.run(command) }
    }

    private func finished(_ session: FocusSession) -> some View {
        let row = store.rows.first { if case .item(let id) = $0.source { return id == session.item && !$0.isDone } else { return false } }
        return Card {
            VStack(alignment: .leading, spacing: 4) {
                Text("Session done").font(.system(size: 26, weight: .bold))
                Text(session.title.isEmpty ? "Nice work." : session.title)
            }
            HStack(spacing: 10) {
                if let row {
                    Button("Tick it off") { withAnimation { store.toggle(row); store.focusDone = nil } }.buttonStyle(FlatButton())
                }
                Button("Close") { withAnimation { store.focusDone = nil } }.buttonStyle(FlatButton(quiet: row != nil))
            }
        }
    }

    // MARK: Shared pieces

    private func dial<Inside: View>(share: Double, @ViewBuilder inside: () -> Inside) -> some View {
        ZStack {
            GlanceRing(theme: theme, share: share, width: 13)
            VStack(spacing: 2) { inside() }
        }
        .frame(width: 196, height: 196)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func starts(_ blocks: [FocusBlock]) -> [Date] {
        var next = store.now
        return blocks.map { block in defer { next.addTimeInterval(Double(block.seconds)) }; return next }
    }

    /// Every block with its times, taller when it's longer.
    private func timeline(_ blocks: [FocusBlock], starts: [Date], current: Int?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Time blocks", detail: starts.last.map { "Ends " + ($0.addingTimeInterval(Double(blocks.last?.seconds ?? 0))).formatted(date: .omitted, time: .shortened) })
            VStack(spacing: 5) {
                ForEach(blocks.indices, id: \.self) { i in
                    let focus = blocks[i].kind == .focus
                    let past = current.map { i < $0 } ?? false
                    let now = i == current
                    let shape = RoundedRectangle(cornerRadius: focus ? 18 : 12)
                    HStack(spacing: 12) {
                        Icon(past ? "check" : focus ? "timer" : "coffee", size: focus ? 22 : 18)
                        Text(blocks[i].label).font(focus ? .headline : .subheadline.weight(.medium))
                        Text("\(blocks[i].seconds / 60) min").font(.footnote).opacity(0.8)
                        Spacer(minLength: 0)
                        Text(starts[i].formatted(date: .omitted, time: .shortened)).font(.footnote)
                    }
                    .foregroundStyle(now ? theme.onAction : theme.ink)
                    .padding(.horizontal, 16)
                    .frame(minHeight: focus ? 48 : 32)
                    .background(now ? theme.action : focus ? (theme.isDark ? theme.card : theme.surface) : theme.background, in: shape)
                    .overlay { shape.strokeBorder(now ? theme.actionOutline : focus && theme.isDark ? theme.card : focus ? theme.outline : theme.flat ? .clear : theme.divider, lineWidth: outlineWidth) }
                    .opacity(past ? 0.55 : 1)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    @ViewBuilder private var history: some View {
        let days = Day.last(7, to: store.now).map { (date: $0, minutes: store.data.focusMinutes(on: Day.key($0))) }
        let total = days.reduce(0) { $0 + $1.minutes }
        if total > 0 {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "Last 7 days", detail: total.asHours)
                GlanceWeek(theme: theme, days: days, height: 70)
            }
        }
    }
}
