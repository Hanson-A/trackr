import SwiftUI

struct WorkoutsView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepCounter
    @Environment(\.theme) private var theme
    @Binding var training: Bool
    @State private var editing: WorkoutRoutine? = nil

    var body: some View {
        Page {
            PageTitle(title: "Workouts")
            if store.settings.showWorkouts { top }
            if store.settings.showSteps { stepCount }
            if store.settings.showWorkouts {
                week
                routines
                records
            }
        }
        .sheet(item: $editing) { routine in RoutineSheet(routine: routine).styled(store) }
    }

    private var planned: WorkoutRoutine? {
        store.data.routines.first {
            $0.weekdays.contains(Day.weekday(store.now)) && store.data.done[store.today]?[$0.id.uuidString] == nil
        }
    }

    @ViewBuilder private var top: some View {
        if let active = store.data.activeWorkout {
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    Text("In progress").font(.subheadline.weight(.medium))
                    Text(active.name).font(.system(size: 34, weight: .bold))
                    Text("\(active.doneSets) of \(active.totalSets) sets done")
                }
                startButton("Resume workout") { training = true }
            }
        } else if let routine = planned {
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    Text(routine.minutes.map { "Today at " + Day.time($0) } ?? "Planned today")
                        .font(.subheadline.weight(.medium))
                    Text(routine.name).font(.system(size: 34, weight: .bold))
                    Text(count(routine.exercises.count, "exercise"))
                }
                startButton("Start workout") { begin(routine) }
            }
        } else {
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Nothing planned today").font(.title2.bold())
                    Text("Start an empty workout and add exercises as you go.")
                }
                startButton("Start workout") { begin(nil) }
            }
        }
    }

    private func startButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { Text(title) } icon: { Icon("play", size: 20) }
        }
        .buttonStyle(FlatButton())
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

    private var routines: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                SectionTitle(title: "Routines")
                Button { editing = WorkoutRoutine() } label: {
                    Icon("plus", size: 22).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, -11)
                .accessibilityLabel("New routine")
            }
            if store.data.routines.isEmpty {
                Text("Tap + to make one, like Push or Legs.").foregroundStyle(theme.secondary)
            }
            ForEach(store.data.routines) { routine in
                HStack(spacing: 16) {
                    Button { editing = routine } label: {
                        HStack(spacing: 16) {
                            Icon("dumbbell").foregroundStyle(theme.listIcon)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(routine.name).font(.headline)
                                Text(subtitle(routine)).font(.footnote).foregroundStyle(theme.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens it to edit")
                    Button { begin(routine) } label: {
                        Icon("play", size: 20).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, -12)
                    .accessibilityLabel("Start \(routine.name)")
                }
                .frame(minHeight: 64)
                if routine.id != store.data.routines.last?.id { Line() }
            }
        }
    }

    private func subtitle(_ routine: WorkoutRoutine) -> String {
        let exercises = count(routine.exercises.count, "exercise")
        return routine.weekdays.isEmpty ? exercises : exercises + ", " + (routine.weekdays.count == 7 ? "every day" : Day.list(routine.weekdays))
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
                    .frame(minHeight: 64)
                    if record.id != best.last?.id { Line() }
                }
            }
        }
    }
}

struct ActiveWorkoutView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var restEnds: Date? = nil
    @State private var newExercise = ""
    @State private var discarding = false

    private var log: WorkoutLog { store.data.activeWorkout ?? WorkoutLog() }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    stats
                    ForEach(log.exercises) { exercise in section(exercise) }
                    addExercise
                    Button("Discard workout", role: .destructive) { discarding = true }
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .padding(24)
                .padding(.bottom, restEnds == nil ? 0 : 90)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) { if let end = restEnds { restBar(end) } }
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
                Icon("back", size: 22).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back, keeps the workout going")
            Spacer()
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
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var stats: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(log.start, style: .timer).font(.title2.bold()).monospacedDigit()
                Text("Time").font(.footnote).foregroundStyle(theme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            stat("\(Int(log.volume).formatted()) lb", "Volume")
            stat("\(log.doneSets) of \(log.totalSets)", "Sets")
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading) {
            Text(value).font(.title2.bold())
            Text(label).font(.footnote).foregroundStyle(theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section(_ exercise: ExerciseLog) -> some View {
        let last = store.lastSets(exercise.name)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(exercise.name).font(.title2.bold())
                Spacer()
                Menu {
                    Button("Remove last set") { change(exercise.id) { if $0.sets.count > 1 { $0.sets.removeLast() } } }
                    Button("Remove exercise", role: .destructive) {
                        store.data.activeWorkout?.exercises.removeAll { $0.id == exercise.id }
                    }
                } label: {
                    Icon("more", size: 22).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Options for \(exercise.name)")
            }
            columns
            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { index, set in
                setRow(exercise.id, index, set, index < last.count ? last[index] : nil)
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
            .buttonStyle(FlatButton(quiet: true, height: 44))
        }
    }

    private var columns: some View {
        HStack {
            Text("Set").frame(width: 32)
            Text("Last time").frame(maxWidth: .infinity)
            Text("lb").frame(width: 76)
            Text("Reps").frame(width: 60)
            Color.clear.frame(width: 44, height: 1)
        }
        .font(.footnote)
        .foregroundStyle(theme.secondary)
    }

    private func setRow(_ exercise: UUID, _ index: Int, _ set: SetLog, _ last: SetLog?) -> some View {
        HStack {
            Text("\(index + 1)").frame(width: 32).foregroundStyle(theme.secondary)
            Text(last.map { "\($0.weight.formatted()) x \($0.reps)" } ?? "-")
                .foregroundStyle(theme.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            TextField("0", value: weight(exercise, set.id), format: .number)
                .keyboardType(.decimalPad)
                .modifier(NumberBox(width: 76))
                .accessibilityLabel("Weight, set \(index + 1)")
            TextField("0", value: reps(exercise, set.id), format: .number)
                .keyboardType(.numberPad)
                .modifier(NumberBox(width: 60))
                .accessibilityLabel("Reps, set \(index + 1)")
            Button { tick(exercise, set) } label: { Tick(on: set.done) }
                .buttonStyle(.plain)
                .accessibilityLabel(set.done ? "Set \(index + 1) done" : "Finish set \(index + 1)")
        }
        .font(.subheadline.weight(.medium))
    }

    private var addExercise: some View {
        VStack(spacing: 10) {
            Field(title: "Add an exercise", prompt: "Bench press", text: $newExercise)
                .submitLabel(.done)
                .onSubmit(append)
            if !newExercise.trimmingCharacters(in: .whitespaces).isEmpty {
                Button("Add exercise", action: append).buttonStyle(FlatButton(height: 48))
            }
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

    private func tick(_ exercise: UUID, _ set: SetLog) {
        let finishing = !set.done
        changeSet(exercise, set.id) { $0.done = finishing }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if finishing { setRest(Date().addingTimeInterval(Double(store.settings.restSeconds))) }
    }

    private func setRest(_ end: Date) {
        withAnimation(.snappy) { restEnds = end }
        Reminders.rest(after: Int(end.timeIntervalSinceNow.rounded(.up)))
    }

    private func append() {
        let name = newExercise.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let last = store.lastSets(name)
        let sets = last.isEmpty ? [SetLog(), SetLog(), SetLog()] : last.map { SetLog(weight: $0.weight, reps: $0.reps) }
        store.data.activeWorkout?.exercises.append(ExerciseLog(name: name, sets: sets))
        newExercise = ""
    }
}

struct NumberBox: ViewModifier {
    @Environment(\.theme) private var theme
    var width: CGFloat
    func body(content: Content) -> some View {
        content
            .multilineTextAlignment(.center)
            .font(.headline)
            .frame(width: width, height: 38)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(theme.outline, lineWidth: outlineWidth) }
    }
}
