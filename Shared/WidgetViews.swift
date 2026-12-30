import SwiftUI

/// What the widgets show, worked out from the app's data.
struct Glance {
    var theme = Theme.lemon
    var look = Look(auto: true)
    var hasData = false
    var date = Date()
    /// Still open, what needs doing first on top.
    var tasks: [DayRow] = []
    var finished: [DayRow] = []
    var done = 0
    var total = 0
    var eaten = Nutrients()
    var calorieGoal = 2200
    var goals = (protein: 140, carbs: 240, fat: 75)
    var steps = 0
    var stepGoal = 8000
    var week: [(date: Date, minutes: Int)] = []
    var routine: WorkoutRoutine?
    var routineDone = false
    var training: String?
    var focusToday = 0
    var focusWeek: [(date: Date, minutes: Int)] = []

    var day: String { Day.key(date) }
    var minutes: Int { Day.minutes(date) }

    /// The same, in the colours for a light or dark phone.
    func lit(_ scheme: ColorScheme) -> Glance {
        var new = self
        new.theme = Theme.of(look, phone: scheme == .dark)
        return new
    }

    init() {}
    init(_ data: AppData, steps: Int, now: Date) {
        hasData = true
        let day = Day.key(now)
        look = data.settings.look
        theme = Theme.of(look, phone: false)
        date = now
        // Medicine and workouts count too. They're all things to do today.
        tasks = data.nextUp(on: now)
        finished = data.rows(on: now).filter(\.isDone).sorted { ($0.doneAt ?? now) < ($1.doneAt ?? now) }
        done = finished.count
        total = done + tasks.count
        eaten = data.eaten(on: day)
        calorieGoal = data.settings.calorieGoal
        goals = (data.settings.proteinGoal, data.settings.carbsGoal, data.settings.fatGoal)
        self.steps = steps
        stepGoal = data.settings.stepGoal
        week = data.trainedWeek(to: now)
        routine = data.routines.first { $0.weekdays.contains(Day.weekday(now)) }
        routineDone = routine.map { data.done[day]?[$0.id.uuidString] != nil } ?? false
        training = data.activeWorkout?.name
        focusToday = data.focusMinutes(on: day)
        focusWeek = Day.last(7, to: now).map { ($0, data.focusMinutes(on: Day.key($0))) }
    }
}

/// A ring like the one on the Nutrition screen.
struct GlanceRing: View {
    var theme: Theme
    var share: Double
    var width: CGFloat = 11
    var body: some View {
        ZStack {
            Circle().strokeBorder(theme.outline, lineWidth: width + 2.4)
            Circle().strokeBorder(theme.surface, lineWidth: width).padding(1.2)
            if share > 0 {
                Circle().inset(by: width / 2 + 1.2).trim(from: 0, to: min(1, share))
                    .stroke(theme.actionOutline, style: StrokeStyle(lineWidth: width + 2.4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Circle().inset(by: width / 2 + 1.2).trim(from: 0, to: min(1, share))
                    .stroke(theme.action, style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
    }
}

struct GlanceBar: View {
    var theme: Theme
    var share: Double
    var color: Color
    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                theme.surface
                color.frame(width: box.size.width * min(1, max(0, share)))
            }
            .clipShape(Capsule())
            .overlay { Capsule().strokeBorder(theme.outline, lineWidth: 1.2) }
        }
        .frame(height: 9)
    }
}

struct GlanceWeek: View {
    var theme: Theme
    var days: [(date: Date, minutes: Int)]
    var height: CGFloat = 60
    var body: some View {
        let top = max(30, days.map(\.minutes).max() ?? 0)
        HStack(alignment: .bottom, spacing: 7) {
            ForEach(days.indices, id: \.self) { i in
                VStack(spacing: 4) {
                    if days[i].minutes > 0 {
                        RoundedRectangle(cornerRadius: 6).fill(theme.highlight)
                            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(theme.isDark ? theme.highlight : theme.outline, lineWidth: 1.2) }
                            .frame(height: max(12, height * CGFloat(days[i].minutes) / CGFloat(top)))
                    } else {
                        Capsule().fill(theme.divider).frame(height: 5)
                    }
                    Text(Day.letters[Day.weekday(days[i].date) - 1])
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(theme.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct Heading: View {
    var theme: Theme
    var icon: String
    var title: String
    var detail: String?
    var body: some View {
        HStack(spacing: 6) {
            Icon(icon, size: 17)
            Text(title).font(.system(size: 14, weight: .semibold))
            Spacer(minLength: 0)
            if let detail { Text(detail).font(.system(size: 12)).foregroundStyle(theme.secondary) }
        }
        .lineLimit(1)
    }
}

/// Everything on today. The circles tick things off without opening the app.
struct TasksGlance: View {
    enum Size { case small, wide, large }
    var glance: Glance
    var size = Size.small

    var body: some View {
        let theme = glance.theme
        Group {
            if glance.tasks.isEmpty && (size != .large || glance.total == 0) {
                finished
            } else {
                switch size {
                case .small: small
                case .wide: wide
                case .large: large
                }
            }
        }
        .foregroundStyle(theme.ink)
    }

    private var left: String { "\(glance.tasks.count) left" }

    private var small: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text(left).font(.system(size: 20, weight: .bold))
                Spacer(minLength: 0)
                GlanceRing(theme: glance.theme, share: share, width: 4).frame(width: 24, height: 24)
            }
            rows(Array(glance.tasks.prefix(3)), height: 31)
            Spacer(minLength: 0)
        }
    }

    private var wide: some View {
        HStack(spacing: 18) {
            VStack(spacing: 8) {
                ZStack {
                    GlanceRing(theme: glance.theme, share: share, width: 8)
                    Text("\(glance.done)/\(glance.total)").font(.system(size: 17, weight: .bold)).minimumScaleFactor(0.7).padding(.horizontal, 12)
                }
                .frame(width: 74, height: 74)
                Text(left).font(.system(size: 12, weight: .medium)).foregroundStyle(glance.theme.secondary)
            }
            rows(Array(glance.tasks.prefix(4)), height: 34)
        }
    }

    private var large: some View {
        let open = Array(glance.tasks.prefix(9))
        let done = Array(glance.finished.suffix(max(0, 9 - open.count)))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(glance.date.formatted(.dateTime.weekday(.wide))).font(.system(size: 20, weight: .bold))
                Spacer(minLength: 0)
                Text("\(glance.done) of \(glance.total) done").font(.system(size: 13)).foregroundStyle(glance.theme.secondary)
            }
            GlanceBar(theme: glance.theme, share: share, color: glance.theme.action)
            rows(open + done, height: 33)
            Spacer(minLength: 0)
        }
    }

    private var share: Double { Double(glance.done) / Double(max(1, glance.total)) }

    private func rows(_ rows: [DayRow], height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in line(row).frame(height: height) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ row: DayRow) -> some View {
        let theme = glance.theme
        let late = !row.isDone && (row.minutes ?? 9999) < glance.minutes
        let time = row.minutes.map(Day.time)
        return HStack(spacing: 9) {
            Button(intent: TickIntent(row, day: glance.day)) {
                ZStack {
                    Circle().fill(row.isDone ? theme.doneFill : theme.off)
                    Circle().strokeBorder(row.isDone ? theme.actionOutline : theme.outline, lineWidth: 1.4)
                    if row.isDone {
                        CheckShape().stroke(theme.onAction, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 9, height: 9)
                    }
                }
                .frame(width: 19, height: 19)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.isDone ? "Mark \(row.title) not done" : "Mark \(row.title) done")
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(row.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        .foregroundStyle(row.isDone ? theme.secondary : theme.ink)
                    if row.priority == 3 && !row.isDone { Icon("flag", size: 13).foregroundStyle(theme.urgent) }
                }
                if size == .small, let time {
                    Text(late ? "Since \(time)" : time).font(.system(size: 11, weight: late ? .semibold : .regular))
                        .foregroundStyle(late ? theme.urgent : theme.secondary)
                }
            }
            if size != .small {
                Spacer(minLength: 4)
                if let time {
                    Text(time).font(.system(size: 12, weight: late ? .semibold : .regular))
                        .foregroundStyle(late ? theme.urgent : theme.secondary).lineLimit(1).fixedSize()
                }
            }
        }
    }

    private var finished: some View {
        let theme = glance.theme
        return VStack(spacing: 6) {
            if glance.total > 0 {
                CheckShape().stroke(theme.flat ? theme.taken : theme.accentText, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    .frame(width: 30, height: 26).padding(.bottom, 4)
            }
            Text(!glance.hasData ? "Open Trackr" : glance.total == 0 ? "Nothing planned" : "All done").font(.system(size: 17, weight: .bold))
            Text(!glance.hasData ? "to fill this in" : glance.total == 0 ? "Tap to plan your day" : "\(glance.total) of \(glance.total) today")
                .font(.system(size: 12)).foregroundStyle(theme.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct StepsGlance: View {
    var glance: Glance
    var body: some View {
        let theme = glance.theme
        let share = Double(glance.steps) / Double(max(1, glance.stepGoal))
        ZStack {
            GlanceRing(theme: theme, share: share, width: 12)
            VStack(spacing: 1) {
                Icon("steps", size: 20)
                Text(glance.steps, format: .number).font(.system(size: 23, weight: .bold)).minimumScaleFactor(0.6).lineLimit(1)
                Text("of \(glance.stepGoal.formatted())").font(.system(size: 11)).foregroundStyle(theme.secondary)
            }
            .padding(.horizontal, 18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(theme.ink)
    }
}

struct MacrosGlance: View {
    var glance: Glance
    var wide = false
    var body: some View {
        let theme = glance.theme
        let eaten = Int(glance.eaten.kcal.rounded())
        let share = Double(eaten) / Double(max(1, glance.calorieGoal))
        Group {
            if wide {
                HStack(spacing: 20) {
                    ZStack {
                        GlanceRing(theme: theme, share: share, width: 12)
                        VStack(spacing: 0) {
                            Text(eaten, format: .number).font(.system(size: 25, weight: .bold)).minimumScaleFactor(0.6).lineLimit(1)
                            Text("of \(glance.calorieGoal.formatted())").font(.system(size: 11)).foregroundStyle(theme.secondary)
                        }
                        .padding(.horizontal, 16)
                    }
                    .aspectRatio(1, contentMode: .fit)
                    VStack(spacing: 11) { macros(theme) }
                }
            } else {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(eaten, format: .number).font(.system(size: 26, weight: .bold))
                        Text("Cals").font(.system(size: 12)).foregroundStyle(theme.secondary)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    macros(theme)
                }
            }
        }
        .foregroundStyle(theme.ink)
    }

    @ViewBuilder private func macros(_ theme: Theme) -> some View {
        macro("Protein", glance.eaten.protein, glance.goals.protein, theme.macros[0])
        macro("Carbs", glance.eaten.carbs, glance.goals.carbs, theme.macros[1])
        macro("Fat", glance.eaten.fat, glance.goals.fat, theme.macros[2])
    }

    private func macro(_ name: String, _ value: Double, _ goal: Int, _ color: Color) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(name).foregroundStyle(glance.theme.secondary)
                Spacer(minLength: 2)
                Text(wide ? "\(Int(value.rounded())) of \(goal) g" : "\(Int(value.rounded())) g").fontWeight(.medium)
            }
            .font(.system(size: 12))
            GlanceBar(theme: glance.theme, share: value / Double(max(1, goal)), color: color)
        }
    }
}

struct WorkoutGlance: View {
    var glance: Glance
    var wide = false
    var body: some View {
        let theme = glance.theme
        let days = glance.week.filter { $0.minutes > 0 }.count
        Group {
            if wide {
                HStack(spacing: 20) {
                    next(theme, days)
                    VStack(spacing: 8) {
                        Heading(theme: theme, icon: "trend", title: "Last 7 days")
                        Spacer(minLength: 0)
                        GlanceWeek(theme: theme, days: glance.week)
                    }
                }
            } else {
                next(theme, days)
            }
        }
        .foregroundStyle(theme.ink)
    }

    private func next(_ theme: Theme, _ days: Int) -> some View {
        let title = glance.training ?? glance.routine?.name ?? "Rest day"
        let line: String
        if glance.training != nil { line = "In progress" }
        else if glance.routineDone { line = "Done today" }
        else if let routine = glance.routine {
            let count = routine.exercises.count
            line = routine.minutes.map { "Today at " + Day.time($0) } ?? (count == 1 ? "1 exercise" : "\(count) exercises")
        } else { line = "No routine today" }
        return VStack(alignment: .leading, spacing: 3) {
            Heading(theme: theme, icon: "dumbbell", title: "Workout")
            Spacer(minLength: 0)
            Text(title).font(.system(size: 21, weight: .bold)).lineLimit(2).minimumScaleFactor(0.7)
            Text(line).font(.system(size: 13)).foregroundStyle(theme.secondary)
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                ForEach(glance.week.indices, id: \.self) { i in
                    Circle().fill(glance.week[i].minutes > 0 ? theme.action : theme.surface)
                        .overlay { Circle().strokeBorder(glance.week[i].minutes > 0 ? theme.actionOutline : theme.outline, lineWidth: 1.2) }
                        .frame(width: 11, height: 11)
                }
            }
            Text(days == 1 ? "1 day in the last 7" : "\(days) days in the last 7")
                .font(.system(size: 11)).foregroundStyle(theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FocusGlance: View {
    var glance: Glance
    var body: some View {
        let theme = glance.theme
        VStack(alignment: .leading, spacing: 3) {
            Heading(theme: theme, icon: "timer", title: "Focus")
            Spacer(minLength: 0)
            Text(glance.focusToday.asHours).font(.system(size: 25, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
            Text("today").font(.system(size: 13)).foregroundStyle(theme.secondary)
            Spacer(minLength: 4)
            GlanceWeek(theme: theme, days: glance.focusWeek, height: 30)
        }
        .foregroundStyle(theme.ink)
    }
}

extension Int {
    /// Minutes as "1 h 25 min".
    var asHours: String {
        if self < 60 { return "\(self) min" }
        return self % 60 == 0 ? "\(self / 60) h" : "\(self / 60) h \(self % 60) min"
    }
}

// MARK: Lock Screen

/// The card on the Lock Screen while a focus session runs.
struct FocusLockView: View {
    var state: FocusAttributes.ContentState
    var stale = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let theme = Theme.of(state.look, phone: scheme == .dark)
        Group {
            if let now = state.shown(stale: stale) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(now.block.label).font(.system(size: 20, weight: .bold))
                            Text(now.pausedLeft != nil ? "Paused, \(now.leftText.lowercased())" : now.leftText)
                                .font(.system(size: 15)).foregroundStyle(theme.secondary)
                            if !now.title.isEmpty {
                                Text(now.title).font(.system(size: 13)).foregroundStyle(theme.secondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 8)
                        FocusClock(state: now)
                            .font(.system(size: 44, weight: .bold)).monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 170, alignment: .trailing)
                    }
                    HStack(spacing: 12) {
                        FocusStrip(state: now, theme: theme)
                        Button(intent: FocusToggleIntent()) {
                            Icon(now.pausedLeft == nil ? "pause" : "play", size: 18)
                                .foregroundStyle(theme.onAction)
                                .frame(width: 40, height: 40)
                                .background(theme.action, in: Circle())
                                .overlay { Circle().strokeBorder(theme.actionOutline, lineWidth: outlineWidth) }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(now.pausedLeft == nil ? "Pause" : "Resume")
                    }
                }
            } else {
                HStack(spacing: 12) {
                    Icon("check", size: 26)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Session done").font(.system(size: 20, weight: .bold))
                        if !state.title.isEmpty { Text(state.title).font(.system(size: 15)).foregroundStyle(theme.secondary) }
                    }
                    Spacer()
                }
            }
        }
        .padding(18)
        .foregroundStyle(theme.ink)
    }
}

struct RunLockView: View {
    var state: RunAttributes.ContentState
    var theme: Theme
    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Icon(state.kind.icon, size: 18)
                    Text(state.paused == nil ? state.kind.label : "Paused").font(.system(size: 15, weight: .medium))
                }
                Text("\(Runs.distance(state.meters, miles: state.miles)) \(Runs.unit(state.miles))").font(.system(size: 34, weight: .bold)).monospacedDigit()
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                RunClock(state: state).font(.system(size: 22, weight: .bold)).monospacedDigit().multilineTextAlignment(.trailing).frame(maxWidth: 110, alignment: .trailing)
                Text("\(Runs.paceText(state.pace)) /\(Runs.unit(state.miles))").font(.system(size: 15)).monospacedDigit().foregroundStyle(theme.secondary)
            }
            Button(intent: RunToggleIntent()) {
                Icon(state.paused == nil ? "pause" : "play", size: 18).foregroundStyle(theme.onAction)
                    .frame(width: 44, height: 44).background(theme.action, in: Circle())
                    .overlay { Circle().strokeBorder(theme.actionOutline, lineWidth: outlineWidth) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.paused == nil ? "Pause" : "Resume")
        }
        .padding(18)
        .foregroundStyle(theme.ink)
    }
}

/// Counts up by itself.
struct RunClock: View {
    var state: RunAttributes.ContentState
    var body: some View {
        if let paused = state.paused { Text(Runs.time(paused)) }
        else { Text(timerInterval: state.since...state.since.addingTimeInterval(86400), countsDown: false) }
    }
}

/// Counts down by itself, without the app doing anything.
struct FocusClock: View {
    var state: FocusAttributes.ContentState
    var body: some View {
        if let left = state.pausedLeft {
            let whole = Int(left.rounded(.up))
            Text(String(format: "%d:%02d", whole / 60, whole % 60))
        } else {
            Text(timerInterval: state.start...state.end, countsDown: true, showsHours: false)
        }
    }
}

/// One piece per block. Long ones are wider, and the current one fills up.
struct FocusStrip: View {
    var state: FocusAttributes.ContentState
    var theme: Theme
    var body: some View {
        GeometryReader { box in
            let gaps = CGFloat(state.blocks.count - 1) * 4
            let weights = state.blocks.map { CGFloat(max(300, $0.seconds)) }
            let unit = max(0, box.size.width - gaps) / max(1, weights.reduce(0, +))
            HStack(spacing: 4) {
                ForEach(state.blocks.indices, id: \.self) { i in
                    piece(i).frame(width: weights[i] * unit)
                }
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func piece(_ i: Int) -> some View {
        let color = state.blocks[i].kind == .focus ? theme.action : theme.flat ? Color(hex: 0x9A9A9F) : theme.highlight
        ZStack {
            Capsule().fill(i < state.index ? color : theme.surface)
            if i == state.index {
                if let left = state.pausedLeft {
                    ProgressView(value: 1 - left / Double(max(1, state.block.seconds))).progressViewStyle(BarFill(color: color))
                } else {
                    ProgressView(timerInterval: state.start...state.end, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                        .progressViewStyle(.linear).tint(color).scaleEffect(y: 3).clipShape(Capsule())
                }
            }
            Capsule().strokeBorder(i < state.index ? (theme.isDark ? color : theme.outline) : theme.outline, lineWidth: 1.3)
        }
    }
}

private struct BarFill: ProgressViewStyle {
    var color: Color
    func makeBody(configuration: Configuration) -> some View {
        GeometryReader { box in
            Capsule().fill(color).frame(width: box.size.width * (configuration.fractionCompleted ?? 0))
        }
    }
}
