import SwiftUI

struct NutritionView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepCounter
    @Environment(\.theme) private var theme
    @State private var food: FoodEntry? = nil
    @State private var filled = 0.0
    @State private var waterShown = 0.0
    @State private var watering = false
    @State private var medicating = false
    @State private var picking: Meal? = nil
    /// A planned food being replaced with what you really had.
    @State private var swapping: FoodEntry? = nil
    @State private var icon: IconChoice? = nil
    @State private var saving: SavedMeal? = nil
    @State private var stats = false
    @State private var goals = false
    @State private var weighing = false
    @State private var choosingDay = false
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
            bottles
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
        .sheet(isPresented: $medicating) { MedicationSheet().styled(store) }
        .sheet(isPresented: $watering, onDismiss: fillBottle) { WaterSheet(day: day).styled(store) }
        .onAppear(perform: fillBottle)
        .onChange(of: store.data.water(on: day)) { fillBottle() }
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

    // MARK: Medication and water. Each bottle opens its page.

    @ViewBuilder private var bottles: some View {
        let medicine = store.settings.showMedicine && isToday, water = store.settings.showWater && !isAhead
        if medicine || water {
            HStack(alignment: .top, spacing: 12) {
                if medicine {
                    let doses = store.doses, taken = doses.filter(\.isDone).count
                    bottle("Medication", doses.isEmpty ? "Add yours" : taken == doses.count ? "All taken" : "\(taken) of \(doses.count) taken") { medicating = true } picture: {
                        PillBottle()
                    }
                }
                if water {
                    let goal = Double(max(1, store.settings.waterTarget))
                    bottle("Water", Water.progress(waterShown, of: goal)) { watering = true } picture: { WaterBottle(level: waterShown / goal) }
                        .overlay(alignment: .bottom) {
                            Text("Log water").font(.subheadline.weight(.semibold)).foregroundStyle(theme.onAction)
                                .padding(.horizontal, 18).frame(height: 36)
                                .background(theme.action, in: Capsule())
                                .overlay { Capsule().strokeBorder(theme.actionOutline, lineWidth: outlineWidth) }
                                .offset(y: 46).allowsHitTesting(false).accessibilityHidden(true)
                        }
                        .padding(.bottom, 46)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func bottle<P: View>(_ title: String, _ detail: String, open: @escaping () -> Void, @ViewBuilder picture: () -> P) -> some View {
        Button(action: open) {
            VStack(spacing: 10) {
                Text(title).font(.headline)
                picture()
                Text(detail).font(.subheadline).foregroundStyle(theme.secondary).contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(Press(scale: 0.95))
        .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(detail).accessibilityAddTraits(.isButton)
    }

    /// Waits for the water page to close, so you see the bottle fill.
    private func fillBottle() {
        guard !watering else { return }
        withAnimation(.snappy) { waterShown = store.data.water(on: day) }
    }
}
