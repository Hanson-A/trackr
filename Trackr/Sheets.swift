import SwiftUI

/// The frame every add and edit screen uses.
struct SheetFrame<Content: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    var title: String
    var saveLabel: String
    var canSave: Bool
    var save: () -> Void
    var delete: (() -> Void)?
    /// Asks before deleting when there's more to lose than the one thing.
    var deleteNote: String?
    @ViewBuilder var content: Content
    @State private var asking = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Icon("close", size: 20).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                Spacer()
                Text(title).font(.headline)
                Spacer()
                if let delete {
                    Button {
                        if deleteNote != nil { asking = true } else { delete(); dismiss() }
                    } label: {
                        Icon("trash", size: 22).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete")
                    .confirmationDialog("Delete it?", isPresented: $asking, titleVisibility: .visible) {
                        Button("Delete", role: .destructive) { delete(); dismiss() }
                    } message: { Text(deleteNote ?? "") }
                } else {
                    Color.clear.frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    content
                    Button(saveLabel) {
                        save()
                        dismiss()
                    }
                    .buttonStyle(FlatButton())
                    .disabled(!canSave)
                    .opacity(canSave ? 1 : 0.4)
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(theme.background.ignoresSafeArea())
    }
}

private func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

// MARK: Add

struct AddSheet: View {
    enum Kind: String, CaseIterable, Identifiable {
        case task, routine, food, medicine, workout
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .task: return "today"
            case .routine: return "repeat"
            case .food: return "apple"
            case .medicine: return "pill"
            case .workout: return "dumbbell"
            }
        }
    }
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State var kind = Kind.task

    private var kinds: [Kind] {
        Kind.allCases.filter {
            switch $0 {
            case .food: return store.settings.showNutrition
            case .medicine: return store.settings.showMedicine
            case .workout: return store.settings.showWorkouts
            default: return true
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(kinds) { item in choice(item) }
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            form.id(kind)
        }
        .background(theme.background.ignoresSafeArea())
    }

    private func choice(_ item: Kind) -> some View {
        let on = item == kind
        return Button { kind = item } label: {
            VStack(spacing: 8) {
                Icon(item.icon, size: 26)
                Text(item.rawValue.capitalized).font(.footnote).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? theme.onAction : theme.ink)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 20).fill(theme.action)
                    RoundedRectangle(cornerRadius: 20).strokeBorder(theme.actionOutline, lineWidth: outlineWidth)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private var form: some View {
        switch kind {
        case .task: ItemSheet(item: PlanItem(day: store.today))
        case .routine: DayRoutineSheet(routine: DayRoutine())
        case .food: FoodPicker(day: store.foodDay ?? store.today, meal: .now())
        case .medicine: MedicineSheet(medicine: Medicine())
        case .workout: RoutineSheet(routine: WorkoutRoutine())
        }
    }
}

/// Opens the right form for a line on the Today screen.
struct EditSheet: View {
    @EnvironmentObject private var store: Store
    var row: DayRow
    var body: some View {
        switch row.source {
        case .item(let id):
            if let item = store.data.items.first(where: { $0.id == id }) { ItemSheet(item: item) }
        case .medicine(let id):
            if let medicine = store.data.medicines.first(where: { $0.id == id }) { MedicineSheet(medicine: medicine) }
        case .workout(let id):
            if let routine = store.data.routines.first(where: { $0.id == id }) { RoutineSheet(routine: routine) }
        }
    }
}

// MARK: Forms

struct ItemSheet: View {
    @EnvironmentObject private var store: Store
    @State var item: PlanItem
    @State private var new: DayRoutine? = nil

    private var exists: Bool { store.data.items.contains { $0.id == item.id } }
    private var priorities: [(Priority?, String)] { [(nil, "None"), (.low, "Low"), (.medium, "Medium"), (.high, "High")] }
    private var day: Binding<Date> {
        Binding(get: { Day.date(fromKey: item.day) ?? Date() }, set: { item.day = Day.key($0) })
    }

    var body: some View {
        SheetFrame(title: exists ? "Edit task" : "New task", saveLabel: exists ? "Save" : "Add task",
                   canSave: !trimmed(item.title).isEmpty && new?.weekdays.isEmpty != true,
                   save: save, delete: exists ? { store.data.items.removeAll { $0.id == item.id } } : nil) {
            VStack(alignment: .leading, spacing: 10) {
                Field(title: "Name", prompt: "Finish the lab report", text: $item.title)
                if !exists {
                    KnownRow(text: item.title) { old in
                        item.title = old.title
                        item.note = old.note
                        item.minutes = old.minutes
                        item.priority = old.priority
                    }
                }
            }
            Field(title: "Note (optional)", prompt: "Bring the textbook", text: $item.note)
            VStack(alignment: .leading, spacing: 12) {
                Text("Priority").font(.headline)
                Choices(options: priorities, value: $item.priority)
            }
            RepeatRow(item: $item, new: $new)
            if item.routine == nil && new == nil {
                DatePicker("Day", selection: day, displayedComponents: .date).font(.headline)
            }
            TimeRow(minutes: $item.minutes)
            if item.minutes != nil { NudgeRows(remind: $item.remind, nudge: $item.nudge) }
        }
        // Setting a time is asking to hear about it.
        .onChange(of: item.minutes) { old, new in if old == nil, new != nil { item.remind = true } }
    }

    private func save() {
        item.title = trimmed(item.title)
        item.note = trimmed(item.note)
        if item.minutes == nil { item.remind = false }
        if var new {
            new.name = trimmed(new.name).isEmpty ? Day.list(new.weekdays) : trimmed(new.name)
            store.data.dayRoutines.append(new)
            item.routine = new.id
        }
        if let i = store.data.items.firstIndex(where: { $0.id == item.id }) {
            store.data.items[i] = item
        } else {
            store.data.items.append(item)
            store.data.remember(item)
        }
        if item.remind { Task { _ = await Reminders.ask(); await Reminders.refresh(store.data) } }
    }
}

struct MedicineSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State var medicine: Medicine
    /// The add page lists what's there already, unless you came from that list.
    var showsList = true

    private var exists: Bool { store.data.medicines.contains { $0.id == medicine.id } }

    private func time(_ index: Int) -> Binding<Date> {
        Binding(get: { Day.date(minutes: index < medicine.times.count ? medicine.times[index] : 480) },
                set: { if index < medicine.times.count { medicine.times[index] = Day.minutes($0) } })
    }

    var body: some View {
        SheetFrame(title: exists ? "Edit medicine" : "New medicine", saveLabel: exists ? "Save" : "Add medicine",
                   canSave: !trimmed(medicine.name).isEmpty,
                   save: save, delete: exists ? { store.data.medicines.removeAll { $0.id == medicine.id } } : nil) {
            if showsList && !exists && !store.data.medicines.isEmpty {
                MedicineList()
                Text("Add another").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            }
            Field(title: "Name", prompt: "Medicine name", text: $medicine.name)
            Field(title: "Dose", prompt: "1 capsule", text: $medicine.dose)
            VStack(alignment: .leading, spacing: 12) {
                Text("Every day at").font(.headline)
                ForEach(medicine.times.indices, id: \.self) { i in
                    HStack {
                        DatePicker("Time \(i + 1)", selection: time(i), displayedComponents: .hourAndMinute)
                        if medicine.times.count > 1 {
                            Button { medicine.times.remove(at: i) } label: {
                                Icon("close", size: 16).frame(width: 44, height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove time \(i + 1)")
                        }
                    }
                }
                if medicine.times.count < 6 {
                    Button("Add a time") { medicine.times.append(min(23 * 60, (medicine.times.last ?? 480) + 240)) }
                        .buttonStyle(FlatButton(quiet: true, height: 44))
                }
            }
            NudgeRows(remind: $medicine.remind, nudge: $medicine.nudge)
            Text("Reminders stop if the app's weekly signing lapses, so keep a backup in Apple's Health app.")
                .font(.footnote).foregroundStyle(theme.secondary)
        }
    }

    private func save() {
        medicine.name = trimmed(medicine.name)
        medicine.dose = trimmed(medicine.dose)
        medicine.times = Array(Set(medicine.times)).sorted()
        store.data.save(medicine, today: store.today)
        if medicine.remind { Task { _ = await Reminders.ask(); await Reminders.refresh(store.data) } }
    }
}

/// The medicines you already have, to change or delete.
struct MedicineList: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State private var editing: Medicine?
    @State private var deleting: Medicine?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionTitle(title: "Your medicines", detail: "\(store.data.medicines.count)")
            ForEach(store.data.medicines) { medicine in
                HStack(spacing: 4) {
                    Button { editing = medicine } label: {
                        HStack(spacing: 14) {
                            Icon("pill", size: 26).foregroundStyle(theme.listIcon)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(medicine.name).font(.headline).multilineTextAlignment(.leading)
                                Text(([medicine.dose] + medicine.times.sorted().map(Day.time)).filter { !$0.isEmpty }.joined(separator: ", "))
                                    .font(.footnote).foregroundStyle(theme.secondary).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 50).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityHint("Changes the dose or times")
                    Menu {
                        Button("Edit") { editing = medicine }
                        Button("Delete", role: .destructive) { deleting = medicine }
                    } label: { Icon("dots", size: 20).frame(width: 40, height: 44).contentShape(Rectangle()) }
                    .accessibilityLabel("Options for \(medicine.name)")
                }
                Line()
            }
        }
        .sheet(item: $editing) { medicine in MedicineSheet(medicine: medicine).styled(store) }
        .deletes($deleting, store)
    }
}

extension View {
    /// Asks first, because a medicine takes its reminders with it.
    func deletes(_ medicine: Binding<Medicine?>, _ store: Store) -> some View {
        confirmationDialog("Delete \(medicine.wrappedValue?.name ?? "this medicine")?",
                           isPresented: Binding(get: { medicine.wrappedValue != nil }, set: { if !$0 { medicine.wrappedValue = nil } }),
                           titleVisibility: .visible, presenting: medicine.wrappedValue) { one in
            Button("Delete", role: .destructive) { withAnimation(.snappy) { store.data.medicines.removeAll { $0.id == one.id } } }
        } message: { one in
            Text(one.times.count > 1 ? "All \(one.times.count) of its times and reminders go too." : "Its reminder goes too.")
        }
    }
}

struct FoodSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State var entry: FoodEntry
    var onSave: ((FoodEntry) -> Void)?
    @State private var extras = Nutrients()
    @State private var keep = false

    private var exists: Bool { store.isLogged(entry.id) }

    var body: some View {
        SheetFrame(title: exists ? "Edit food" : "Quick add", saveLabel: exists ? "Save" : "Add food",
                   canSave: !trimmed(entry.name).isEmpty,
                   save: save, delete: exists ? { store.removeFood(entry.id) } : nil) {
            HStack(spacing: 4) {
                ForEach(FoodKind.allCases) { kind in choice(kind) }
            }
            Field(title: "What did you have?", prompt: "Chicken wrap", text: $entry.name)
            VStack(spacing: 0) {
                NumberRow(title: "Calories", value: $entry.calories)
                Line()
                NumberRow(title: "Protein", unit: "g", value: $entry.protein)
                Line()
                NumberRow(title: "Carbs", unit: "g", value: $entry.carbs)
                Line()
                NumberRow(title: "Fat", unit: "g", value: $entry.fat)
            }
            MealChoices(meal: Binding(get: { entry.slot }, set: { entry.meal = $0 }))
            DisclosureGroup {
                VStack(spacing: 0) {
                    more("Fibre", "g", \.fiber); Line()
                    more("Sugar", "g", \.sugar); Line()
                    more("Saturated fat", "g", \.satFat); Line()
                    more("Sodium", "mg", \.sodium)
                }
            } label: { Text("More from the label").font(.headline).foregroundStyle(theme.ink) }
            if !exists { Toggle("Keep in my saved foods", isOn: $keep).font(.headline) }
        }
        .onAppear { extras = entry.nutrients }
    }

    private func more(_ title: String, _ unit: String, _ path: WritableKeyPath<Nutrients, Double?>) -> some View {
        NumberRow(title: title, unit: unit, value: Binding(get: { Int(extras[keyPath: path] ?? 0) }, set: { extras[keyPath: path] = $0 > 0 ? Double($0) : nil }))
    }

    private func choice(_ kind: FoodKind) -> some View {
        let on = entry.kind == kind
        return Button { entry.kind = kind } label: {
            VStack(spacing: 6) {
                Icon(kind.icon, size: 36)
                Text(kind.label).font(.footnote)
            }
            .foregroundStyle(on ? theme.onHighlight : theme.ink)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 20).fill(theme.highlight)
                    RoundedRectangle(cornerRadius: 20).strokeBorder(theme.outline, lineWidth: outlineWidth)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func save() {
        entry.name = trimmed(entry.name)
        entry.set(Nutrients(kcal: Double(entry.calories), protein: Double(entry.protein), carbs: Double(entry.carbs), fat: Double(entry.fat),
                            fiber: extras.fiber, sugar: extras.sugar, satFat: extras.satFat, sodium: extras.sodium))
        if !exists {
            // Kept as a food, so it can be logged again by the serving.
            let item = FoodItem(id: "mine-" + entry.id.uuidString, name: entry.name, kind: entry.kind, per100: entry.nutrients,
                                portions: [Portion(label: "1 serving", grams: 100)], source: .mine)
            entry.food = item
            entry.portion = item.usual
            entry.amount = 1
            if keep { store.toggleSaved(item) }
        }
        if let onSave { onSave(entry) } else { store.log(entry) }
    }
}

struct RoutineSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State var routine: WorkoutRoutine
    @State private var choosing = false

    private var exists: Bool { store.data.routines.contains { $0.id == routine.id } }

    var body: some View {
        SheetFrame(title: exists ? "Edit routine" : "New routine", saveLabel: exists ? "Save" : "Add routine",
                   canSave: !trimmed(routine.name).isEmpty,
                   save: save, delete: exists ? { store.data.routines.removeAll { $0.id == routine.id } } : nil) {
            Field(title: "Name", prompt: "Push day", text: $routine.name)
            VStack(alignment: .leading, spacing: 8) {
                Text("Exercises").font(.headline)
                ForEach($routine.exercises) { $exercise in
                    line($exercise)
                    Line()
                }
                Button { choosing = true } label: {
                    Label { Text("Add exercise") } icon: { Icon("plus", size: 18) }
                }
                .buttonStyle(FlatButton(quiet: true, height: 44))
                .padding(.top, 4)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("Show on Today (optional)").font(.headline)
                WeekdayPicker(days: $routine.weekdays)
            }
            if !routine.weekdays.isEmpty { TimeRow(minutes: $routine.minutes) }
        }
        .animation(.spring(duration: 0.4, bounce: 0.25), value: routine.exercises.map(\.id))
        .sheet(isPresented: $choosing) {
            LibrarySheet { names in routine.exercises += names.map { Exercise(name: $0) } }.styled(store)
        }
    }

    private func line(_ exercise: Binding<Exercise>) -> some View {
        let item = exercise.wrappedValue
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                ExerciseThumb(name: item.name)
                Text(item.name).font(.headline)
                Spacer(minLength: 0)
                Menu {
                    Button("Move up") { move(item.id, -1) }.disabled(item.id == routine.exercises.first?.id)
                    Button("Move down") { move(item.id, 1) }.disabled(item.id == routine.exercises.last?.id)
                    Button("Remove", role: .destructive) { routine.exercises.removeAll { $0.id == item.id } }
                } label: {
                    Icon("dots", size: 20).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Options for \(item.name)")
            }
            HStack {
                RestMenu(rest: item.rest ?? store.settings.restSeconds) { exercise.wrappedValue.rest = $0 }
                Spacer()
                Stepper(item.sets == 1 ? "1 set" : "\(item.sets) sets", value: exercise.sets, in: 1...12)
                    .font(.subheadline.weight(.medium))
                    .fixedSize()
            }
        }
        .padding(.vertical, 6)
    }

    private func move(_ id: UUID, _ by: Int) {
        guard let i = routine.exercises.firstIndex(where: { $0.id == id }),
              routine.exercises.indices.contains(i + by) else { return }
        routine.exercises.swapAt(i, i + by)
    }

    private func save() {
        routine.name = trimmed(routine.name)
        routine.exercises.removeAll { trimmed($0.name).isEmpty }
        if let i = store.data.routines.firstIndex(where: { $0.id == routine.id }) {
            store.data.routines[i] = routine
        } else {
            store.data.routines.append(routine)
        }
    }
}
