import SwiftUI

struct NutritionView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepCounter
    @Environment(\.theme) private var theme
    @State private var food: FoodEntry? = nil
    @State private var shown: DayRow? = nil
    @State private var filled = 0.0
    @State private var cupsBefore = 0
    @State private var goalHits = 0
    @State private var picking: Meal? = nil
    /// A planned food being replaced with what you really had.
    @State private var swapping: FoodEntry? = nil
    @State private var icon: IconChoice? = nil
    @State private var saving: SavedMeal? = nil
    @State private var stats = false
    @State private var goals = false
    @State private var weighing = false
    @State private var choosingDay = false
    @State private var changing: Medicine? = nil
    @State private var deleting: Medicine? = nil
    @State private var showLeft = false
    @State private var burned = 0

    private var day: String { store.foodDay ?? store.today }
    private var isToday: Bool { day == store.today }
    /// A day that hasn't come yet only has a plan.
    private var isAhead: Bool { day > store.today }

    var body: some View {
        Page {
            title
            if store.settings.showNutrition {
                ring
                macros
            }
            if store.settings.showMedicine && isToday { medicine }
            if store.settings.showWater && !isAhead { water }
            if store.settings.showNutrition {
                diary
                tools
            }
        }
        .sheet(item: $food) { entry in EntrySheet(entry: entry).styled(store) }
        .sheet(item: $swapping) { entry in
            FoodPicker(title: "Instead of \(entry.name)", day: entry.day, meal: entry.slot, onAdd: { new in
                withAnimation { store.swap(entry, for: new) }
            }).styled(store)
        }
        .sheet(item: $picking) { meal in FoodPicker(day: day, meal: meal).styled(store) }
        .sheet(item: $saving) { meal in MealEditor(meal: meal).styled(store) }
        .sheet(item: $changing) { medicine in MedicineSheet(medicine: medicine).styled(store) }
        .deletes($deleting, store)
        .sheet(isPresented: $stats) { FoodStats().styled(store) }
        .sheet(isPresented: $goals) { GoalsGlance().styled(store) }
        .sheet(item: $icon) { IconPicker(choice: $0).styled(store) }
        .sheet(isPresented: $weighing) { WeightSheet().styled(store).presentationDetents([.medium]) }
        .sheet(isPresented: $choosingDay) {
            DatePicker("Day", selection: dayDate, in: ...store.now.addingTimeInterval(90 * 86400), displayedComponents: .date)
                .datePickerStyle(.graphical).padding(20)
                .styled(store).presentationDetents([.height(420)]).presentationBackground(theme.background)
        }
        .task(id: "\(day)-\(steps.steps / 100)-\(store.settings.addBurned)-\(store.data.workouts.count)") {
            burned = store.burned(on: day, steps: isToday ? steps.steps : store.data.steps[day] ?? 0)
        }
        .onDisappear { store.foodDay = nil }
    }

    // MARK: Day

    private var dayDate: Binding<Date> {
        Binding(get: { Day.date(fromKey: day) ?? store.now }, set: { go(to: Day.key($0)); choosingDay = false })
    }

    private func go(to key: String) {
        withAnimation(.spring(duration: 0.4, bounce: 0.15)) { store.foodDay = key == store.today ? nil : key }
    }

    private var title: some View {
        HStack {
            arrow("left", "Day before") { go(to: Day.add(-1, to: day)) }
            Button { choosingDay = true } label: {
                PageTitle(title: "Nutrition", subtitle: Day.name(day, today: store.today) + (isAhead ? " (plan)" : ""))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityHint("Choose a day")
            arrow("right", "Day after") { go(to: Day.add(1, to: day)) }
        }
    }

    private func arrow(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Icon(icon, size: 20).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(Press()).accessibilityLabel(label)
    }

    // MARK: Diary

    private var diary: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Meal.allCases) { meal in section(meal) }
        }
    }

    private func section(_ meal: Meal) -> some View {
        let entries = store.foods(on: day).filter { $0.slot == meal }
        let planned = store.planned(on: day).filter { $0.slot == meal }
        let last = Day.add(-1, to: day)
        // Before a day that hasn't come yet, yesterday may only have a plan itself.
        let before = (store.foods(on: last) + (last >= store.today ? store.planned(on: last) : [])).filter { $0.slot == meal }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(meal.label).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                if !entries.isEmpty {
                    Text("\(entries.reduce(0) { $0 + $1.calories }) Cals").font(.subheadline).foregroundStyle(theme.secondary)
                } else if isAhead && !planned.isEmpty {
                    Text("\(planned.reduce(0) { $0 + $1.calories }) Cals").font(.subheadline).foregroundStyle(theme.secondary)
                }
                if !entries.isEmpty || !before.isEmpty || (planned.count > 1 && !isAhead) {
                    Menu {
                        if planned.count > 1 && !isAhead { Button("Ate everything planned") { eat(planned) } }
                        if !before.isEmpty { Button("Copy from the day before") { withAnimation { store.copy(before, to: day, meal: meal) } } }
                        if !entries.isEmpty {
                            if !isToday { Button("Copy to today") { store.copy(entries, to: store.today, meal: meal) } }
                            if entries.count > 1 { Button("Combine into one meal") { withAnimation { store.combine(entries, meal: meal, day: day) } } }
                            Button("Save as a meal") { saving = SavedMeal(name: "", items: entries.flatMap { $0.items ?? [$0] }) }
                        }
                    } label: { Icon("more", size: 20).frame(width: 40, height: 44).contentShape(Rectangle()) }
                    .accessibilityLabel("Options for \(meal.label)")
                }
                Button { picking = meal } label: { Icon("plus", size: 22).frame(width: 40, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(Press()).padding(.trailing, -8).accessibilityLabel("Add to \(meal.label)")
            }
            ForEach(planned) { entry in
                plannedRow(entry)
                if entry.id != planned.last?.id || !entries.isEmpty { Line() }
            }
            ForEach(entries) { entry in
                HStack(spacing: 6) {
                Button { food = entry } label: {
                    HStack(spacing: 14) {
                        Icon(entry.icon, size: 24).foregroundStyle(theme.listIcon)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.name).font(.headline).lineLimit(1)
                            if let amount = entry.detail { Text(amount).font(.footnote).foregroundStyle(theme.secondary).lineLimit(1) }
                        }
                        Spacer(minLength: 8)
                        Text("\(entry.calories)").font(.headline)
                    }
                    .frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if entry.fromPlan == true {
                    Button { withAnimation(.snappy) { store.uneat(entry.id) } } label: { Tick(on: true) }
                        .buttonStyle(Press()).padding(.trailing, -10).accessibilityLabel("Ate \(entry.name)").accessibilityHint("Puts it back in the plan")
                }
                }
                .contextMenu {
                    if !isToday { Button("Copy to today") { store.copy([entry], to: store.today) } }
                    if entry.items != nil { Button("Split into separate foods") { withAnimation { store.split(id: entry.id) } } }
                    if let item = entry.food { Button(store.isSaved(item) ? "Remove from saved" : "Save this food") { store.toggleSaved(item) } }
                    Button("Change the icon") { choose(entry) }
                    Button("Delete", role: .destructive) { withAnimation { store.removeFood(entry.id) } }
                }
                if entry.id != entries.last?.id { Line() }
            }
            if entries.isEmpty && planned.isEmpty { Line().padding(.top, 4) }
        }
    }

    private func choose(_ entry: FoodEntry) { icon = IconChoice(id: entry.iconKey, name: entry.name, now: entry.icon) }

    private func eat(_ entries: [FoodEntry]) {
        withAnimation(.snappy) { store.eat(Set(entries.map(\.id))) }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// Food you planned. It's quieter than eaten food, and only counts once it's ticked.
    private func plannedRow(_ entry: FoodEntry) -> some View {
        HStack(spacing: 2) {
            Button { food = entry } label: {
                HStack(spacing: 14) {
                    Icon(entry.icon, size: 24).foregroundStyle(theme.listIcon)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.name).font(.headline).lineLimit(1)
                        Text([isAhead ? nil : "Planned", entry.detail, "\(entry.calories) Cals"].compactMap { $0 }.joined(separator: ", "))
                            .font(.footnote).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .foregroundStyle(isAhead ? theme.ink : theme.secondary)
                .frame(minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                Button("Replace") { swapping = entry }
                Button("Change the amount") { food = entry }
                Button("Change the icon") { choose(entry) }
                if entry.items != nil { Button("Split into separate foods") { withAnimation { store.split(id: entry.id) } } }
                Button("Remove", role: .destructive) { withAnimation { store.removeFood(entry.id) } }
            } label: { Icon("dots", size: 20).frame(width: 40, height: 44).contentShape(Rectangle()) }
            .accessibilityLabel("Options for \(entry.name)")
            if !isAhead {
                Button { eat([entry]) } label: { Tick(on: false) }
                    .buttonStyle(Press()).padding(.trailing, -10).accessibilityLabel("Not eaten yet, \(entry.name)").accessibilityHint("Logs it as eaten")
            }
        }
    }

    private var tools: some View {
        HStack(spacing: 10) {
            tool("stats", "Progress") { stats = true }
            tool("scale", "Weight") { weighing = true }
            tool("calculator", "Goals") { goals = true }
        }
    }

    private func tool(_ icon: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) { Icon(icon, size: 25); Text(title).font(.footnote.weight(.medium)) }
                .frame(maxWidth: .infinity, minHeight: 62)
                .background(theme.isDark ? theme.card : theme.surface, in: RoundedRectangle(cornerRadius: 20))
                .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(theme.isDark ? theme.card : theme.outline, lineWidth: outlineWidth) }
                .contentShape(Rectangle())
        }
        .buttonStyle(Press(scale: 0.95))
    }

    // MARK: Calories

    /// Where logged food sits around the ring, starting with the four spots from the design.
    /// Degrees clockwise from the right, all the same distance from the ring.
    private static let spots: [Double] = [-130, -50, 174, 30, 133, -9, -90, 78]

    private var ring: some View {
        let planned = Int(store.data.planned(on: day).kcal.rounded())
        let eaten = isAhead ? planned : Int(store.data.eaten(on: day).kcal.rounded())
        let goal = max(1, store.settings.calorieGoal + burned)
        let shown = showLeft ? abs(goal - eaten) : eaten
        let share = min(1, Double(eaten) / Double(goal))
        let recent = Array((isAhead ? store.planned(on: day) : store.foods(on: day)).suffix(Self.spots.count))
        let size: CGFloat = 172

        return ZStack {
            Circle().strokeBorder(theme.outline, lineWidth: 15.2)
            Circle().strokeBorder(theme.surface, lineWidth: 12.4).padding(1.4)
            if filled > 0 {
                Circle().inset(by: 7.6).trim(from: 0, to: filled)
                    .stroke(theme.actionOutline, style: StrokeStyle(lineWidth: 15.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Circle().inset(by: 7.6).trim(from: 0, to: filled)
                    .stroke(theme.action, style: StrokeStyle(lineWidth: 12.4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 0) {
                Text(shown, format: .number).font(.system(size: 28, weight: .bold))
                    .contentTransition(.numericText(value: Double(shown)))
                    .animation(.snappy, value: shown)
                Text(showLeft ? (eaten > goal ? "Cals over" : "Cals left") : "of \(goal.formatted()) Cals")
                    .font(.subheadline).foregroundStyle(theme.secondary)
                if planned > 0 { Text(isAhead ? "planned" : "\(planned.formatted()) planned").font(.caption).foregroundStyle(theme.secondary) }
                if burned > 0 { Text("+\(burned) moved").font(.caption).foregroundStyle(theme.secondary) }
            }
            .frame(width: 126, height: 96)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.snappy) { showLeft.toggle() } }
            .accessibilityElement(children: .combine)
            .accessibilityHint("Switches between eaten and left")
            ForEach(Array(recent.enumerated()), id: \.element.id) { index, entry in
                let angle = Self.spots[index] * .pi / 180
                Button { food = entry } label: {
                    Icon(entry.icon, size: 42).floating(index).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(Press())
                .transition(.scale(scale: 0.2).combined(with: .opacity))
                .accessibilityLabel("\(entry.name), \(entry.calories) calories")
                .offset(x: cos(angle) * 113, y: sin(angle) * 113)
            }
        }
        .frame(width: size, height: size)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .animation(.spring(duration: 0.6, bounce: 0.5), value: recent.map(\.id))
        .onAppear { withAnimation(.spring(duration: 1, bounce: 0.2).delay(0.1)) { filled = share } }
        .onChange(of: share) { _, new in withAnimation(.spring(duration: 0.9, bounce: 0.25)) { filled = new } }
    }

    private var macros: some View {
        let eaten = isAhead ? store.data.planned(on: day) : store.data.eaten(on: day)
        return HStack(spacing: 20) {
            macro("Protein", Int(eaten.protein.rounded()), store.settings.proteinGoal, theme.macros[0])
            macro("Carbs", Int(eaten.carbs.rounded()), store.settings.carbsGoal, theme.macros[1])
            macro("Fat", Int(eaten.fat.rounded()), store.settings.fatGoal, theme.macros[2])
        }
    }

    private func macro(_ name: String, _ value: Int, _ goal: Int, _ color: Color) -> some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(.footnote).foregroundStyle(theme.secondary)
                Spacer(minLength: 2)
                Text("\(value) g").font(.subheadline.weight(.medium))
            }
            ProgressLine(value: Double(value) / Double(max(1, goal)), color: color)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(value) of \(goal) grams")
    }

    // MARK: Medicine. The pill says what it is, the check logs it.

    @ViewBuilder private var medicine: some View {
        let doses = store.doses
        if !doses.isEmpty {
            // Rows of three, centred like the design.
            let starts = Array(stride(from: 0, to: doses.count, by: 3))
            VStack(spacing: 16) {
                ForEach(starts, id: \.self) { start in
                    HStack(spacing: 40) {
                        ForEach(doses[start..<min(start + 3, doses.count)]) { dose in pill(dose) }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
        }
    }

    private func pill(_ dose: DayRow) -> some View {
        PillDose(done: dose.isDone, time: Day.time(dose.minutes ?? 0), isShown: isShown(dose)) {
            shown = dose
        } log: {
            store.toggle(dose)
        } edit: {
            changing = medicine(of: dose)
        } delete: {
            deleting = medicine(of: dose)
        } details: {
            details(dose)
        }
    }

    private func medicine(of dose: DayRow) -> Medicine? {
        guard case .medicine(let id) = dose.source else { return nil }
        return store.data.medicines.first { $0.id == id }
    }

    private func isShown(_ dose: DayRow) -> Binding<Bool> {
        Binding(get: { shown?.id == dose.id }, set: { if !$0 { shown = nil } })
    }

    private func details(_ dose: DayRow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(dose.title).font(.headline)
            if !dose.note.isEmpty { Text(dose.note).font(.footnote) }
            Text(dose.doneAt.map { "Taken at " + $0.formatted(date: .omitted, time: .shortened) }
                 ?? "Due at " + Day.time(dose.minutes ?? 0))
                .font(.footnote)
                .foregroundStyle(theme.secondary)
        }
        .foregroundStyle(theme.ink)
        .padding(16)
        .presentationCompactAdaptation(.popover)
    }

    // MARK: Water

    private var water: some View {
        let count = Water.drops, size = store.dropSize(on: day)
        return HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                Button { tapCup(i, of: count) } label: {
                    // Several at once fill one after the other.
                    VStack(spacing: 4) {
                        Drop(full: i < store.cups(on: day), delay: Double(max(0, i - cupsBefore)) * 0.07, wave: goalHits, place: i)
                        // Adds up from left to right, so the last full drop says how much you've had.
                        Text(Water.text(Double(i + 1) * size)).font(.system(size: 10, weight: .medium))
                            .foregroundStyle(i < store.cups(on: day) ? theme.ink : theme.secondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .contentShape(Rectangle())
                }
                .buttonStyle(Press(scale: 0.8))
                .accessibilityLabel("Cup \(i + 1), \(i < store.cups(on: day) ? "full" : "empty")")
                .accessibilityValue(Water.text(Double(i + 1) * size))
            }
        }
    }

    private func tapCup(_ i: Int, of count: Int) {
        cupsBefore = store.cups(on: day)
        store.tapCup(i, on: day)
        guard store.cups(on: day) > cupsBefore else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }
        if store.cups(on: day) >= count {
            goalHits += 1
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
    }
}

/// The pill says which medicine it is, the check under it logs it.
struct PillDose<Details: View>: View {
    @Environment(\.theme) private var theme
    var done: Bool
    var time: String
    @Binding var isShown: Bool
    var show: () -> Void
    var log: () -> Void
    var edit: () -> Void
    var delete: () -> Void
    @ViewBuilder var details: Details
    @State private var takes = 0

    var body: some View {
        VStack(spacing: 0) {
            Button(action: show) {
                Icon("pill", size: 42).hop(takes, height: 10, tilt: 16).frame(width: 60, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(Press())
            .accessibilityLabel("Medicine at \(time)")
            .accessibilityHint("Shows which medicine it is")
            .contextMenu {
                Button("Edit dose and times", action: edit)
                Button("Delete", role: .destructive, action: delete)
            }
            .popover(isPresented: $isShown) { details }
            Button {
                if !done { takes += 1 }
                log()
                UIImpactFeedbackGenerator(style: done ? .light : .medium).impactOccurred()
            } label: {
                ZStack {
                    CheckShape()
                        .stroke(theme.notTaken, style: StrokeStyle(lineWidth: 4.2, lineCap: .round, lineJoin: .round))
                    CheckShape().trim(from: 0, to: done ? 1 : 0)
                        .stroke(theme.taken, style: StrokeStyle(lineWidth: 4.2, lineCap: .round, lineJoin: .round))
                        .opacity(done ? 1 : 0)
                        .animation(.spring(duration: 0.45, bounce: 0.2).delay(done ? 0.08 : 0), value: done)
                }
                .frame(width: 20, height: 17)
                .hop(takes, height: 4)
                .background { Burst(trigger: takes, color: theme.taken, radius: 32, dots: 10) }
                .frame(width: 60, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(Press())
            .accessibilityLabel(done ? "Taken" : "Not taken yet")
            .accessibilityHint("Logs it as taken")
        }
    }
}

struct Drop: View {
    @Environment(\.theme) private var theme
    var full: Bool
    var delay: Double = 0
    /// Goes up when the day's goal is reached, and every drop hops in a row.
    var wave = 0
    var place = 0
    @State private var fills = 0
    var body: some View {
        ZStack {
            DropShape().fill(theme.water)
                .mask(alignment: .bottom) { Rectangle().frame(height: full ? 21.5 : 0) }
            DropShape().stroke(theme.water, style: StrokeStyle(lineWidth: 1.7, lineJoin: .round))
        }
        .frame(width: 17, height: 21.5)
        .animation(.spring(duration: 0.5, bounce: 0.1).delay(full ? delay : 0), value: full)
        .hop(fills, height: 7, delay: delay)
        .hop(wave, height: 12, delay: 0.45 + Double(place) * 0.06)
        .background { Burst(trigger: fills, color: theme.water, radius: 24, dots: 7) }
        .onChange(of: full) { _, now in if now { fills += 1 } }
    }
}

/// The same drop as the Akar icon, as a shape so it can be filled.
struct DropShape: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: r.minX + (x - 4) / 16 * r.width, y: r.minY + (y - 2) / 20 * r.height)
        }
        var path = Path()
        path.move(to: p(12, 22))
        path.addCurve(to: p(4, 14), control1: p(7.58, 22), control2: p(4, 18.42))
        path.addCurve(to: p(9.09, 5.13), control1: p(4, 10.5), control2: p(6.71, 7.7))
        path.addLine(to: p(12, 2))
        path.addLine(to: p(14.91, 5.13))
        path.addCurve(to: p(20, 14), control1: p(17.29, 7.7), control2: p(20, 10.5))
        path.addCurve(to: p(12, 22), control1: p(20, 18.42), control2: p(16.42, 22))
        path.closeSubpath()
        return path
    }
}
