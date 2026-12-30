import SwiftUI

/// Menus of places you eat at, with Canadian numbers from each chain. Works offline.
final class FastFood: @unchecked Sendable {
    struct Chain: Identifiable {
        var id: String
        var name: String
        var source: String
        var dishes: [Dish]
    }

    /// One thing on the menu, in every size it comes in.
    struct Dish: Identifiable {
        var id: String
        var name: String
        var chain: String
        var kind: FoodKind
        var sizes: [FoodItem]
        fileprivate var words: [String]
        fileprivate var chainWords: [String]
        /// Medium when there is one.
        var usual: FoodItem { sizes.first { $0.usual.label == "Medium" } ?? sizes.first { $0.usual.label == "Regular" } ?? sizes[0] }
        var calories: ClosedRange<Int> {
            let all = sizes.map { Int($0.per100.kcal.rounded()) }
            return (all.min() ?? 0)...(all.max() ?? 0)
        }
    }

    static let shared = FastFood()
    let chains: [Chain]
    private let bySize: [String: Dish]

    private static let sources = [
        "mcdonalds": "Canadian menu numbers from December 2026. Burger and chicken calories were checked against McDonald's Canada.",
        "timhortons": "From the Tim Hortons Canada nutrition guide, July 2026.",
        "marybrowns": "From the Mary Brown's nutrition guide, July 2026.",
        "dairyqueen": "From Dairy Queen Canada's website, December 2026.",
        "pizzadelight": "From Pizza Delight's nutrition guide, which dates from 2019.",
        "subway": "From the Subway Canada nutrition guide, April 2026. Subs are as Subway builds them."
    ]
    private static let nicknames = ["mcdonalds": "mcd mcdonald mickey", "timhortons": "tims tim", "marybrowns": "mb mary brown", "dairyqueen": "dq", "pizzadelight": "pd"]

    private init() {
        guard let url = Bundle.main.url(forResource: "fastfood", withExtension: "json"), let raw = try? Data(contentsOf: url),
              let list = try? JSONSerialization.jsonObject(with: raw) as? [[String: Any]] else { chains = []; bySize = [:]; return }
        var lookup: [String: Dish] = [:]
        chains = list.compactMap { c in
            guard let id = c["id"] as? String, let name = c["name"] as? String, let items = c["items"] as? [[String: Any]] else { return nil }
            let chainWords = FoodList.words(name.replacingOccurrences(of: "'", with: "") + " " + (Self.nicknames[id] ?? ""))
            let dishes = items.compactMap { item -> Dish? in
                guard let dish = item["n"] as? String, let rows = item["s"] as? [[Any]] else { return nil }
                let kind: FoodKind = (item["d"] as? Int) == 1 ? .drink : .fastFood
                let sizes = rows.compactMap { r -> FoodItem? in
                    guard r.count == 9, let size = r[0] as? String else { return nil }
                    func n(_ i: Int) -> Double { (r[i] as? NSNumber)?.doubleValue ?? 0 }
                    func maybe(_ i: Int) -> Double? { n(i) < 0 ? nil : n(i) }
                    return FoodItem(id: "menu-\(id)-\(dish)-\(size)", name: dish, brand: name, kind: kind,
                                    per100: Nutrients(kcal: n(1), protein: n(2), carbs: n(3), fat: n(4), fiber: maybe(5), sugar: maybe(6),
                                                      satFat: maybe(7), sodium: maybe(8)),
                                    portions: [Portion(label: size.isEmpty ? "1 serving" : size, grams: 100)], source: .menu)
                }
                guard !sizes.isEmpty else { return nil }
                let made = Dish(id: "\(id)-\(dish)", name: dish, chain: name, kind: kind, sizes: sizes,
                                words: FoodList.words(dish.replacingOccurrences(of: "'", with: "")), chainWords: chainWords)
                for size in sizes { lookup[size.id] = made }
                return made
            }
            return Chain(id: id, name: name, source: Self.sources[id] ?? "", dishes: dishes)
        }
        bySize = lookup
    }

    /// The other sizes of something you picked.
    func sizes(of food: FoodItem) -> [FoodItem] { food.source == .menu ? bySize[food.id]?.sizes ?? [] : [] }
    func source(of food: FoodItem) -> String? { chains.first { $0.name == food.brand }?.source }

    func search(_ wanted: [String], in chain: Chain? = nil, limit: Int = 40) -> [Dish] {
        guard !wanted.isEmpty else { return [] }
        // Words that only name the place still have to leave something to look for.
        return (chain.map { [$0] } ?? chains).flatMap(\.dishes).compactMap { dish -> (Dish, Double)? in
            let food = wanted.filter { !dish.chainWords.contains($0) }
            if food.isEmpty { return chain == nil && wanted.joined().count < 3 ? nil : (dish, 200) }
            if food == dish.words { return (dish, -50) }
            return FoodList.score(food, dish.words, common: true).map { (dish, $0) }
        }
        .sorted { $0.1 < $1.1 }.prefix(limit).map(\.0)
    }

    /// True when the words name one of the places.
    func names(_ words: [String]) -> Bool { chains.contains { $0.dishes.first?.chainWords.contains { words.contains($0) } ?? false } }

    static func search(_ text: String, in chain: Chain? = nil, limit: Int = 40) -> [Dish] {
        shared.search(FoodList.words(text.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")), in: chain, limit: limit)
    }
}

/// One menu item. The + adds it straight away, or asks for the size first.
struct DishRow: View {
    @Environment(\.theme) private var theme
    var dish: FastFood.Dish
    var showsChain = true
    var open: () -> Void
    var add: (FoodItem) -> Void

    private var detail: String {
        let range = dish.calories
        let cals = range.lowerBound == range.upperBound ? "\(range.lowerBound) Cals" : "\(range.lowerBound) to \(range.upperBound) Cals"
        return showsChain ? "\(dish.chain), \(cals)" : cals
    }

    var body: some View {
        HStack(spacing: 14) {
            Button(action: open) {
                HStack(spacing: 14) {
                    Icon(dish.usual.icon, size: 26).foregroundStyle(theme.listIcon)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(dish.name).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                        Text(detail).font(.footnote).foregroundStyle(theme.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if dish.sizes.count == 1 {
                Button { add(dish.sizes[0]) } label: { plus }.buttonStyle(Press()).accessibilityLabel("Add \(dish.name)")
            } else {
                Menu {
                    ForEach(dish.sizes) { size in Button("\(size.usual.label), \(Int(size.per100.kcal.rounded())) Cals") { add(size) } }
                } label: { plus }
                .accessibilityLabel("Add \(dish.name), choose a size")
            }
        }
        .frame(minHeight: 52)
    }

    private var plus: some View {
        Icon("plus", size: 18).foregroundStyle(theme.onAction).frame(width: 34, height: 34)
            .background(theme.action, in: Circle())
            .overlay { Circle().strokeBorder(theme.actionOutline, lineWidth: outlineWidth) }
            .frame(width: 44, height: 44).contentShape(Rectangle())
    }
}

/// A chain's whole menu.
struct MenuSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    var chain: FastFood.Chain
    var meal: Meal
    var day: String
    /// Closes after one food, when it's going somewhere other than the diary.
    var single = false
    var onSave: (FoodEntry) -> Void
    @State private var query = ""
    @State private var drinks = false
    @State private var chosen: FoodItem?
    @State private var added = 0

    private var dishes: [FastFood.Dish] {
        query.trimmingCharacters(in: .whitespaces).isEmpty
            ? chain.dishes.filter { !hasDrinks || ($0.kind == .drink) == drinks } : FastFood.search(query, in: chain, limit: 80)
    }
    private var hasDrinks: Bool { chain.dishes.contains { $0.kind == .drink } }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: chain.name) { Color.clear }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SearchBox(prompt: "Search the menu", text: $query)
                    if hasDrinks && query.isEmpty { Choices(options: [(false, "Food"), (true, "Drinks")], value: $drinks) }
                    if dishes.isEmpty { Text("Nothing on this menu matches.").foregroundStyle(theme.secondary) }
                    LazyVStack(spacing: 0) {
                        ForEach(dishes) { dish in
                            DishRow(dish: dish, showsChain: false) { chosen = dish.usual } add: { save(FoodEntry($0, portion: $0.usual, meal: meal, day: day)) }
                            if dish.id != dishes.last?.id { Line() }
                        }
                    }
                    Text(chain.source).font(.footnote).foregroundStyle(theme.secondary)
                }
                .padding(20)
                .padding(.bottom, added > 0 ? 70 : 0)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if added > 0 {
                Button("Done, \(added) added") { dismiss() }.buttonStyle(FlatButton()).padding(20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35, bounce: 0.2), value: added)
        .sheet(item: $chosen) { food in PortionSheet(food: food, meal: meal, day: day, onSave: save).styled(store) }
    }

    private func save(_ entry: FoodEntry) {
        onSave(entry)
        if single { dismiss() } else { added += 1 }
    }
}
