import SwiftUI

struct WorkoutsView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepCounter
    @Environment(\.theme) private var theme
    @Binding var training: Bool
    @State private var editing: WorkoutRoutine? = nil
    @State private var exploring = false
    @State private var deleting: WorkoutRoutine? = nil
    @State private var namingFolder = false
    @State private var folderName = ""
    @State private var closed: Set<String> = []
    @State private var running = Demo.runs || RunEngine.shared.live != nil

    var body: some View {
        Page {
            if store.settings.showWorkouts {
                HStack(spacing: 24) { side("Workouts", false); side("Runs", true) }.frame(maxWidth: .infinity)
            } else {
                PageTitle(title: "Workouts")
            }
            if running && store.settings.showWorkouts {
                RunsTab()
            } else {
                if store.settings.showWorkouts {
                    start
                    routines
                }
                if store.settings.showSteps { stepCount }
                if store.settings.showWorkouts {
                    week
                    records
                }
            }
        }
        .sheet(item: $editing) { routine in RoutineSheet(routine: routine).styled(store) }
        .sheet(isPresented: $exploring) { LibrarySheet().styled(store) }
        .alert("New folder", isPresented: $namingFolder) {
            TextField("Name", text: $folderName)
            Button("Add", action: addFolder)
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete \(deleting?.name ?? "this routine")?",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                let id = deleting?.id
                withAnimation(.snappy) { store.data.routines.removeAll { $0.id == id } }
            }
        } message: {
            Text("Workouts you've already logged stay.")
        }
    }

    /// The two headers. Like Log food and Plan, but the size of a page title.
    private func side(_ name: String, _ value: Bool) -> some View {
        let on = running == value
        return Button { withAnimation(.snappy) { running = value } } label: {
            Text(name).font(.system(size: 24, weight: .bold)).foregroundStyle(on ? theme.ink : theme.secondary.opacity(0.7))
                .padding(.bottom, 6)
                .overlay(alignment: .bottom) { Capsule().fill(theme.ink).frame(height: 3).scaleEffect(x: on ? 1 : 0.01).opacity(on ? 1 : 0) }
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected, .isHeader] : .isHeader)
    }

    @ViewBuilder private var start: some View {
        if let active = store.data.activeWorkout {
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    Text("In progress").font(.subheadline.weight(.medium))
                    Text(active.name).font(.system(size: 26, weight: .bold))
                    Text("\(active.doneSets) of \(active.totalSets) sets done")
                }
                Button { training = true } label: {
                    Label { Text("Resume workout") } icon: { Icon("play", size: 20) }
                }
                .buttonStyle(FlatButton())
            }
        } else {
            Button { begin(nil) } label: { Tile(icon: "plus", title: "Start empty workout") }
                .buttonStyle(Press(scale: 0.97))
        }
    }

    private func begin(_ routine: WorkoutRoutine?) {
        if store.data.activeWorkout == nil { store.start(routine) }
        training = true
    }

    private func count(_ n: Int, _ word: String) -> String { n == 1 ? "1 \(word)" : "\(n) \(word)s" }

    // MARK: Steps

    private var stepCount: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Icon("steps", size: 24).foregroundStyle(theme.listIcon)
                Text("\(steps.steps.formatted()) steps").font(.title2.bold())
                Spacer()
                Text("of \(store.settings.stepGoal.formatted())")
                    .font(.subheadline).foregroundStyle(theme.secondary)
            }
            ProgressLine(value: Double(steps.steps) / Double(max(1, store.settings.stepGoal)), color: theme.action)
            if steps.blocked {
                Text("Steps are off. Turn on Motion & Fitness for this app in your iPhone's Settings.")
                    .font(.footnote).foregroundStyle(theme.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Week

    private var week: some View {
        let days = store.week
        let top = max(60, days.map { $0.minutes }.max() ?? 0)
        let trained = days.filter { $0.minutes > 0 }.count
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Last 7 days", detail: trained == 0 ? nil : count(trained, "day") + " trained")
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(days.indices, id: \.self) { i in
                    column(days[i].date, days[i].minutes, top)
                }
            }
        }
    }

    private func column(_ date: Date, _ minutes: Int, _ top: Int) -> some View {
        VStack(spacing: 6) {
            Text(minutes > 0 ? "\(minutes)" : " ").font(.caption2).foregroundStyle(theme.secondary)
            if minutes > 0 {
                RoundedRectangle(cornerRadius: 10)
                    .fill(theme.highlight)
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(theme.isDark ? theme.highlight : theme.outline, lineWidth: outlineWidth)
                    }
                    .frame(height: max(20, 76 * CGFloat(minutes) / CGFloat(top)))
            } else {
                Capsule().fill(theme.divider).frame(height: 6)
            }
            Text(Day.letters[Day.weekday(date) - 1]).font(.footnote).foregroundStyle(theme.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Day.names[Day.weekday(date) - 1]), \(minutes) minutes")
    }

    // MARK: Routines and records

    private var folders: [String] { store.data.folders ?? [] }

    private var routines: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionTitle(title: "Routines")
                Button {
                    folderName = ""
                    namingFolder = true
                } label: {
                    Icon("folder-add", size: 24).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(Press())
                .padding(.trailing, -10)
                .accessibilityLabel("New folder")
            }
            HStack(spacing: 12) {
                Button { editing = WorkoutRoutine() } label: { Tile(icon: "clipboard", title: "New routine") }
                Button { exploring = true } label: { Tile(icon: "search", title: "Explore") }
                    .accessibilityHint("Opens the exercise library")
            }
            .buttonStyle(Press(scale: 0.97))
            ForEach(folders, id: \.self) { folder in
                group(folder, store.data.routines.filter { $0.folder == folder }, isFolder: true)
            }
            group("My routines", store.data.routines.filter { !folders.contains($0.folder ?? "") }, isFolder: false)
        }
    }

    private func group(_ title: String, _ list: [WorkoutRoutine], isFolder: Bool) -> some View {
        let key = (isFolder ? "f-" : "") + title
        let open = !closed.contains(key)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button {
                    withAnimation(.spring(duration: 0.35, bounce: 0.2)) {
                        if open { closed.insert(key) } else { closed.remove(key) }
                    }
                } label: {
                    HStack(spacing: 10) {
                        Icon("down", size: 16).rotationEffect(.degrees(open ? 0 : -90))
                        Text("\(title) (\(list.count))").font(.subheadline.weight(.medium))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(theme.secondary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(open ? "Open" : "Closed")
                if isFolder {
                    Menu {
                        Button("Delete folder", role: .destructive) { deleteFolder(title) }
                    } label: {
                        Icon("more", size: 20).foregroundStyle(theme.secondary)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Options for the folder \(title)")
                }
            }
            if open {
                ForEach(list) { routine in card(routine) }
                if list.isEmpty {
                    Text(isFolder ? "Move a routine here from its menu." : "Tap New routine to make one, like Push or Legs.")
                        .foregroundStyle(theme.secondary)
                }
            }
        }
    }

    private func card(_ routine: WorkoutRoutine) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Button { editing = routine } label: {
                        Text(routine.name).font(.title3.bold())
                            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens it to edit")
                    options(routine)
                }
                Text(routine.exercises.isEmpty ? "No exercises yet" : routine.exercises.map(\.name).joined(separator: ", "))
                    .foregroundStyle(theme.isDark ? theme.secondary : theme.ink.opacity(0.75))
                    .lineLimit(2)
                if let text = days(routine) {
                    Text(text).font(.footnote.weight(.medium)).padding(.top, 4)
                }
            }
            Button("Start routine") { begin(routine) }.buttonStyle(FlatButton(height: 42))
        }
        .padding(18)
        .background(theme.card, in: RoundedRectangle(cornerRadius: 28))
        .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(theme.outline, lineWidth: outlineWidth) }
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }

    private func days(_ routine: WorkoutRoutine) -> String? {
        guard !routine.weekdays.isEmpty else { return nil }
        let isToday = routine.weekdays.contains(Day.weekday(store.now))
        if isToday, store.data.done[store.today]?[routine.id.uuidString] != nil { return "Done today" }
        if isToday { return routine.minutes.map { "Today at " + Day.time($0) } ?? "Planned today" }
        return Day.list(routine.weekdays)
    }

    private func options(_ routine: WorkoutRoutine) -> some View {
        Menu {
            Button("Edit") { editing = routine }
            Button("Duplicate") {
                var copy = routine
                copy.id = UUID()
                copy.name += " copy"
                copy.weekdays = []
                withAnimation(.snappy) { store.data.routines.append(copy) }
            }
            if !folders.isEmpty {
                Menu("Move to") {
                    ForEach(folders, id: \.self) { folder in Button(folder) { move(routine, to: folder) } }
                    Button("My routines") { move(routine, to: nil) }
                }
            }
            Button("Delete", role: .destructive) { deleting = routine }
        } label: {
            Icon("more", size: 22).frame(width: 44, height: 36).contentShape(Rectangle())
        }
        .accessibilityLabel("Options for \(routine.name)")
    }

    private func move(_ routine: WorkoutRoutine, to folder: String?) {
        guard let i = store.data.routines.firstIndex(where: { $0.id == routine.id }) else { return }
        withAnimation(.snappy) { store.data.routines[i].folder = folder }
    }

    private func addFolder() {
        let name = folderName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !folders.contains(name) else { return }
        withAnimation(.snappy) { store.data.folders = folders + [name] }
    }

    private func deleteFolder(_ name: String) {
        withAnimation(.snappy) {
            for i in store.data.routines.indices where store.data.routines[i].folder == name {
                store.data.routines[i].folder = nil
            }
            store.data.folders = folders.filter { $0 != name }
        }
    }

    @ViewBuilder private var records: some View {
        let best = Array(store.records.prefix(5))
        if !best.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                SectionTitle(title: "Records")
                ForEach(best) { record in
                    HStack(spacing: 16) {
                        Icon("trend").foregroundStyle(theme.listIcon)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(record.name).font(.headline)
                            Text(record.date.formatted(date: .abbreviated, time: .omitted))
                                .font(.footnote).foregroundStyle(theme.secondary)
                        }
                        Spacer()
                        Text("\(record.best.weight.formatted()) lb x \(record.best.reps)").font(.headline)
                    }
                    .frame(minHeight: 54)
                    if record.id != best.last?.id { Line() }
                }
            }
        }
    }
}

/// A wide flat button with its icon and title on the left.
struct Tile: View {
    @Environment(\.theme) private var theme
    var icon: String
    var title: String
    var body: some View {
        HStack(spacing: 14) {
            Icon(icon, size: 24)
            Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .frame(height: 46)
        .background(theme.isDark ? theme.card : theme.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20).strokeBorder(theme.isDark ? theme.card : theme.outline, lineWidth: outlineWidth)
        }
        .contentShape(Rectangle())
    }
}

/// The small rounded buttons under an exercise's name.
struct Chip: View {
    @Environment(\.theme) private var theme
    var icon: String
    var title: String
    var body: some View {
        HStack(spacing: 8) {
            Icon(icon, size: 18)
            Text(title).font(.subheadline.weight(.medium))
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 14)
        .frame(height: 40)
        .background(theme.quietButton, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14).strokeBorder(theme.isDark ? Color.clear : theme.outline, lineWidth: outlineWidth)
        }
        .contentShape(Rectangle())
    }
}

struct RestMenu: View {
    var rest: Int
    var set: (Int) -> Void
    private static let choices = [0, 30, 45, 60, 75, 90, 120, 150, 180, 240, 300]

    static func label(_ seconds: Int) -> String {
        if seconds == 0 { return "OFF" }
        if seconds < 60 { return "\(seconds)s" }
        return seconds % 60 == 0 ? "\(seconds / 60)min" : "\(seconds / 60)min \(seconds % 60)s"
    }

    var body: some View {
        Menu {
            Picker("Rest", selection: Binding(get: { rest }, set: set)) {
                ForEach(Array(Set(Self.choices + [rest])).sorted(), id: \.self) { Text(Self.label($0)).tag($0) }
            }
        } label: {
            Chip(icon: "timer", title: "Rest: " + Self.label(rest))
        }
    }
}

struct ActiveWorkoutView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var restEnds: Date? = nil
    @State private var choosing = false
    @State private var discarding = false
    @State private var noting: Set<UUID> = []
    @State private var detail: ExerciseLog? = nil

    private var log: WorkoutLog { store.data.activeWorkout ?? WorkoutLog() }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            stats
            Line()
            ScrollView {
                VStack(alignment: .leading, spacing: 36) {
                    if log.exercises.isEmpty {
                        Text("Add an exercise to get going.")
                            .foregroundStyle(theme.secondary)
                            .frame(maxWidth: .infinity)
                    }
                    ForEach(log.exercises) { exercise in section(exercise) }
                    VStack(spacing: 8) {
                        Button { choosing = true } label: {
                            Label { Text("Add exercise") } icon: { Icon("plus", size: 18) }
                        }
                        .buttonStyle(FlatButton(height: 46))
                        Button("Discard workout", role: .destructive) { discarding = true }
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .padding(20)
                .padding(.bottom, restEnds == nil ? 0 : 90)
                .animation(.spring(duration: 0.4, bounce: 0.2), value: log.exercises.map { [$0.id] + $0.sets.map(\.id) })
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if let end = restEnds { restBar(end).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .sheet(isPresented: $choosing) { LibrarySheet { store.add($0) }.styled(store) }
        .sheet(item: $detail) { ExerciseDetail(name: $0.name).styled(store) }
        .confirmationDialog("Discard this workout?", isPresented: $discarding, titleVisibility: .visible) {
            Button("Discard", role: .destructive) {
                Reminders.cancelRest()
                store.data.activeWorkout = nil
                dismiss()
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Icon("down", size: 24).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(Press())
            .accessibilityLabel("Close, keeps the workout going")
            Text(log.name).font(.headline)
            Spacer()
            Button("Finish") {
                Reminders.cancelRest()
                store.finishWorkout()
                dismiss()
            }
            .buttonStyle(FlatButton(height: 40))
            .frame(width: 88)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    // MARK: Duration, volume, sets and the muscles trained so far

    private var stats: some View {
        let trained = log.exercises.filter { $0.sets.contains(where: \.done) }.compactMap { Library.find($0.name) }
        let main = Set(trained.map(\.muscle))
        let also = Set(trained.flatMap(\.also))
        return HStack(alignment: .top) {
            TimelineView(.periodic(from: log.start, by: 1)) { context in
                stat("Duration", Self.length(context.date.timeIntervalSince(log.start)), accent: true)
            }
            stat("Volume", "\(Int(log.volume).formatted()) lbs")
            stat("Sets", "\(log.doneSets)")
            HStack(spacing: 6) {
                BodyFigure(main: main, also: also)
                BodyFigure(main: main, also: also, back: true)
            }
            .frame(height: 46)
            .animation(.easeOut, value: main)
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 12)
    }

    private static func length(_ time: TimeInterval) -> String {
        let s = max(0, Int(time))
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)min \(s % 60)s" }
        return "\(s / 3600)h \(s / 60 % 60)min"
    }

    private func stat(_ label: String, _ value: String, accent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.footnote).foregroundStyle(theme.secondary)
            Text(value).font(.headline).monospacedDigit()
                .foregroundStyle(accent ? theme.accentText : theme.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: One exercise

    private func section(_ exercise: ExerciseLog) -> some View {
        let last = store.lastSets(exercise.name)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Button { detail = exercise } label: {
                    HStack(spacing: 12) {
                        ExerciseThumb(name: exercise.name)
                        Text(exercise.name).font(.title3.weight(.semibold)).foregroundStyle(theme.accentText)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows how to do it")
                Menu {
                    Button("Move up") { move(exercise.id, -1) }.disabled(exercise.id == log.exercises.first?.id)
                    Button("Move down") { move(exercise.id, 1) }.disabled(exercise.id == log.exercises.last?.id)
                    Button("Remove exercise", role: .destructive) {
                        store.data.activeWorkout?.exercises.removeAll { $0.id == exercise.id }
                    }
                } label: {
                    Icon("dots", size: 22).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .padding(.trailing, -10)
                .accessibilityLabel("Options for \(exercise.name)")
            }
            HStack(spacing: 10) {
                RestMenu(rest: exercise.rest ?? store.settings.restSeconds) { store.setRest($0, for: exercise) }
                Button {
                    withAnimation(.snappy) { _ = noting.insert(exercise.id) }
                } label: { Chip(icon: "note", title: "Note") }
                    .buttonStyle(Press())
            }
            if noting.contains(exercise.id) || !(exercise.note ?? "").isEmpty {
                TextField("Note", text: note(exercise), prompt: Text("Add a note").foregroundStyle(theme.secondary),
                          axis: .vertical)
            }
            columns
            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { index, set in
                setRow(exercise, index, set, index < last.count ? last[index] : nil)
            }
            Button {
                change(exercise.id) { log in
                    var copy = log.sets.last ?? SetLog()
                    copy.id = UUID()
                    copy.done = false
                    log.sets.append(copy)
                }
            } label: {
                Label { Text("Add set") } icon: { Icon("plus", size: 18) }
            }
            .buttonStyle(FlatButton(quiet: true, height: 46))
            .padding(.top, 4)
        }
    }

    private var columns: some View {
        HStack(spacing: 8) {
            Text("SET").frame(width: 40)
            Text("PREVIOUS").frame(maxWidth: .infinity)
            HStack(spacing: 4) { Icon("dumbbell", size: 14); Text("LBS") }.frame(width: 78)
            Text("REPS").frame(width: 66)
            Icon("check", size: 16).frame(width: 40)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(theme.secondary)
    }

    private func setRow(_ exercise: ExerciseLog, _ index: Int, _ set: SetLog, _ last: SetLog?) -> some View {
        // Numbers carried over from last time stay grey until you change or tick them.
        let carried = !set.done && last.map { $0.weight == set.weight && $0.reps == set.reps } ?? (set.weight == 0 && set.reps == 0)
        let shape = RoundedRectangle(cornerRadius: 12)
        return HStack(spacing: 8) {
            Menu {
                Button("Remove set", role: .destructive) { change(exercise.id) { $0.sets.removeAll { $0.id == set.id } } }
            } label: {
                Text("\(index + 1)").font(.headline).foregroundStyle(theme.ink)
                    .frame(width: 36, height: 36)
                    .background(theme.isDark ? theme.card : theme.flat ? theme.surface : theme.highlight, in: shape)
            }
            .accessibilityLabel("Set \(index + 1), options")
            Text(last.map { "\($0.weight.formatted())lbs x \($0.reps)" } ?? "-")
                .font(.subheadline)
                .foregroundStyle(theme.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
            NumberField(value: weight(exercise.id, set.id))
                .modifier(NumberBox(width: 78, faded: carried))
                .accessibilityLabel("Weight, set \(index + 1)")
            NumberField(value: reps(exercise.id, set.id))
                .modifier(NumberBox(width: 66, faded: carried))
                .accessibilityLabel("Reps, set \(index + 1)")
            Button { tick(exercise, set) } label: { SetTick(on: set.done) }
                .buttonStyle(Press(scale: 0.85))
                .accessibilityLabel(set.done ? "Set \(index + 1) done" : "Finish set \(index + 1)")
        }
        .padding(.vertical, 4)
        .background {
            // Finished sets light up across the whole row.
            Rectangle().fill(theme.doneFill.opacity(set.done ? (theme.isDark ? 0.16 : theme.flat ? 0.12 : 0.45) : 0))
                .padding(.horizontal, -20)
                .animation(.easeOut(duration: 0.25), value: set.done)
        }
    }

    // Flat, like everything except the bottom bar.
    private func restBar(_ end: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(0, Int(end.timeIntervalSince(context.date).rounded(.up)))
            HStack(spacing: 12) {
                Icon("timer", size: 26)
                Text(left == 0 ? "Go" : String(format: "%d:%02d", left / 60, left % 60))
                    .font(.title2.bold()).monospacedDigit()
                Spacer()
                Button("+15 s") { setRest(max(end, .now).addingTimeInterval(15)) }
                    .buttonStyle(.plain).font(.subheadline.weight(.medium)).frame(minWidth: 56, minHeight: 44)
                Button(left == 0 ? "Close" : "Skip") {
                    Reminders.cancelRest()
                    withAnimation(.snappy) { restEnds = nil }
                }
                .buttonStyle(FlatButton(height: 46))
                .frame(width: 84)
            }
            .padding(.leading, 22)
            .padding(.trailing, 10)
            .frame(height: 66)
            .background(theme.card, in: Capsule())
            .overlay { Capsule().strokeBorder(theme.outline, lineWidth: outlineWidth) }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    // MARK: Changes

    private func change(_ id: UUID, _ edit: (inout ExerciseLog) -> Void) {
        guard var log = store.data.activeWorkout,
              let i = log.exercises.firstIndex(where: { $0.id == id }) else { return }
        edit(&log.exercises[i])
        store.data.activeWorkout = log
    }

    private func changeSet(_ exercise: UUID, _ id: UUID, _ edit: (inout SetLog) -> Void) {
        change(exercise) { log in
            guard let i = log.sets.firstIndex(where: { $0.id == id }) else { return }
            edit(&log.sets[i])
        }
    }

    private func find(_ exercise: UUID, _ id: UUID) -> SetLog? {
        log.exercises.first { $0.id == exercise }?.sets.first { $0.id == id }
    }

    private func weight(_ exercise: UUID, _ id: UUID) -> Binding<Double> {
        Binding(get: { find(exercise, id)?.weight ?? 0 },
                set: { new in changeSet(exercise, id) { $0.weight = max(0, new) } })
    }

    private func reps(_ exercise: UUID, _ id: UUID) -> Binding<Int> {
        Binding(get: { find(exercise, id)?.reps ?? 0 },
                set: { new in changeSet(exercise, id) { $0.reps = max(0, new) } })
    }

    private func tick(_ exercise: ExerciseLog, _ set: SetLog) {
        let finishing = !set.done
        let rest = exercise.rest ?? store.settings.restSeconds
        changeSet(exercise.id, set.id) { $0.done = finishing }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if finishing, rest > 0 { setRest(Date().addingTimeInterval(Double(rest))) }
    }

    private func setRest(_ end: Date) {
        withAnimation(.snappy) { restEnds = end }
        Reminders.rest(after: Int(end.timeIntervalSinceNow.rounded(.up)))
    }

    private func note(_ exercise: ExerciseLog) -> Binding<String> {
        Binding(get: { exercise.note ?? "" }, set: { new in change(exercise.id) { $0.note = new } })
    }

    private func move(_ id: UUID, _ by: Int) {
        guard var log = store.data.activeWorkout, let i = log.exercises.firstIndex(where: { $0.id == id }),
              log.exercises.indices.contains(i + by) else { return }
        log.exercises.swapAt(i, i + by)
        store.data.activeWorkout = log
    }
}

/// The square tick at the end of a set.
struct SetTick: View {
    @Environment(\.theme) private var theme
    var on: Bool
    @State private var ticks = 0
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        ZStack {
            shape.fill(on ? theme.doneFill : (theme.isDark ? theme.card : theme.surface))
            shape.strokeBorder(on ? theme.actionOutline : (theme.isDark ? theme.card : theme.outline), lineWidth: outlineWidth)
            CheckShape()
                .stroke(theme.notTaken, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                .frame(width: 18, height: 15).opacity(on ? 0 : 1)
            CheckShape().trim(from: 0, to: on ? 1 : 0)
                .stroke(theme.onAction, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .frame(width: 18, height: 15).opacity(on ? 1 : 0)
        }
        .frame(width: 36, height: 36)
        .hop(ticks, height: 4)
        .background { Burst(trigger: ticks, color: theme.accentText, radius: 34) }
        .animation(.spring(duration: 0.4, bounce: 0.3), value: on)
        .contentShape(Rectangle())
        .onChange(of: on) { _, now in if now { ticks += 1 } }
    }
}

struct NumberBox: ViewModifier {
    @Environment(\.theme) private var theme
    var width: CGFloat
    var faded = false
    func body(content: Content) -> some View {
        content
            .multilineTextAlignment(.center)
            .font(.headline)
            .foregroundStyle(faded ? theme.secondary : theme.ink)
            .frame(width: width, height: 36)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(theme.outline, lineWidth: outlineWidth) }
    }
}
