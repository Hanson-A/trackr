import SwiftUI

// Tasks happen once. A routine is a set of tasks that comes back on the days you pick.

private func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

/// One line to type a task into. Return adds it and keeps the keyboard up for the next one.
struct QuickAdd: View {
    @Environment(\.theme) private var theme
    var prompt: String
    @Binding var text: String
    var add: () -> Void
    @FocusState private var typing: Bool

    var body: some View {
        HStack(spacing: 10) {
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(theme.secondary))
                .font(.headline).submitLabel(.next)
                .focused($typing)
                .onSubmit { add(); typing = true }
            Button { add(); typing = true } label: {
                Icon("plus", size: 18).foregroundStyle(theme.onAction)
                    .frame(width: 30, height: 30)
                    .background(theme.action, in: Circle())
                    .overlay { Circle().strokeBorder(theme.actionOutline, lineWidth: outlineWidth) }
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(Press())
            .opacity(trimmed(text).isEmpty ? 0.35 : 1).disabled(trimmed(text).isEmpty)
            .accessibilityLabel("Add it")
        }
        .padding(.leading, 16).padding(.trailing, 4)
        .frame(minHeight: 48)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(theme.outline, lineWidth: outlineWidth) }
    }
}

/// Tasks from before, to tap instead of typing. Holding one offers to forget it.
struct KnownRow: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    var text: String
    var without: [String] = []
    var pick: (KnownTask) -> Void

    var body: some View {
        let known = store.data.suggestions(for: text, without: without)
        if !known.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Added before").font(.footnote).foregroundStyle(theme.secondary)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(known) { task in
                            Button { withAnimation(.snappy) { pick(task) } } label: {
                                Text(task.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                    .padding(.horizontal, 14).frame(minHeight: 34)
                                    .background(theme.quietButton, in: Capsule())
                                    .overlay { Capsule().strokeBorder(theme.isDark ? theme.quietButton : theme.outline, lineWidth: outlineWidth) }
                                    .frame(minHeight: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(Press(scale: 0.95))
                            .contextMenu { Button("Forget this task", role: .destructive) { withAnimation { store.data.forgetTask(task.id) } } }
                        }
                    }
                }
                .scrollIndicators(.hidden).scrollClipDisabled()
            }
        }
    }
}

/// Opens every morning from the reminder: add what's extra today, see what the routines already hold.
struct PlanSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var editing: PlanItem? = nil

    var body: some View {
        let extra = store.data.items.filter { $0.routine == nil && $0.day == store.today }
        let left = store.data.unfinished(before: store.today)
        let mine = Set(extra.map(\.id.uuidString))
        let rest = store.rows.filter { !mine.contains($0.id) }

        SheetFrame(title: "Plan your day", saveLabel: "Done", canSave: true, save: { store.plan(text) }) {
            VStack(alignment: .leading, spacing: 4) {
                QuickAdd(prompt: "Add a task for today", text: $text) {
                    withAnimation(.snappy) { store.plan(text) }
                    text = ""
                }
                KnownRow(text: text, without: store.rows.map(\.title)) { store.plan($0.title); text = "" }.padding(.top, 8)
                ForEach(extra) { item in
                    line(item.title, detail: item.minutes.map(Day.time), icon: "list") { editing = item } trailing: {
                        Button { withAnimation(.snappy) { store.data.items.removeAll { $0.id == item.id } } } label: {
                            Icon("close", size: 16).foregroundStyle(theme.secondary).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel("Remove \(item.title)")
                    }
                }
                Text("Just for today. Anything that should come back goes in a routine.")
                    .font(.footnote).foregroundStyle(theme.secondary).padding(.top, 6)
            }
            if !left.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(title: "Didn't get done")
                    ForEach(left) { item in
                        line(item.title, detail: Day.date(fromKey: item.day)?.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()), icon: "list") { editing = item } trailing: {
                            Button("Do today") {
                                guard let i = store.data.items.firstIndex(where: { $0.id == item.id }) else { return }
                                withAnimation(.snappy) { store.data.items[i].day = store.today }
                            }
                            .buttonStyle(FlatButton(quiet: true, height: 34)).font(.footnote).frame(width: 96)
                        }
                    }
                }
            }
            if !rest.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(title: "Already on today", detail: rest.count == 1 ? "1 task" : "\(rest.count) tasks")
                    ForEach(rest) { row in
                        line(row.title, detail: [row.minutes.map(Day.time), row.routine].compactMap { $0 }.joined(separator: ", "), icon: row.icon, open: nil) { EmptyView() }
                    }
                }
            }
        }
        .sheet(item: $editing) { ItemSheet(item: $0).styled(store) }
    }

    private func line<T: View>(_ title: String, detail: String?, icon: String, open: (() -> Void)?, @ViewBuilder trailing: () -> T) -> some View {
        HStack(spacing: 12) {
            Button { open?() } label: {
                HStack(spacing: 12) {
                    Icon(icon, size: 22).foregroundStyle(theme.listIcon)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                        if let detail, !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(theme.secondary) }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(open == nil)
            trailing()
        }
        .frame(minHeight: 48)
    }
}

/// All the routines, from the button at the top of Today.
struct RoutinesSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State private var editing: DayRoutine? = nil

    var body: some View {
        SheetFrame(title: "Routines", saveLabel: "Done", canSave: true, save: {}) {
            Text("A routine is a set of tasks that comes back on the days you pick. Medicine and scheduled workouts repeat by themselves.")
                .font(.subheadline).foregroundStyle(theme.secondary)
            VStack(spacing: 10) {
                ForEach(store.data.dayRoutines) { routine in
                    let tasks = store.data.tasks(in: routine.id)
                    Button { editing = routine } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(routine.name).font(.headline)
                                Spacer(minLength: 8)
                                Text(Day.list(routine.weekdays)).font(.footnote).foregroundStyle(theme.secondary)
                            }
                            Text(tasks.isEmpty ? "No tasks yet" : tasks.map(\.title).joined(separator: ", "))
                                .font(.footnote).foregroundStyle(theme.secondary).lineLimit(2).multilineTextAlignment(.leading)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.isDark || theme.flat ? theme.card : theme.surface, in: RoundedRectangle(cornerRadius: 20))
                        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(theme.isDark ? theme.card : theme.outline, lineWidth: outlineWidth) }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(Press(scale: 0.97))
                    .accessibilityHint("Opens it to edit")
                }
                Button { editing = DayRoutine() } label: {
                    Label { Text("New routine") } icon: { Icon("plus", size: 18) }
                }
                .buttonStyle(FlatButton(quiet: true, height: 44))
            }
        }
        .sheet(item: $editing) { DayRoutineSheet(routine: $0).styled(store) }
    }
}

struct DayRoutineSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State var routine: DayRoutine
    @State private var tasks: [PlanItem] = []
    @State private var text = ""
    @State private var loaded = false

    private var exists: Bool { store.data.dayRoutines.contains { $0.id == routine.id } }

    var body: some View {
        SheetFrame(title: exists ? "Edit routine" : "New routine", saveLabel: exists ? "Save" : "Add routine",
                   canSave: !trimmed(routine.name).isEmpty && !routine.weekdays.isEmpty,
                   save: save, delete: exists ? { store.deleteRoutine(routine.id) } : nil,
                   deleteNote: tasks.isEmpty ? nil : "Its \(tasks.count == 1 ? "task" : "\(tasks.count) tasks") will be deleted too.") {
            Field(title: "Name", prompt: "Morning", text: $routine.name)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Repeat on").font(.headline)
                    Spacer()
                    Text(Day.list(routine.weekdays)).font(.footnote).foregroundStyle(theme.secondary)
                }
                WeekdayPicker(days: $routine.weekdays)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Tasks").font(.headline)
                ForEach($tasks) { $task in
                    line($task)
                    Line()
                }
                QuickAdd(prompt: "Add a task", text: $text) { withAnimation(.snappy) { take() } }.padding(.top, 4)
                KnownRow(text: text, without: tasks.map(\.title)) { old in
                    tasks.append(PlanItem(title: old.title, note: old.note, day: store.today, minutes: old.minutes, remind: old.minutes != nil, priority: old.priority))
                    text = ""
                }
                .padding(.top, 4)
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            tasks = store.data.tasks(in: routine.id)
        }
    }

    private func line(_ task: Binding<PlanItem>) -> some View {
        let item = task.wrappedValue
        return HStack(spacing: 8) {
            TextField("Task", text: task.title).font(.subheadline.weight(.semibold)).accessibilityLabel("Task name")
            if item.minutes != nil {
                DatePicker("Time for \(item.title)", selection: Binding(get: { Day.date(minutes: item.minutes ?? 540) },
                                                                       set: { task.wrappedValue.minutes = Day.minutes($0) }),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
            }
            Menu {
                if item.minutes == nil {
                    Button("Set a time") { task.wrappedValue.minutes = 9 * 60; task.wrappedValue.remind = true }
                } else {
                    Button(item.remind ? "Stop reminding me" : "Remind me") { task.wrappedValue.remind.toggle() }
                    if item.remind {
                        Picker("When", selection: Binding(get: { item.nudge?.before ?? 0 }, set: { task.wrappedValue.nudge = Nudge(before: $0, alarm: item.nudge?.alarm ?? false) })) {
                            ForEach(Nudge.choices, id: \.self) { Text(Nudge.label($0)).tag($0) }
                        }
                        .pickerStyle(.menu)
                        Picker("How", selection: Binding(get: { item.nudge?.alarm ?? false }, set: { ring in
                            task.wrappedValue.nudge = Nudge(before: item.nudge?.before ?? 0, alarm: ring)
                            if ring { Task { _ = await AlarmBell.ask() } }
                        })) {
                            Text("Notification").tag(false)
                            Text("Alarm").tag(true)
                        }
                        .pickerStyle(.menu)
                    }
                    Button("Remove the time") { task.wrappedValue.minutes = nil; task.wrappedValue.remind = false }
                }
                Picker("Priority", selection: task.priority) {
                    Text("No priority").tag(Priority?.none)
                    ForEach(Priority.allCases) { Text("\($0.label) priority").tag(Priority?.some($0)) }
                }
                .pickerStyle(.menu)
                Button("Remove", role: .destructive) { withAnimation(.snappy) { tasks.removeAll { $0.id == item.id } } }
            } label: {
                Icon("dots", size: 20).frame(width: 40, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Options for \(item.title)")
        }
        .frame(minHeight: 46)
    }

    private func take() {
        guard !trimmed(text).isEmpty else { return }
        tasks.append(PlanItem(title: trimmed(text), day: store.today))
        text = ""
    }

    private func save() {
        take()
        routine.name = trimmed(routine.name)
        tasks = tasks.filter { !trimmed($0.title).isEmpty }
        store.save(routine, tasks: tasks)
        if tasks.contains(where: \.remind) { Task { _ = await Reminders.ask(); await Reminders.refresh(store.data) } }
    }
}

/// Once, or in one of your routines.
struct RepeatRow: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Binding var item: PlanItem
    @Binding var new: DayRoutine?

    private var label: String {
        if new != nil { return "New routine" }
        return store.data.routine(of: item)?.name ?? "Never"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Repeats").font(.headline)
                Spacer()
                Menu {
                    Button("Never") { item.routine = nil; item.day = max(item.day, store.today); new = nil }
                    ForEach(store.data.dayRoutines) { routine in
                        Button("\(routine.name), \(Day.list(routine.weekdays))") { item.routine = routine.id; new = nil }
                    }
                    Button("New routine") { new = DayRoutine(); item.routine = nil }
                } label: {
                    HStack(spacing: 6) { Text(label).font(.headline); Icon("down", size: 16) }
                        .foregroundStyle(theme.ink)
                        .padding(.horizontal, 14).frame(minHeight: 36)
                        .background(theme.quietButton, in: Capsule())
                        .overlay { Capsule().strokeBorder(theme.isDark ? theme.quietButton : theme.outline, lineWidth: outlineWidth) }
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Repeats, \(label)")
            }
            if new != nil {
                Field(title: "Routine name", prompt: "Morning", text: Binding(get: { new?.name ?? "" }, set: { new?.name = $0 }))
                WeekdayPicker(days: Binding(get: { new?.weekdays ?? [] }, set: { new?.weekdays = $0 }))
            }
            Text(note).font(.footnote).foregroundStyle(theme.secondary)
        }
    }

    private var note: String {
        if let new { return new.weekdays.isEmpty ? "Pick at least one day." : "Comes back: \(Day.list(new.weekdays).lowercasedFirst)." }
        if let routine = store.data.routine(of: item) { return "Comes back with this routine: \(Day.list(routine.weekdays).lowercasedFirst)." }
        return "Just for its day. To repeat it, put it in a routine."
    }
}

private extension String {
    /// "every day", but "Mon, Wed" keeps its capitals.
    var lowercasedFirst: String { ["Every day", "Weekdays", "Weekends"].contains(self) ? lowercased() : self }
}
