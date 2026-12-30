import AVFoundation
import SwiftUI
import VisionKit

/// Close button, title and an optional button on the right.
struct SheetHeader<Trailing: View>: View {
    @Environment(\.dismiss) private var dismiss
    var title: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack {
            Button { dismiss() } label: { Icon("close", size: 20).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel("Close")
            Spacer()
            Text(title).font(.headline)
            Spacer()
            trailing.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 14).padding(.top, 14)
    }
}

/// A row of choices where one is lit.
struct Choices<T: Hashable>: View {
    @Environment(\.theme) private var theme
    var options: [(T, String)]
    @Binding var value: T
    var body: some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.0) { option, title in
                let on = option == value
                Button { withAnimation(.snappy) { value = option } } label: {
                    Text(title).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundStyle(on ? theme.onHighlight : theme.ink)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(on ? theme.highlight : theme.surface, in: Capsule())
                        .overlay { Capsule().strokeBorder(on && theme.isDark ? theme.highlight : theme.outline, lineWidth: outlineWidth) }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

struct MealChoices: View {
    @Binding var meal: Meal
    var body: some View { Choices(options: Meal.allCases.map { ($0, $0.label) }, value: $meal) }
}

struct SearchBox: View {
    @Environment(\.theme) private var theme
    var prompt: String
    @Binding var text: String
    var submit: () -> Void = {}
    var body: some View {
        HStack(spacing: 12) {
            Icon("search", size: 22)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(theme.secondary))
                .submitLabel(.search).autocorrectionDisabled().onSubmit(submit)
            if !text.isEmpty {
                Button { text = "" } label: { Icon("close", size: 16).frame(width: 36, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 18).padding(.trailing, text.isEmpty ? 18 : 6)
        .frame(height: 46)
        .background(theme.surface, in: Capsule())
        .overlay { Capsule().strokeBorder(theme.outline, lineWidth: outlineWidth) }
    }
}

// MARK: Finding food

struct FoodPicker: View {
    private enum Tab: Hashable { case recent, saved, meals, fastFood }
    private enum Tool: Identifiable { case scan, describe, quick, build, newMeal; var id: Self { self } }

    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    var title = "Log food"
    var day: String
    @State var meal: Meal
    /// When set, the food goes here instead of the diary.
    var onAdd: ((FoodEntry) -> Void)?
    /// Stays open so several foods can go in one after the other.
    var several = false

    @State private var query = ""
    @State private var found: [FoodItem] = []
    @State private var online: [FoodItem] = []
    /// Searches from this visit, so going back a letter doesn't ask again.
    @State private var known: [String: [FoodItem]] = [:]
    @State private var searching = false
    @State private var note: String?
    @State private var tab = Tab.recent
    @State private var tool: Tool?
    @State private var chosen: FoodItem?
    @State private var editingMeal: SavedMeal?
    @State private var menu: FastFood.Chain?
    @State private var dishes: [FastFood.Dish] = []
    @State private var added: [String] = []
    /// The Plan side: the same foods, but for a day you pick, and not counted until you tick them.
    @State private var planning = false
    @State private var planDay = ""
    @State private var showPlan = false
    @State private var editing: FoodEntry?
    @State private var repeating: FoodPlan?

    /// The day a food goes on. Only the plan can hold food for later days.
    private var target: String { planning ? planDay : min(day, store.today) }

    var body: some View {
        VStack(spacing: 0) {
            if onAdd == nil { sides } else { SheetHeader(title: title) { Color.clear } }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if planning { days }
                    if onAdd == nil { MealChoices(meal: $meal) }
                    if planning { plan; repeats }
                    SearchBox(prompt: "Search foods", text: $query)
                    if query.trimmingCharacters(in: .whitespaces).isEmpty { home } else { results }
                }
                .padding(20)
                .padding(.bottom, added.isEmpty ? 0 : 70)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if !added.isEmpty {
                Button("Done, \(added.count) \(planning ? "planned" : "added")") { dismiss() }
                    .buttonStyle(FlatButton()).padding(20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35, bounce: 0.2), value: added.count)
        .onAppear {
            guard planDay.isEmpty else { return }
            planning = onAdd == nil && day > store.today
            planDay = planning ? day : Day.add(1, to: store.today)
        }
        .sheet(item: $editing) { entry in EntrySheet(entry: entry).styled(store) }
        .sheet(item: $repeating) { RepeatSheet(plan: $0).styled(store) }
        .task(id: query) {
            online = []; note = nil; searching = false
            let text = query
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            let (list, menus) = await Task.detached {
                let menus = FastFood.search(text, limit: 60)
                // Only guess when nothing has all the words, or "big mac" finds mackerel.
                return (menus.isEmpty ? FoodList.shared.searchLoosely(text) : FoodList.shared.search(text), menus)
            }.value
            guard !Task.isCancelled else { return }
            found = list
            dishes = menus
            allDishes = false
            // Brands come from the internet, so they wait until you stop typing.
            guard text.trimmingCharacters(in: .whitespaces).count >= 3 else { return }
            if known[text] == nil { try? await Task.sleep(for: .milliseconds(450)) }
            guard !Task.isCancelled else { return }
            await searchOnline()
        }
        .sheet(item: $chosen) { food in
            PortionSheet(food: food, meal: meal, day: target, onSave: add).styled(store)
        }
        .sheet(item: $menu) { chain in
            MenuSheet(chain: chain, meal: meal, day: target, single: onAdd != nil && !several, onSave: add).styled(store)
        }
        .sheet(item: $editingMeal) { saved in MealEditor(meal: saved).styled(store) }
        .sheet(item: $tool) { tool in
            Group {
                switch tool {
                case .scan: BarcodeSheet(meal: meal, day: target, onSave: add)
                case .describe: DescribeSheet(meal: meal, day: target, onSave: add, oneMeal: onAdd == nil)
                case .quick: FoodSheet(entry: FoodEntry(day: target, meal: meal), onSave: add)
                case .build: MealBuilder(entry: FoodEntry(name: "", items: [], meal: meal, day: target), onSave: add)
                case .newMeal: MealEditor(meal: SavedMeal())
                }
            }
            .styled(store)
        }
    }

    private func add(_ entry: FoodEntry) {
        let entry = store.opened(entry)
        if let onAdd {
            onAdd(entry)
            if several { added.append(entry.name) } else { dismiss() }
        } else {
            if planning { store.plan(entry) } else { store.log(entry) }
            added.append(entry.name)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
    }

    // MARK: Planning ahead

    private var sides: some View {
        HStack(spacing: 0) {
            Button { dismiss() } label: { Icon("close", size: 20).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel("Close")
            Spacer(minLength: 0)
            HStack(spacing: 24) { side("Log food", false); side("Plan", true) }
            Spacer(minLength: 0)
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 14).padding(.top, 14)
    }

    private func side(_ name: String, _ value: Bool) -> some View {
        let on = planning == value
        return Button {
            guard !on else { return }
            withAnimation(.snappy) { planning = value; added = [] }
        } label: {
            Text(name).font(.headline).foregroundStyle(on ? theme.ink : theme.secondary)
                .frame(minHeight: 44)
                .overlay(alignment: .bottom) {
                    Capsule().fill(theme.ink).frame(height: 2.5).scaleEffect(x: on ? 1 : 0.01).opacity(on ? 1 : 0).padding(.bottom, 5)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Two weeks to pick from, starting today.
    private var days: some View {
        let first = min(store.today, planDay.isEmpty ? store.today : planDay)
        var keys = (0..<14).map { Day.add($0, to: first) }
        if !keys.contains(planDay) { keys.append(planDay) }
        return ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(keys, id: \.self) { key in dayButton(key) }
                }
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
            .onAppear { reader.scrollTo(planDay, anchor: .center) }
        }
    }

    private func dayButton(_ key: String) -> some View {
        let on = key == planDay, date = Day.date(fromKey: key) ?? store.now
        let title = key == store.today ? "Today" : key == Day.add(1, to: store.today) ? "Tomorrow" : date.formatted(.dateTime.weekday(.abbreviated).day())
        return Button { withAnimation(.snappy) { planDay = key; added = [] } } label: {
            HStack(spacing: 6) {
                Text(title).font(.subheadline.weight(.medium))
                // A dot on days that already have something planned.
                if !store.planned(on: key).isEmpty { Circle().fill(on ? theme.onHighlight : theme.ink).frame(width: 5, height: 5) }
            }
            .foregroundStyle(on ? theme.onHighlight : theme.ink)
            .padding(.horizontal, 14).frame(minHeight: 36)
            .background(on ? theme.highlight : theme.surface, in: Capsule())
            .overlay { Capsule().strokeBorder(on && theme.isDark ? theme.highlight : theme.outline, lineWidth: outlineWidth) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).id(key)
        .accessibilityLabel(Day.name(key, today: store.today))
        .accessibilityIdentifier(key == store.today ? "plan-today" : "plan-\(key)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Plans that repeat for weeks, and a way to start one from the chosen day.
    @ViewBuilder private var repeats: some View {
        let own = store.planned(on: planDay).filter { $0.planID == nil }
        VStack(spacing: 0) {
            ForEach(store.data.foodPlans.filter { $0.end >= store.today }) { plan in
                Button { repeating = plan } label: {
                    HStack(spacing: 14) {
                        Icon("repeat", size: 22).foregroundStyle(theme.listIcon)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(plan.second == nil ? "Repeating week" : "Two weeks taking turns").font(.headline)
                            Text("Until \(Day.short(plan.end))").font(.footnote).foregroundStyle(theme.secondary)
                        }
                        Spacer(minLength: 0)
                        Icon("right", size: 18).foregroundStyle(theme.secondary)
                    }
                    .frame(minHeight: 50).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Line()
            }
            Button {
                repeating = FoodPlan(start: planDay, first: own.map { FoodPlan.Item(entry: $0) })
            } label: { Label { Text(own.isEmpty ? "Plan for several weeks" : "Repeat this plan") } icon: { Icon("repeat", size: 18) } }
                .buttonStyle(FlatButton(quiet: true, height: 44)).padding(.top, 8)
        }
    }

    /// What the chosen day has so far, folded away so searching stays close.
    @ViewBuilder private var plan: some View {
        let entries = Meal.allCases.flatMap { slot in store.planned(on: planDay).filter { $0.slot == slot } }
        if !entries.isEmpty {
            let total = Int(store.data.planned(on: planDay).kcal.rounded())
            VStack(spacing: 0) {
                Button { withAnimation(.snappy) { showPlan.toggle() } } label: {
                    HStack {
                        Text("\(entries.count) planned").font(.headline)
                        Spacer()
                        Text("\(total.formatted()) of \(store.settings.calorieGoal.formatted()) Cals").font(.subheadline).foregroundStyle(theme.secondary)
                            .contentTransition(.numericText(value: Double(total)))
                        Icon("down", size: 16).rotationEffect(.degrees(showPlan ? 180 : 0))
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint(showPlan ? "Hides the foods" : "Shows the foods")
                if showPlan {
                    ForEach(entries) { entry in
                        Line()
                        HStack(spacing: 14) {
                            Button { editing = entry } label: {
                                HStack(spacing: 14) {
                                    Icon(entry.icon, size: 24).foregroundStyle(theme.listIcon)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(entry.name).font(.headline).lineLimit(1)
                                        Text("\(entry.slot.label), \(entry.calories) Cals").font(.footnote).foregroundStyle(theme.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Button { withAnimation { store.removeFood(entry.id) } } label: {
                                Icon("close", size: 16).frame(width: 44, height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityLabel("Remove \(entry.name) from the plan")
                        }
                        .frame(minHeight: 48)
                    }
                }
            }
        }
    }

    // MARK: Before searching

    private var home: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                toolButton("barcode", "Scan", .scan)
                toolButton("sparkles", "Describe", .describe)
                toolButton("edit", "Quick add", .quick)
                if onAdd == nil { toolButton("bowl", "Build meal", .build) }
            }
            Choices(options: [(Tab.recent, "Recent"), (.saved, "Saved"), (.meals, "Meals"), (.fastFood, "Fast food")], value: $tab)
            switch tab {
            case .recent:
                let recent = store.recentFoods
                if recent.isEmpty { empty("Foods you log show up here, so the next time is one tap.") }
                list(recent) { entry in
                    line(entry.name, entry.food?.brand, entry.amountText, entry.calories, entry.icon) { reopen(entry) } quick: { again(entry) }
                }
            case .saved:
                if store.data.savedFoods.isEmpty { empty("Tap the star on a food to keep it here.") }
                list(store.data.savedFoods) { food in row(food) }
            case .meals:
                Button { tool = .newMeal } label: { Tile(icon: "plus", title: "New meal or recipe") }.buttonStyle(Press(scale: 0.97))
                if store.data.savedMeals.isEmpty { empty("Group foods you eat together, or build a recipe and log it by the serving.") }
                list(store.data.savedMeals) { saved in
                    line(saved.name, saved.items.count == 1 ? "1 food" : "\(saved.items.count) foods", "1 serving",
                         Int(saved.perServing.kcal.rounded()), saved.food.icon) { chosen = saved.food } quick: {
                        add(FoodEntry(saved.food, portion: saved.food.usual, meal: meal, day: target))
                    }
                    .contextMenu { Button("Edit") { editingMeal = saved } }
                }
            case .fastFood:
                list(FastFood.shared.chains) { chain in
                    Button { menu = chain } label: {
                        HStack(spacing: 14) {
                            Icon("burger", size: 26).foregroundStyle(theme.listIcon)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(chain.name).font(.headline)
                                Text("\(chain.dishes.count) items").font(.footnote).foregroundStyle(theme.secondary)
                            }
                            Spacer(minLength: 0)
                            Icon("right", size: 18).foregroundStyle(theme.secondary)
                        }
                        .frame(minHeight: 52).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func toolButton(_ icon: String, _ title: String, _ value: Tool) -> some View {
        Button { tool = value } label: {
            VStack(spacing: 8) {
                Icon(icon, size: 26)
                Text(title).font(.footnote.weight(.medium))
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(theme.isDark ? theme.card : theme.surface, in: RoundedRectangle(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(theme.isDark ? theme.card : theme.outline, lineWidth: outlineWidth) }
            .contentShape(Rectangle())
        }
        .buttonStyle(Press(scale: 0.95))
    }

    private func empty(_ text: String) -> some View { Text(text).foregroundStyle(theme.secondary).padding(.vertical, 8) }

    // MARK: Results

    private var results: some View {
        VStack(alignment: .leading, spacing: 24) {
            if !own.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(title: "Yours")
                    list(own) { row($0) }
                }
            }
            if !dishes.isEmpty && !dishesLast { fastFood }
            if !foods.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(title: "Foods")
                    list(foods) { row($0) }
                }
            }
            if !dishes.isEmpty && dishesLast { fastFood }
            if searching {
                HStack(spacing: 10) { ProgressView(); Text("Looking for brands").foregroundStyle(theme.secondary) }
                    .frame(maxWidth: .infinity, minHeight: 44)
            } else if let note {
                VStack(alignment: .leading, spacing: 8) {
                    Text(note).foregroundStyle(theme.secondary)
                    Button("Look for brands again") { Task { await searchOnline() } }.buttonStyle(FlatButton(quiet: true, height: 44))
                }
            }
            Button("Add it by hand") { tool = .quick }.buttonStyle(FlatButton(quiet: true, height: 44))
        }
    }

    @State private var allDishes = false

    /// Plain foods like "egg" list first. "Big Mac" lists the menus first.
    private var dishesLast: Bool { found.first?.isCommon == true && !FastFood.shared.names(FoodList.words(query)) }

    private var fastFood: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: "Fast food")
            list(allDishes ? dishes : Array(dishes.prefix(4))) { dish in
                DishRow(dish: dish) { chosen = dish.usual } add: { add(FoodEntry($0, portion: $0.usual, meal: meal, day: target)) }
            }
            if dishes.count > 4 && !allDishes {
                Button("Show \(dishes.count - 4) more") { withAnimation { allDishes = true } }
                    .buttonStyle(FlatButton(quiet: true, height: 44)).padding(.top, 8)
            }
        }
    }

    private var own: [FoodItem] {
        let wanted = FoodList.words(query)
        return (store.data.savedMeals.map(\.food) + store.data.savedFoods)
            .filter { FoodList.score(wanted, FoodList.words($0.name + " " + ($0.brand ?? "")), common: true) != nil }
    }

    /// The built-in list and the brands together, best match first.
    private var foods: [FoodItem] {
        guard !online.isEmpty else { return found }
        let wanted = FoodList.words(query)
        func rank(_ food: FoodItem, _ i: Int, brand: Bool) -> Double {
            let words = FoodList.words(brand ? food.name + " " + (food.brand ?? "") : food.name)
            // Ones without all the words stay in the order they came, after the rest.
            guard let score = FoodList.score(wanted, words, common: brand || food.isCommon == true) else { return (brand ? 100 : 200) + Double(i) }
            return score + (brand ? 3 : 0)
        }
        let all = found.enumerated().map { ($0.element, rank($0.element, $0.offset, brand: false)) }
            + online.enumerated().map { ($0.element, rank($0.element, $0.offset, brand: true)) }
        return all.sorted { $0.1 < $1.1 }.map(\.0)
    }

    private func searchOnline() async {
        let text = query
        if let list = known[text] { online = list; return }
        searching = true
        note = nil
        do {
            let list = try await OpenFoodFacts.search(text.trimmingCharacters(in: .whitespaces))
            guard text == query, !Task.isCancelled else { return }
            known[text] = list
            withAnimation(.easeOut(duration: 0.2)) { online = list }
        } catch {
            guard text == query, !Task.isCancelled else { return }
            note = "Brands need the internet. Check your connection and try again."
        }
        searching = false
    }

    // MARK: Rows

    private func list<T: Identifiable, Row: View>(_ items: [T], @ViewBuilder row: @escaping (T) -> Row) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(items) { item in
                row(item)
                if item.id != items.last?.id { Line() }
            }
        }
    }

    private func row(_ food: FoodItem) -> some View {
        let kcal = Int((food.per100.kcal * food.usual.grams / 100).rounded())
        return line(food.name, food.brand, food.usual.label, kcal, food.icon) { chosen = food } quick: {
            add(FoodEntry(food, portion: food.usual, meal: meal, day: target))
        }
    }

    private func line(_ name: String, _ detail: String?, _ amount: String?, _ kcal: Int, _ icon: String,
                      open: @escaping () -> Void, quick: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            Button(action: open) {
                HStack(spacing: 14) {
                    Icon(icon, size: 26).foregroundStyle(theme.listIcon)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                        Text(([detail, amount].compactMap { $0 } + ["\(kcal) Cals"]).joined(separator: ", "))
                            .font(.footnote).foregroundStyle(theme.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(action: quick) {
                Icon("plus", size: 18).foregroundStyle(theme.onAction).frame(width: 34, height: 34)
                    .background(theme.action, in: Circle())
                    .overlay { Circle().strokeBorder(theme.actionOutline, lineWidth: outlineWidth) }
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(Press()).accessibilityLabel("Add \(name)")
        }
        .frame(minHeight: 52)
    }

    private func reopen(_ entry: FoodEntry) {
        if let food = entry.food { chosen = food } else { again(entry) }
    }

    private func again(_ entry: FoodEntry) {
        var copy = entry
        copy.id = UUID(); copy.day = target; copy.meal = meal
        add(copy)
    }
}

/// Opens the right editor for a food that's logged or planned.
struct EntrySheet: View {
    var entry: FoodEntry
    var body: some View {
        if entry.items != nil { MealBuilder(entry: entry) }
        else if let item = entry.food { PortionSheet(food: item, meal: entry.slot, day: entry.day, old: entry) }
        else { FoodSheet(entry: entry) }
    }
}

// MARK: How much

struct PortionSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    var food: FoodItem
    @State var meal: Meal
    var day: String
    /// The entry being changed, if it's already in the diary.
    var old: FoodEntry?
    var onSave: ((FoodEntry) -> Void)?
    var addTitle = "Add"
    @State private var amount = 1.0
    @State private var portion = Portion.gram
    @State private var ready = false
    @State private var choosing: IconChoice?
    /// Another size of the same menu item.
    @State private var resized: FoodItem?

    private var item: FoodItem { resized ?? food }
    private var sizes: [FoodItem] { FastFood.shared.sizes(of: food) }
    private var now: Nutrients { item.per100 * (portion.grams * amount / 100) }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: old == nil ? "Add food" : "Edit food") {
                Button { store.toggleSaved(item); UIImpactFeedbackGenerator(style: .light).impactOccurred() } label: {
                    Icon(store.isSaved(item) ? "star-on" : "star", size: 24).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(Press()).accessibilityLabel(store.isSaved(item) ? "Remove from saved" : "Save this food")
            }
            .sheet(item: $choosing) { IconPicker(choice: $0).styled(store) }
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 16) {
                        Button { choosing = IconChoice(id: item.id, name: food.name, now: item.icon) } label: {
                            Icon(item.icon, size: 48).padding(4)
                                .overlay(alignment: .bottomTrailing) {
                                    Icon("edit", size: 15).padding(4).background(theme.background, in: Circle()).offset(x: 5, y: 4)
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(Press()).accessibilityLabel("Change the icon")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(food.name).font(.title2.bold())
                            if let brand = food.brand { Text(brand).foregroundStyle(theme.secondary) }
                        }
                    }
                    VStack(spacing: 12) {
                        if max(sizes.count, food.choices.count) > 1 { Menu {
                            if sizes.count > 1 {
                                ForEach(sizes) { size in Button("\(size.usual.label), \(Int(size.per100.kcal.rounded())) Cals") { resized = size; portion = size.usual } }
                            } else {
                                ForEach(food.choices, id: \.self) { choice in Button(title(choice)) { pick(choice) } }
                            }
                        } label: {
                            HStack {
                                Text(title(portion)).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                                Spacer(minLength: 4)
                                Icon("down", size: 16)
                            }
                            .foregroundStyle(theme.ink)
                            .padding(.horizontal, 18)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(theme.surface, in: RoundedRectangle(cornerRadius: 18))
                            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(theme.outline, lineWidth: outlineWidth) }
                        }
                        .accessibilityLabel(sizes.count > 1 ? "Size, \(title(portion))" : "Portion, \(title(portion))") }
                        AmountRow(amount: $amount, weighed: portion.isWeight)
                    }
                    if onSave == nil || old != nil { MealChoices(meal: $meal) }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Int(now.kcal.rounded()), format: .number).font(.system(size: 34, weight: .bold))
                            .contentTransition(.numericText(value: now.kcal))
                        Text("Cals").font(.title3).foregroundStyle(theme.secondary)
                    }
                    .animation(.snappy, value: now)
                    NutrientLines(n: now)
                    Button(old == nil ? addTitle : "Save") { save() }.buttonStyle(FlatButton()).accessibilityIdentifier("save-food")
                        .disabled(amount <= 0).opacity(amount > 0 ? 1 : 0.4)
                    if let old {
                        Button("Delete", role: .destructive) {
                            store.removeFood(old.id)
                            dismiss()
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    if let source = FastFood.shared.source(of: food), food.source == .menu {
                        Text(source).font(.footnote).foregroundStyle(theme.secondary)
                    } else if food.source != .mine {
                        Text(food.source == .usda ? "From the USDA food database." : "From Open Food Facts, where anyone can add products. Check it against the label.")
                            .font(.footnote).foregroundStyle(theme.secondary)
                    }
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(theme.background.ignoresSafeArea())
        .onAppear {
            guard !ready else { return }
            ready = true
            portion = old?.portion ?? food.usual
            amount = old?.amount ?? 1
        }
    }

    private func title(_ p: Portion) -> String {
        if p == .gram { return "grams" }
        if p == .ounce { return "ounces" }
        return p.label
    }

    /// Switching to grams starts from the amount you already had.
    private func pick(_ new: Portion) {
        let grams = portion.grams * amount
        if new == .gram { amount = grams.rounded() }
        else if new == .ounce { amount = (grams / new.grams * 10).rounded() / 10 }
        else if portion == .gram || portion == .ounce { amount = 1 }
        portion = new
    }

    private func save() {
        var entry = FoodEntry(item, portion: portion, amount: amount, meal: meal, day: old?.day ?? day)
        if let old { entry.id = old.id }
        if let onSave, old == nil { onSave(entry) } else { store.log(entry) }
        dismiss()
    }
}

/// How many: a number to type, one more or less, and the fractions recipes use.
struct AmountRow: View {
    @Environment(\.theme) private var theme
    @Binding var amount: Double
    /// Grams and ounces go up in bigger steps and don't need thirds.
    var weighed = false

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                step("minus", "Less") { amount = max(0, amount - (weighed ? 10 : 1)) }
                NumberField(value: $amount, fractions: !weighed)
                    .multilineTextAlignment(.center).font(.title2.bold())
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 18))
                    .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(theme.outline, lineWidth: outlineWidth) }
                    .accessibilityLabel("Amount")
                step("plus", "More") { amount += weighed ? 10 : 1 }
            }
            if !weighed {
                HStack(spacing: 8) {
                    ForEach(Amount.parts, id: \.text) { part in
                        let on = abs(amount - amount.rounded(.down) - part.value) < 0.006
                        Button { set(on ? 0 : part.value) } label: {
                            Text(part.text).font(.title3.weight(.medium))
                                .foregroundStyle(on ? theme.onHighlight : theme.ink)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(on ? theme.highlight : theme.surface, in: Capsule())
                                .overlay { Capsule().strokeBorder(on && theme.isDark ? theme.highlight : theme.outline, lineWidth: outlineWidth) }
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("And \(part.text)").accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
    }

    private func set(_ part: Double) {
        closeKeyboard()
        withAnimation(.snappy) { amount = amount.rounded(.down) + part }
    }

    private func step(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button { closeKeyboard(); withAnimation(.snappy, action); UIImpactFeedbackGenerator(style: .light).impactOccurred() } label: {
            Icon(icon, size: 22).frame(width: 56, height: 56)
                .background(theme.surface, in: Circle())
                .overlay { Circle().strokeBorder(theme.outline, lineWidth: outlineWidth) }
                .contentShape(Circle())
        }
        .buttonStyle(Press()).accessibilityLabel(label)
    }

    private func closeKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

struct NutrientLines: View {
    @Environment(\.theme) private var theme
    var n: Nutrients
    var body: some View {
        VStack(spacing: 0) {
            line("Protein", n.protein, "g"); Line()
            line("Carbs", n.carbs, "g"); Line()
            line("Fat", n.fat, "g")
            if let v = n.fiber { Line(); line("Fibre", v, "g", quiet: true) }
            if let v = n.sugar { Line(); line("Sugar", v, "g", quiet: true) }
            if let v = n.satFat { Line(); line("Saturated fat", v, "g", quiet: true) }
            if let v = n.sodium { Line(); line("Sodium", v, "mg", quiet: true) }
        }
    }
    private func line(_ name: String, _ value: Double, _ unit: String, quiet: Bool = false) -> some View {
        HStack {
            Text(name).font(quiet ? .body : .headline)
            Spacer()
            Text("\(value.formatted(.number.precision(.fractionLength(0...(unit == "mg" ? 0 : 1))))) \(unit)").font(quiet ? .body : .headline)
        }
        .foregroundStyle(quiet ? theme.secondary : theme.ink)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Barcode

struct BarcodeSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    var meal: Meal
    var day: String
    var onSave: (FoodEntry) -> Void
    @State private var code = ""
    @State private var looking = false
    @State private var note: String?
    @State private var food: FoodItem?
    @State private var byHand = false
    @State private var camera = false
    @State private var asked = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Scan a barcode") { Color.clear }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if camera {
                        Scanner(paused: looking || food != nil) { found in look(found) }
                            .frame(height: 320)
                            .clipShape(RoundedRectangle(cornerRadius: 28))
                            .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(theme.outline, lineWidth: outlineWidth) }
                    } else if asked {
                        Text("The camera isn't available. Allow it for Trackr in your iPhone's Settings, or type the number under the barcode.")
                            .foregroundStyle(theme.secondary)
                    }
                    if looking { ProgressView().frame(maxWidth: .infinity) }
                    if let note {
                        Text(note)
                        Button("Add it by hand") { byHand = true }.buttonStyle(FlatButton(quiet: true, height: 44))
                    }
                    Field(title: "Or type the number", prompt: "3017620422003", text: $code).keyboardType(.numberPad)
                    Button("Look it up") { look(code) }.buttonStyle(FlatButton(height: 46))
                        .disabled(code.count < 6 || looking).opacity(code.count < 6 ? 0.4 : 1)
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(theme.background.ignoresSafeArea())
        .task {
            // The first time, this is what makes iOS ask for the camera.
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            camera = allowed && DataScannerViewController.isSupported && DataScannerViewController.isAvailable
            asked = true
        }
        .sheet(item: $food) { item in
            PortionSheet(food: item, meal: meal, day: day) { entry in onSave(entry); dismiss() }.styled(store)
        }
        .sheet(isPresented: $byHand) {
            FoodSheet(entry: FoodEntry(day: day, meal: meal)) { entry in onSave(entry); dismiss() }.styled(store)
        }
    }

    private func look(_ barcode: String) {
        guard !looking, food == nil else { return }
        // Something you've logged before opens without the internet.
        let digits = barcode.filter(\.isNumber)
        if let known = store.ownFoods.first(where: { $0.id == "off-" + digits }) { food = known; return }
        looking = true
        note = nil
        Task {
            do {
                food = try await OpenFoodFacts.product(digits)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } catch OpenFoodFacts.Problem.notFound {
                note = "\(digits) isn't in Open Food Facts yet, or has no nutrition info."
            } catch {
                note = "Couldn't reach Open Food Facts. Check your connection and try again."
            }
            looking = false
        }
    }
}

private struct Scanner: UIViewControllerRepresentable {
    var paused: Bool
    var found: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])], isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }
    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.parent = self
        if paused { scanner.stopScanning() } else if !scanner.isScanning { try? scanner.startScanning() }
    }
    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) { scanner.stopScanning() }
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var parent: Scanner
        init(parent: Scanner) { self.parent = parent }
        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let code) in items { if let text = code.payloadStringValue { return parent.found(text) } }
        }
    }
}

// MARK: Describe

struct DescribeSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    var meal: Meal
    var day: String
    var onSave: (FoodEntry) -> Void
    /// Offers to keep the foods together.
    var oneMeal = true
    @State private var text = ""
    @State private var parts: [MealReader.Part] = []
    @State private var reading = false
    @State private var changing: MealReader.Part?
    @FocusState private var typing: Bool

    private var ready: [FoodEntry] {
        parts.compactMap { part in part.food.map { FoodEntry($0, portion: part.portion, amount: part.amount, meal: meal, day: day) } }
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Describe your meal") { Color.clear }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    TextField("What you ate", text: $text, prompt: Text("e.g. 2 eggs, 2 slices of toast with butter and a coffee").foregroundStyle(theme.secondary), axis: .vertical)
                        .lineLimit(3...6).font(.title3).focused($typing)
                        .padding(18)
                        .background(theme.surface, in: RoundedRectangle(cornerRadius: 24))
                        .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(theme.outline, lineWidth: outlineWidth) }
                    if parts.isEmpty {
                        Text("Type it, or tap the mic on the keyboard and say it.").font(.footnote).foregroundStyle(theme.secondary)
                    }
                    Button(reading ? "Reading..." : "Find the foods") { read() }
                        .buttonStyle(FlatButton(quiet: !parts.isEmpty, height: 46))
                        .disabled(text.isEmpty || reading).opacity(text.isEmpty ? 0.4 : 1)
                    if !parts.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(parts) { part in
                                line(part)
                                Line()
                            }
                        }
                        let total = ready.reduce(0) { $0 + $1.calories }
                        Text("Portions are a best guess. Tap one to change it.").font(.footnote).foregroundStyle(theme.secondary)
                        Button("Add all, \(total) Cals") {
                            ready.forEach(onSave)
                            dismiss()
                        }
                        .buttonStyle(FlatButton()).disabled(ready.isEmpty).opacity(ready.isEmpty ? 0.4 : 1)
                        if ready.count > 1 && oneMeal {
                            Button("Add as one meal") {
                                onSave(FoodEntry(items: ready, meal: meal, day: day))
                                dismiss()
                            }
                            .buttonStyle(FlatButton(quiet: true))
                        }
                    }
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(theme.background.ignoresSafeArea())
        .onAppear { typing = true }
        .sheet(item: $changing) { part in
            Group {
                if let food = part.food {
                    ChangePart(part: part, food: food) { replace(part, $0) }
                } else {
                    FoodPicker(title: "Find \(part.text)", day: day, meal: meal) { replace(part, $0) }
                }
            }
            .styled(store)
        }
    }

    private func read() {
        typing = false
        reading = true
        Task {
            parts = await MealReader.read(text, mine: store.ownFoods)
            reading = false
        }
    }

    private func replace(_ part: MealReader.Part, _ entry: FoodEntry) {
        guard let i = parts.firstIndex(where: { $0.id == part.id }) else { return }
        parts[i].food = entry.food ?? FoodItem(id: "mine-" + entry.id.uuidString, name: entry.name, kind: entry.kind, per100: entry.nutrients,
                                              portions: [Portion(label: "1 serving", grams: 100)], source: .mine)
        parts[i].portion = entry.portion ?? Portion(label: "1 serving", grams: 100)
        parts[i].amount = entry.amount ?? 1
    }

    private func line(_ part: MealReader.Part) -> some View {
        HStack(spacing: 14) {
            Button { changing = part } label: {
                HStack(spacing: 14) {
                    Icon(part.food?.icon ?? "search", size: 26).foregroundStyle(theme.listIcon)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(part.food?.name ?? part.text).font(.headline).multilineTextAlignment(.leading)
                        Text(part.food.map { "\(part.portion.text(part.amount)), \(Int(($0.per100.kcal * part.portion.grams * part.amount / 100).rounded())) Cals" }
                             ?? "No match. Tap to search.")
                            .font(.footnote).foregroundStyle(theme.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { parts.removeAll { $0.id == part.id } } label: { Icon("close", size: 16).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel("Remove \(part.food?.name ?? part.text)")
        }
        .frame(minHeight: 52)
    }
}

/// Changes the amount, or swaps the food for another one.
private struct ChangePart: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    var part: MealReader.Part
    var food: FoodItem
    var done: (FoodEntry) -> Void
    @State private var searching = false

    var body: some View {
        VStack(spacing: 0) {
            PortionSheet(food: food, meal: .snacks, day: "", start: (part.portion, part.amount)) { entry in done(entry) }
            Button("Choose a different food") { searching = true }.buttonStyle(FlatButton(quiet: true, height: 44)).padding(20)
        }
        .background(store.theme.background.ignoresSafeArea())
        .sheet(isPresented: $searching) {
            FoodPicker(title: "Choose a food", day: "", meal: .snacks) { entry in done(entry); dismiss() }.styled(store)
        }
    }
}

extension PortionSheet {
    init(food: FoodItem, meal: Meal, day: String, start: (Portion, Double), addTitle: String = "Add", onSave: @escaping (FoodEntry) -> Void) {
        self.init(food: food, meal: meal, day: day, old: nil, onSave: onSave, addTitle: addTitle)
        _portion = State(initialValue: start.0)
        _amount = State(initialValue: start.1)
        _ready = State(initialValue: true)
    }
}

// MARK: A meal with several foods

/// One diary line made of as many foods as you like, each with its own amount.
struct MealBuilder: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State var entry: FoodEntry
    var onSave: ((FoodEntry) -> Void)?
    @State private var name = ""
    @State private var items: [FoodEntry] = []
    @State private var ready = false
    @State private var adding = false
    @State private var changing: FoodEntry?
    @State private var keep = false

    private var exists: Bool { store.isLogged(entry.id) }
    private var total: Nutrients { items.reduce(Nutrients()) { $0 + $1.nutrients } }

    var body: some View {
        SheetFrame(title: exists ? "Edit meal" : "Build a meal",
                   saveLabel: items.isEmpty ? "Add meal" : "\(exists ? "Save" : "Add meal"), \(Int(total.kcal.rounded()).formatted()) Cals",
                   canSave: !items.isEmpty, save: save,
                   delete: exists ? { store.removeFood(entry.id) } : nil) {
            Field(title: "Name (optional)", prompt: items.isEmpty ? "Egg white sandwich" : FoodEntry.name(for: items), text: $name)
            VStack(alignment: .leading, spacing: 4) {
                SectionTitle(title: "Foods", detail: items.isEmpty ? nil : "\(items.count)")
                ForEach(items) { item in
                    HStack(spacing: 14) {
                        Button { changing = item } label: {
                            HStack(spacing: 14) {
                                Icon(item.icon, size: 24).foregroundStyle(theme.listIcon)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.name).font(.headline).multilineTextAlignment(.leading)
                                    Text([item.detail, "\(item.calories) Cals"].compactMap { $0 }.joined(separator: ", "))
                                        .font(.footnote).foregroundStyle(theme.secondary).multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityHint("Changes the amount")
                        Button { withAnimation { items.removeAll { $0.id == item.id } } } label: {
                            Icon("close", size: 16).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel("Remove \(item.name)")
                    }
                    .frame(minHeight: 50)
                    Line()
                }
                Button { adding = true } label: { Label { Text("Add food") } icon: { Icon("plus", size: 18) } }
                    .buttonStyle(FlatButton(quiet: true, height: 44)).padding(.top, 8)
            }
            if !items.isEmpty { NutrientLines(n: total) }
            MealChoices(meal: Binding(get: { entry.slot }, set: { entry.meal = $0 }))
            if exists && items.count > 1 {
                Button("Split into separate foods") { save(); store.split(id: entry.id); dismiss() }.buttonStyle(FlatButton(quiet: true, height: 44))
            }
            if !exists { Toggle("Keep in my meals", isOn: $keep).font(.headline) }
        }
        .onAppear {
            guard !ready else { return }
            ready = true
            items = entry.items ?? []
            name = entry.name == FoodEntry.name(for: items) ? "" : entry.name
        }
        .sheet(isPresented: $adding) {
            FoodPicker(title: "Add to meal", day: entry.day, meal: entry.slot, onAdd: { items += $0.items ?? [$0] }, several: true).styled(store)
        }
        .sheet(item: $changing) { item in
            Group {
                if let food = item.food {
                    PortionSheet(food: food, meal: entry.slot, day: entry.day, start: (item.portion ?? food.usual, item.amount ?? 1), addTitle: "Done") { replace(item, $0) }
                } else {
                    FoodSheet(entry: item) { replace(item, $0) }
                }
            }
            .styled(store)
        }
    }

    private func replace(_ old: FoodEntry, _ new: FoodEntry) {
        guard let i = items.firstIndex(where: { $0.id == old.id }) else { return }
        var new = new
        new.id = old.id
        items[i] = new
    }

    private func save() {
        let made = FoodEntry(id: entry.id, name: name.trimmingCharacters(in: .whitespaces), items: items, meal: entry.slot, day: entry.day)
        if keep { store.data.savedMeals.insert(SavedMeal(name: made.name, items: items), at: 0) }
        if let onSave, !exists { onSave(made) } else { store.log(made) }
    }
}

// MARK: Saved meals and recipes

struct MealEditor: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State var meal: SavedMeal
    @State private var adding = false

    private var exists: Bool { store.data.savedMeals.contains { $0.id == meal.id } }

    var body: some View {
        SheetFrame(title: exists ? "Edit meal" : "New meal", saveLabel: "Save meal",
                   canSave: !meal.name.trimmingCharacters(in: .whitespaces).isEmpty && !meal.items.isEmpty,
                   save: save, delete: exists ? { store.data.savedMeals.removeAll { $0.id == meal.id } } : nil) {
            Field(title: "Name", prompt: "Overnight oats", text: $meal.name)
            VStack(alignment: .leading, spacing: 4) {
                SectionTitle(title: "Foods", detail: meal.items.isEmpty ? nil : "\(Int(meal.items.reduce(0) { $0 + $1.nutrients.kcal }.rounded())) Cals")
                ForEach(meal.items) { item in
                    HStack(spacing: 14) {
                        Icon(item.icon, size: 24).foregroundStyle(theme.listIcon)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name).font(.headline)
                            Text([item.detail, "\(item.calories) Cals"].compactMap { $0 }.joined(separator: ", "))
                                .font(.footnote).foregroundStyle(theme.secondary)
                        }
                        Spacer(minLength: 0)
                        Button { meal.items.removeAll { $0.id == item.id } } label: {
                            Icon("close", size: 16).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel("Remove \(item.name)")
                    }
                    .frame(minHeight: 50)
                    Line()
                }
                Button { adding = true } label: { Label { Text("Add food") } icon: { Icon("plus", size: 18) } }
                    .buttonStyle(FlatButton(quiet: true, height: 44)).padding(.top, 8)
            }
            VStack(alignment: .leading, spacing: 6) {
                Stepper(value: $meal.servings, in: 1...24, step: 1) {
                    Text("Makes \(meal.servings.formatted()) \(meal.servings == 1 ? "serving" : "servings")").font(.headline)
                }
                Text("\(Int(meal.perServing.kcal.rounded())) Cals and \(Int(meal.perServing.protein.rounded())) g protein each")
                    .font(.footnote).foregroundStyle(theme.secondary)
            }
        }
        .sheet(isPresented: $adding) {
            FoodPicker(title: "Add to meal", day: store.today, meal: .snacks, onAdd: { meal.items += $0.items ?? [$0] }, several: true).styled(store)
        }
    }

    private func save() {
        meal.name = meal.name.trimmingCharacters(in: .whitespaces)
        if let i = store.data.savedMeals.firstIndex(where: { $0.id == meal.id }) { store.data.savedMeals[i] = meal }
        else { store.data.savedMeals.insert(meal, at: 0) }
    }
}
