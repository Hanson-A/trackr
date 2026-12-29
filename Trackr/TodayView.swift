import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Binding var training: Bool
    var openFocus: () -> Void = {}
    @State private var editing: DayRow? = nil
    @State private var routines = Demo.sheet == "routines"

    var body: some View {
        let rows = store.rows
        let open = rows.filter { !$0.isDone }
        let done = rows.filter(\.isDone).sorted { ($0.doneAt ?? .now) < ($1.doneAt ?? .now) }

        Page {
            HStack {
                corner("edit", "Plan your day") { store.planning = true }
                PageTitle(title: "Today",
                          subtitle: store.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                corner("repeat", "Routines") { routines = true }
            }
            if rows.isEmpty {
                empty
            } else {
                progress(done.count, rows.count)
                if let next = open.first { upNext(next) } else { allDone }
                if open.count > 1 { list(Array(open.dropFirst())) }
                if !done.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        SectionTitle(title: "Done", detail: "\(done.count) of \(rows.count)")
                        list(done)
                    }
                }
            }
        }
        .sheet(isPresented: $routines) { RoutinesSheet().styled(store) }
        .sheet(item: $editing) { row in EditSheet(row: row).styled(store) }
    }

    private func corner(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Icon(icon, size: 24).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(Press()).accessibilityLabel(label)
    }

    private var empty: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text("Nothing here yet").font(.title2.bold())
                Text("Tap + to add a task for today. Tasks that should come back go in a routine.")
            }
        }
    }

    private var allDone: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text("All done").font(.system(size: 26, weight: .bold))
                Text("That's everything for today.")
            }
        }
    }

    private func progress(_ done: Int, _ total: Int) -> some View {
        Group {
            if total <= 12 {
                HStack(spacing: 6) {
                    ForEach(0..<total, id: \.self) { i in
                        Capsule()
                            .fill(i < done ? theme.action : theme.surface)
                            .overlay {
                                Capsule().strokeBorder(i < done ? theme.actionOutline : theme.outline, lineWidth: outlineWidth)
                            }
                            .frame(height: 9)
                    }
                }
            } else {
                ProgressLine(value: Double(done) / Double(total), color: theme.action)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(done) of \(total) done")
    }

    private func when(_ row: DayRow) -> String {
        guard let time = row.minutes else { return "Up next, any time" }
        return time < Day.minutes(store.now) ? "Due since \(Day.time(time))" : "Up next at \(Day.time(time))"
    }

    private func upNext(_ row: DayRow) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text(when(row)).font(.subheadline.weight(.medium))
                Text(row.title).font(.system(size: 26, weight: .bold))
                if !row.note.isEmpty { Text(row.note) }
            }
            HStack(spacing: 10) {
                if case .workout(let id) = row.source {
                    Button {
                        if store.data.activeWorkout == nil {
                            store.start(store.data.routines.first { $0.id == id })
                        }
                        training = true
                    } label: {
                        Label { Text("Start") } icon: { Icon("play", size: 20) }
                    }
                    .buttonStyle(FlatButton())
                } else {
                    Button { tick(row) } label: {
                        Label { Text("Done") } icon: { Icon("check", size: 20) }
                    }
                    .buttonStyle(FlatButton())
                }
                if case .item = row.source, store.settings.showFocus {
                    Button { store.focusOn = row; openFocus() } label: { Icon("timer", size: 22) }
                        .buttonStyle(FlatButton(quiet: true)).frame(width: 52).accessibilityLabel("Focus on this")
                }
                Button("Later") { withAnimation(.spring(duration: 0.45, bounce: 0.25)) { store.later(row) } }
                    .buttonStyle(FlatButton(quiet: true))
                    .frame(width: 80)
                    .accessibilityHint("Moves it an hour later")
            }
        }
    }

    private func list(_ rows: [DayRow]) -> some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                rowLine(row)
                if row.id != rows.last?.id { Line() }
            }
        }
    }

    private func rowLine(_ row: DayRow) -> some View {
        HStack(spacing: 13) {
            Button { editing = row } label: {
                HStack(spacing: 13) {
                    Icon(row.icon, size: 23).foregroundStyle(theme.listIcon)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.title).font(.headline)
                            .foregroundStyle(row.isDone ? theme.secondary : theme.ink)
                        if let text = caption(row) {
                            Text(text).font(.footnote).foregroundStyle(theme.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                    if row.priority > 0 && !row.isDone {
                        Icon("flag", size: 18).foregroundStyle(row.priority == 3 ? theme.urgent : theme.secondary)
                            .opacity(row.priority == 1 ? 0.6 : 1)
                            .accessibilityElement().accessibilityLabel(Priority(rawValue: row.priority).map { "\($0.label) priority" } ?? "")
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens it to edit")
            Button { tick(row) } label: { Tick(on: row.isDone) }
                .buttonStyle(.plain)
                .padding(.trailing, -8)
                .accessibilityLabel(row.isDone ? "Mark \(row.title) not done" : "Mark \(row.title) done")
        }
        .frame(minHeight: 52)
    }

    private func caption(_ row: DayRow) -> String? {
        if let doneAt = row.doneAt { return doneAt.formatted(date: .omitted, time: .shortened) }
        let parts = [row.minutes.map(Day.time), row.routine].compactMap { $0 }
        return parts.isEmpty ? (row.note.isEmpty ? nil : row.note) : parts.joined(separator: ", ")
    }

    private func tick(_ row: DayRow) {
        withAnimation(.spring(duration: 0.45, bounce: 0.25)) { store.toggle(row) }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
