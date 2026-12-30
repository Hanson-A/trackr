import SwiftUI

/// Repeats a week of food for a number of weeks, or two weeks that take turns.
struct RepeatSheet: View {
    private struct Slot: Identifiable { var meal: Meal; var id: Meal { meal } }

    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State var plan: FoodPlan
    @State private var onSecond = false
    /// Nil is every day.
    @State private var weekday: Int?
    @State private var adding: Slot?
    /// Foods already planned on the first day, which the plan takes over.
    @State private var seeds: Set<UUID> = []
    @State private var ready = false

    private var exists: Bool { store.data.foodPlans.contains { $0.id == plan.id } }
    private var started: Bool { store.data.foodPlans.first { $0.id == plan.id }.map { $0.start <= store.today } == true }
    private var week: [FoodPlan.Item] { onSecond ? plan.second ?? [] : plan.first }
    private var canSave: Bool { !plan.first.isEmpty && plan.second.map { !$0.isEmpty } ?? true }

    var body: some View {
        SheetFrame(title: exists ? "Edit plan" : "Repeat a plan", saveLabel: exists ? "Save plan" : "Plan \(weeks(plan.weeks))", canSave: canSave, save: save,
                   delete: exists ? { store.data.delete(plan: plan.id, today: store.today) } : nil,
                   deleteNote: "Food from this plan you haven't eaten goes too, from today on.") {
            VStack(spacing: 0) {
                Stepper(value: $plan.weeks, in: 1...FoodPlan.longest) {
                    HStack { Text("Repeat for").font(.headline); Spacer(); Text(weeks(plan.weeks)).font(.headline) }
                }
                .frame(minHeight: 48)
                Line()
                if started {
                    HStack { Text("Started").font(.headline); Spacer(); Text(Day.short(plan.start)).font(.headline) }.frame(minHeight: 48)
                } else {
                    DatePicker("Starting", selection: Binding(get: { Day.date(fromKey: plan.start) ?? store.now }, set: { plan.start = Day.key($0) }),
                               in: (Day.date(fromKey: store.today) ?? store.now)...store.now.addingTimeInterval(90 * 86400), displayedComponents: .date)
                        .font(.headline).frame(minHeight: 48)
                }
                Line()
                Toggle("Take turns with a second week", isOn: Binding(get: { plan.second != nil }, set: { on in
                    withAnimation(.snappy) { plan.second = on ? [] : nil; onSecond = on; weekday = nil }
                }))
                .font(.headline).frame(minHeight: 48)
            }
            if plan.second != nil {
                Choices(options: [(false, "Week 1"), (true, "Week 2")], value: $onSecond)
            }
            weekdays
            VStack(alignment: .leading, spacing: 16) { ForEach(Meal.allCases, id: \.self) { slot($0) } }
            Text(note).font(.footnote).foregroundStyle(theme.secondary)
        }
        .onAppear {
            guard !ready else { return }
            ready = true
            if !exists { seeds = Set(store.planned(on: plan.start).filter { $0.planID == nil }.map(\.id)) }
        }
        .sheet(item: $adding) { slot in
            FoodPicker(title: "Add to \(slot.meal.label.lowercased())", day: plan.start, meal: slot.meal, onAdd: { new in
                var entry = new
                entry.meal = slot.meal
                change { $0.append(FoodPlan.Item(weekday: weekday, entry: entry)) }
            }, several: true).styled(store)
        }
    }

    private func weeks(_ n: Int) -> String { n == 1 ? "1 week" : "\(n) weeks" }

    private var note: String {
        var text = plan.second == nil ? "Runs until \(Day.short(plan.end))."
            : "Week 1 starts \(Day.short(plan.start)), week 2 \(Day.short(Day.add(7, to: plan.start))), and they take turns until \(Day.short(plan.end))."
        if plan.second?.isEmpty == true { text = "Add food to week 2 to save. " + text }
        return text + (started ? " Saving starts from tomorrow and resets the days ahead." : " You can still change any single day on Nutrition without changing the plan.")
    }

    private func change(_ edit: (inout [FoodPlan.Item]) -> Void) {
        if onSecond { var list = plan.second ?? []; edit(&list); plan.second = list } else { edit(&plan.first) }
    }

    private var weekdays: some View {
        let first = Calendar.current.firstWeekday
        let days: [Int?] = [nil] + (0..<7).map { (first - 1 + $0) % 7 + 1 }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(days, id: \.self) { day in
                    let on = day == weekday, name = day.map { Calendar.current.shortWeekdaySymbols[$0 - 1] } ?? "Every day"
                    Button { withAnimation(.snappy) { weekday = day } } label: {
                        HStack(spacing: 6) {
                            Text(name).font(.subheadline.weight(.medium))
                            if week.contains(where: { $0.weekday == day }) { Circle().frame(width: 5, height: 5) }
                        }
                        .foregroundStyle(on ? theme.onHighlight : theme.ink)
                        .padding(.horizontal, 14).frame(minHeight: 36)
                        .background(on ? theme.highlight : theme.surface, in: Capsule())
                        .overlay { Capsule().strokeBorder(on && theme.isDark ? theme.highlight : theme.outline, lineWidth: outlineWidth) }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.horizontal, -20)
    }

    private func slot(_ meal: Meal) -> some View {
        // One weekday also shows what every day has, since both end up on it.
        let items = week.filter { $0.entry.slot == meal && ($0.weekday == weekday || $0.weekday == nil) }
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(meal.label).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                if !items.isEmpty { Text("\(items.reduce(0) { $0 + $1.entry.calories }) Cals").font(.subheadline).foregroundStyle(theme.secondary) }
                Button { adding = Slot(meal: meal) } label: { Icon("plus", size: 22).frame(width: 40, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(Press()).padding(.trailing, -8).accessibilityLabel("Add to \(meal.label)")
            }
            ForEach(items) { item in
                HStack(spacing: 14) {
                    Icon(item.entry.icon, size: 24).foregroundStyle(theme.listIcon)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.entry.name).font(.headline).lineLimit(1)
                        Text([weekday != nil && item.weekday == nil ? "Every day" : nil, item.entry.detail, "\(item.entry.calories) Cals"].compactMap { $0 }.joined(separator: ", "))
                            .font(.footnote).foregroundStyle(theme.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Button { withAnimation { change { $0.removeAll { $0.id == item.id } } } } label: {
                        Icon("close", size: 16).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("Remove \(item.entry.name)")
                }
                .frame(minHeight: 48)
                if item.id != items.last?.id { Line() }
            }
            if items.isEmpty { Line() }
        }
    }

    private func save() {
        store.data.plannedFoods.removeAll { seeds.contains($0.id) && $0.day >= plan.start && $0.day <= plan.end }
        store.data.save(plan, today: store.today)
    }
}
