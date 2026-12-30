import Foundation
import FoundationModels

/// The food list that ships with the app: USDA data, public domain, works offline.
final class FoodList: @unchecked Sendable {
    static let shared = FoodList()

    private struct Row { var item: FoodItem; var words: [String]; var name: String; var common: Bool }
    private lazy var rows: [Row] = Self.load()
    private let lock = NSLock()

    private static func load() -> [Row] {
        guard let url = Bundle.main.url(forResource: "foods", withExtension: "json"), let raw = try? Data(contentsOf: url),
              let list = try? JSONSerialization.jsonObject(with: raw) as? [[Any]] else { return [] }
        let kinds: [FoodKind] = [.meal, .snack, .fruit, .drink, .fastFood]
        return list.compactMap { r in
            guard r.count == 13, let id = r[0] as? Int, let name = r[1] as? String else { return nil }
            func n(_ i: Int) -> Double { (r[i] as? NSNumber)?.doubleValue ?? 0 }
            func maybe(_ i: Int) -> Double? { n(i) < 0 ? nil : n(i) }
            let portions = (r[12] as? [[Any]] ?? []).compactMap { p -> Portion? in
                guard p.count == 2, let label = p[0] as? String, let grams = (p[1] as? NSNumber)?.doubleValue else { return nil }
                return Portion(label: label, grams: grams)
            }
            let common = n(2) == 1
            let item = FoodItem(id: "usda-\(id)", name: name, kind: kinds[min(4, max(0, Int(n(3))))],
                                per100: Nutrients(kcal: n(4), protein: n(5), carbs: n(6), fat: n(7), fiber: maybe(8), sugar: maybe(9),
                                                  satFat: maybe(10), sodium: maybe(11)),
                                portions: portions, source: id < 0 ? .openFoodFacts : .usda, isCommon: common)
            return Row(item: item, words: Self.words(name), name: name.lowercased(), common: common)
        }
    }

    /// Lowercase words with plurals trimmed, so "eggs" finds "egg".
    static func words(_ text: String) -> [String] {
        text.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .split { !$0.isLetter && !$0.isNumber && $0 != "%" }
            .map { word in
                var w = String(word)
                if w.count > 4, w.hasSuffix("ies") { w = String(w.dropLast(3)) + "y" }
                else if w.count > 4, w.hasSuffix("oes") { w.removeLast(2) }
                else if w.count > 3, w.hasSuffix("s"), !w.hasSuffix("ss") { w.removeLast() }
                return w
            }
    }

    /// Lower is better, nil is no match. Whole words beat beginnings of words, everyday foods beat the rest.
    static func score(_ wanted: [String], _ words: [String], common: Bool) -> Double? {
        var score = common ? 0.0 : 30
        for w in wanted {
            if let i = words.firstIndex(of: w) { score += Double(min(i, 6)) * 2 }
            else if let i = words.firstIndex(where: { $0.hasPrefix(w) }) { score += 8 + Double(min(i, 6)) * 2 }
            else { return nil }
        }
        return score + Double(words.count) * 1.5
    }

    func search(_ text: String, limit: Int = 40) -> [FoodItem] {
        let wanted = Self.words(text)
        guard !wanted.isEmpty else { return [] }
        lock.lock(); defer { lock.unlock() }
        return rows.compactMap { row in Self.score(wanted, row.words, common: row.common).map { (row.item, $0) } }
            .sorted { $0.1 < $1.1 }.prefix(limit).map(\.0)
    }

    /// Drops words from the front, usually a brand, until something fits.
    func searchLoosely(_ text: String) -> [FoodItem] {
        let all = search(text)
        guard all.isEmpty else { return all }
        var words = text.split(separator: " ").dropFirst(), next: [FoodItem] = []
        while !words.isEmpty {
            // An everyday food is a safer guess than a long name that happens to have the same words.
            let found = search(words.joined(separator: " "))
            if found.first?.isCommon == true { return found }
            if next.isEmpty { next = found }
            words = words.dropFirst()
        }
        return next
    }
}

/// Packaged foods and barcodes, from openfoodfacts.org. Needs the internet.
enum OpenFoodFacts {
    enum Problem: Error { case offline, notFound }
    private static let fields = "code,product_name,brands,nutriments,serving_size,serving_quantity,categories_tags"

    private static func get(_ url: URL?) async throws -> [String: Any] {
        guard let url else { throw Problem.notFound }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue("Trackr/0.6 (iOS; personal app; github.com/Hanson-A)", forHTTPHeaderField: "User-Agent")
        let answer: (Data, URLResponse)
        do { answer = try await URLSession.shared.data(for: request) } catch { throw Problem.offline }
        if (answer.1 as? HTTPURLResponse)?.statusCode == 404 { throw Problem.notFound }
        guard (answer.1 as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: answer.0) as? [String: Any] else { throw Problem.offline }
        return json
    }

    static func product(_ barcode: String) async throws -> FoodItem {
        let digits = barcode.filter(\.isNumber)
        guard digits.count >= 6 else { throw Problem.notFound }
        let json = try await get(URL(string: "https://world.openfoodfacts.org/api/v2/product/\(digits).json?fields=\(fields)"))
        guard let product = json["product"] as? [String: Any], let item = food(product, code: digits) else { throw Problem.notFound }
        return item
    }

    static func search(_ text: String) async throws -> [FoodItem] {
        var parts = URLComponents(string: "https://search.openfoodfacts.org/search")
        parts?.queryItems = [URLQueryItem(name: "q", value: text), URLQueryItem(name: "page_size", value: "25"),
                             URLQueryItem(name: "fields", value: fields)]
        var hits = (try? await get(parts?.url))?["hits"] as? [[String: Any]] ?? []
        if hits.count < 3 {
            // The site's older search finds some that the new one misses.
            var older = URLComponents(string: "https://world.openfoodfacts.org/cgi/search.pl")
            older?.queryItems = [URLQueryItem(name: "search_terms", value: text), URLQueryItem(name: "search_simple", value: "1"),
                                 URLQueryItem(name: "action", value: "process"), URLQueryItem(name: "json", value: "1"),
                                 URLQueryItem(name: "page_size", value: "25"), URLQueryItem(name: "fields", value: fields)]
            do { hits += try await get(older?.url)["products"] as? [[String: Any]] ?? [] } catch { if hits.isEmpty { throw error } }
        }
        var seen = Set<String>()
        return hits.compactMap { food($0, code: $0["code"] as? String ?? UUID().uuidString) }
            .filter { seen.insert("\($0.name)|\($0.brand ?? "")|\(Int($0.per100.kcal))".lowercased()).inserted }
    }

    /// Reads a label's serving, like "1/4 cup (63 g)" or "2 slices (70 g)", so the food can also be counted in cups or slices.
    static func measures(in size: String, grams: Double) -> [Portion] {
        var text = size.lowercased()
        for part in Amount.parts {
            let plain = ["¼": "1/4", "⅓": "1/3", "½": "1/2", "⅔": "2/3", "¾": "3/4"][part.text] ?? ""
            text = text.replacingOccurrences(of: part.text, with: " " + plain)
        }
        let units = [("cup", "cups?|tasses?"), ("tbsp", "tbsps?|tablespoons?|c\\. à soupe"), ("tsp", "tsps?|teaspoons?"),
                     ("slice", "slices?|tranches?"), ("piece", "pieces?|pcs?|morceaux")]
        for (unit, words) in units {
            guard let hit = text.range(of: #"(\d+ +)?\d+([./]\d+)? *(\#(words))\b"#, options: .regularExpression) else { continue }
            let amount = text[hit].split { !"0123456789./".contains($0) }.reduce(0.0) { sum, word in
                let halves = word.split(separator: "/").compactMap { Double($0) }
                return sum + (halves.count == 2 && halves[1] > 0 ? halves[0] / halves[1] : halves.first ?? 0)
            }
            guard amount > 0 else { continue }
            // Labels round a third of a cup to 0.33.
            let exact = Amount.parts.first { abs($0.value - amount) < 0.006 }?.value ?? amount
            return amount == 1 ? [] : [Portion(label: "1 \(unit)", grams: (grams / exact * 10).rounded() / 10)]
        }
        // Drinks and liquid eggs give millilitres. A Canadian cup is 250.
        return text.range(of: #"\d *ml\b"#, options: .regularExpression) != nil ? [Portion(label: "1 cup", grams: 250)] : []
    }

    static func food(_ p: [String: Any], code: String) -> FoodItem? {
        func number(_ any: Any?) -> Double? {
            (any as? NSNumber)?.doubleValue ?? (any as? String).flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
        }
        guard let name = (p["product_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty,
              let n = p["nutriments"] as? [String: Any] else { return nil }
        guard let kcal = number(n["energy-kcal_100g"]) ?? number(n["energy_100g"]).map({ $0 / 4.184 }), kcal >= 0, kcal <= 950 else { return nil }
        let rawBrand = (p["brands"] as? [String])?.first ?? (p["brands"] as? String)?.split(separator: ",").first.map(String.init)
        // Search results write brands as "xx:cristie".
        let brand = rawBrand.map { text -> String in
            guard let colon = text.firstIndex(of: ":"), text.distance(from: text.startIndex, to: colon) == 2 else { return text }
            return text[text.index(after: colon)...].replacingOccurrences(of: "-", with: " ").capitalized
        }
        var portions: [Portion] = []
        if let grams = number(p["serving_quantity"]), grams > 0, grams < 2000 {
            let size = (p["serving_size"] as? String)?.trimmingCharacters(in: .whitespaces) ?? "\(grams.formatted()) g"
            portions.append(Portion(label: size.lowercased().contains("serving") ? size : "1 serving (\(size))", grams: grams))
            portions += measures(in: size, grams: grams)
        }
        portions.append(Portion(label: "100 g", grams: 100))
        let tags = (p["categories_tags"] as? [String] ?? []).joined(separator: " ")
        let kind: FoodKind = tags.contains("beverages") ? .drink : tags.contains("snacks") || tags.contains("desserts") ? .snack : .meal
        return FoodItem(id: "off-" + code, name: name, brand: brand?.trimmingCharacters(in: .whitespaces), kind: kind,
                        per100: Nutrients(kcal: kcal, protein: number(n["proteins_100g"]) ?? 0, carbs: number(n["carbohydrates_100g"]) ?? 0,
                                          fat: number(n["fat_100g"]) ?? 0, fiber: number(n["fiber_100g"]), sugar: number(n["sugars_100g"]),
                                          satFat: number(n["saturated-fat_100g"]), sodium: number(n["sodium_100g"]).map { $0 * 1000 }),
                        portions: portions, source: .openFoodFacts)
    }
}

/// Turns "2 eggs, toast with butter and a coffee" into foods.
enum MealReader {
    struct Part: Identifiable, Equatable {
        var id = UUID()
        var text: String
        var food: FoodItem?
        var portion = Portion.gram
        var amount = 1.0
    }

    @Generable struct Spoken {
        @Guide(description: "Each separate food or drink that was eaten, in order") var foods: [SpokenFood]
    }
    @Generable struct SpokenFood {
        @Guide(description: "Plain food name without the amount, for example boiled egg") var name: String
        @Guide(description: "How many units were eaten. 1 if it isn't said") var quantity: Double
        @Guide(description: "Unit such as g, oz, cup, tbsp, slice, bowl or can. Empty if there is none") var unit: String
    }

    static var usesAppleIntelligence: Bool { SystemLanguageModel.default.availability == .available }

    /// Apple's on-device model splits the sentence when the phone has it. The numbers always come from the food list.
    static func read(_ text: String, mine: [FoodItem]) async -> [Part] {
        if usesAppleIntelligence {
            let session = LanguageModelSession(instructions: "You split a description of a meal into separate foods. Never add foods that aren't mentioned.")
            if let answer = try? await session.respond(to: text, generating: Spoken.self), !answer.content.foods.isEmpty {
                return answer.content.foods.map { part($0.name, quantity: max(0.1, $0.quantity), unit: $0.unit.lowercased(), mine: mine) }
            }
        }
        return split(text).map { piece in
            let (quantity, unit, name) = measure(piece)
            return part(name, quantity: quantity, unit: unit, mine: mine)
        }
    }

    private static let phrases = ["mac and cheese": "macaroni cheese", "macaroni and cheese": "macaroni cheese", "half and half": "half half cream",
                                  "sweet and sour": "sweet sour", "fish and chips": "fish sticks, french fries", "pb&j": "peanut butter, jam, 2 slices white bread",
                                  "pb and j": "peanut butter, jam, 2 slices white bread"]

    static func split(_ text: String) -> [String] {
        var t = " " + text.lowercased() + " "
        for (a, b) in phrases { t = t.replacingOccurrences(of: a, with: b) }
        for word in [" and ", " with ", " plus ", "&", "+", "\n", ";", " then "] { t = t.replacingOccurrences(of: word, with: ",") }
        return t.split(separator: ",").map { piece in
            var p = piece.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".!?")))
            for start in ["i had ", "i ate ", "i drank ", "had ", "ate ", "drank ", "some ", "also "] where p.hasPrefix(start) { p.removeFirst(start.count) }
            return p
        }.filter { !$0.isEmpty }
    }

    private static let numbers: [String: Double] = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7,
                                                    "eight": 8, "nine": 9, "ten": 10, "twelve": 12, "half": 0.5, "couple": 2, "few": 3, "quarter": 0.25]
    private static let units: [String: String] = [
        "g": "g", "gram": "g", "grams": "g", "kg": "kg", "oz": "oz", "ounce": "oz", "ounces": "oz", "lb": "lb", "lbs": "lb", "pound": "lb",
        "ml": "ml", "l": "l", "litre": "l", "liter": "l", "cup": "cup", "cups": "cup", "tbsp": "tbsp", "tablespoon": "tbsp", "tablespoons": "tbsp",
        "tsp": "tsp", "teaspoon": "tsp", "teaspoons": "tsp", "slice": "slice", "slices": "slice", "piece": "piece", "pieces": "piece",
        "bowl": "bowl", "bowls": "bowl", "glass": "glass", "glasses": "glass", "mug": "cup", "can": "can", "cans": "can", "bottle": "bottle",
        "bottles": "bottle", "scoop": "scoop", "scoops": "scoop", "handful": "handful", "handfuls": "handful", "serving": "serving",
        "servings": "serving", "small": "small", "medium": "medium", "large": "large", "bar": "bar", "bars": "bar"]

    static func measure(_ text: String) -> (Double, String, String) {
        // "200g" becomes "200 g"
        let spaced = text.replacingOccurrences(of: #"(\d)([a-z])"#, with: "$1 $2", options: .regularExpression)
        var words = spaced.split(separator: " ").map(String.init)
        var quantity: Double?
        while let word = words.first {
            if let n = number(word) {
                // "half a", "a couple", "1 1/2"
                if let q = quantity { quantity = word.contains("/") ? q + n : q * n } else { quantity = n }
                words.removeFirst()
            } else if word == "of" { words.removeFirst() } else { break }
        }
        var unit = ""
        if words.count > 1, let u = units[words[0]] { unit = u; words.removeFirst() }
        if words.first == "of", words.count > 1 { words.removeFirst() }
        return (quantity ?? 1, unit, words.joined(separator: " "))
    }

    private static func number(_ word: String) -> Double? {
        if let n = Double(word) { return n }
        if let n = numbers[word] { return n }
        let parts = word.split(separator: "/").compactMap { Double($0) }
        return parts.count == 2 && parts[1] > 0 ? parts[0] / parts[1] : nil
    }

    static func part(_ name: String, quantity: Double, unit rawUnit: String, mine: [FoodItem]) -> Part {
        let unit = units[rawUnit] ?? rawUnit
        guard var food = match(name, mine: mine) else { return Part(text: name, amount: quantity) }
        // "a large double double"
        if let sized = FastFood.shared.sizes(of: food).first(where: { $0.usual.label.lowercased() == unit }) { food = sized }
        let (portion, amount) = size(food, quantity, unit)
        return Part(text: name, food: food, portion: portion, amount: amount)
    }

    /// Your own foods first, then the built-in list. Extra words are dropped until something fits.
    static func match(_ name: String, mine: [FoodItem]) -> FoodItem? {
        var words = FoodList.words(name)
        if words == ["coke"] || words == ["pepsi"] || words == ["pop"] { words = ["cola"] }
        while !words.isEmpty {
            let own = mine.compactMap { item in FoodList.score(words, FoodList.words(item.name), common: true).map { (item, $0) } }
            if let best = own.min(by: { $0.1 < $1.1 }) { return best.0 }
            // Plain foods beat menu items, unless you name the place.
            let found = FoodList.shared.search(words.joined(separator: " "), limit: 1).first
            if FastFood.shared.names(words) || found?.isCommon != true, let dish = FastFood.shared.search(words, limit: 1).first { return dish.usual }
            if let found { return found }
            words.removeFirst()
        }
        return nil
    }

    private static func size(_ food: FoodItem, _ quantity: Double, _ unit: String) -> (Portion, Double) {
        func has(_ word: String) -> Portion? { food.portions.first { FoodList.words($0.label).contains(word) } }
        let cup = food.portions.first { $0.label.lowercased().hasPrefix("1 cup") }
        switch unit {
        case "": return (food.usual, quantity)
        case "g", "ml": return (.gram, quantity)
        case "kg", "l": return (.gram, quantity * 1000)
        case "oz": return (.ounce, quantity)
        case "lb": return (.gram, (quantity * 453.6).rounded())
        case "cup", "glass": return cup.map { ($0, quantity) } ?? (.gram, 240 * quantity)
        case "bowl": return cup.map { ($0, quantity * 1.5) } ?? (.gram, 300 * quantity)
        case "tbsp":
            if let p = food.portions.first(where: { $0.label.hasPrefix("1 tbsp") || $0.label.hasPrefix("1 tablespoon") }) { return (p, quantity) }
            return (.gram, 15 * quantity)
        case "tsp":
            if let p = food.portions.first(where: { $0.label.hasPrefix("1 tsp") }) { return (p, quantity) }
            return (.gram, 5 * quantity)
        case "handful": return (.gram, 30 * quantity)
        case "scoop": return (.gram, 32 * quantity)
        default: return (has(unit) ?? food.usual, quantity)
        }
    }
}

extension Day {
    /// "Tue, Jan 5".
    static func short(_ key: String) -> String {
        date(fromKey: key)?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? key
    }

    /// "Today", "Tomorrow", "Yesterday" or "Thursday, Dec 31".
    static func name(_ key: String, today: String) -> String {
        if key == today { return "Today" }
        if key == add(1, to: today) { return "Tomorrow" }
        if key == add(-1, to: today) { return "Yesterday" }
        return date(fromKey: key)?.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()) ?? key
    }
}

extension Store {
    // MARK: Food

    func foods(on day: String) -> [FoodEntry] { data.foods.filter { $0.day == day } }

    func isSaved(_ food: FoodItem) -> Bool { data.savedFoods.contains { $0.id == food.id } }

    func toggleSaved(_ food: FoodItem) {
        if isSaved(food) { data.savedFoods.removeAll { $0.id == food.id } } else { data.savedFoods.insert(food, at: 0) }
    }

    /// A saved meal is logged with its foods inside, so they can still be changed.
    func opened(_ entry: FoodEntry) -> FoodEntry {
        guard let id = entry.food?.id, id.hasPrefix(SavedMeal.prefix), let saved = data.savedMeals.first(where: { $0.food.id == id }),
              saved.servings == 1, !saved.items.isEmpty else { return entry }
        return FoodEntry(id: entry.id, name: saved.name, items: saved.items.map { $0.scaled(entry.amount ?? 1) }, meal: entry.slot, day: entry.day)
    }

    /// Turns separate foods into one meal, or a meal back into its foods.
    func combine(_ entries: [FoodEntry], meal: Meal, day: String) {
        let ids = Set(entries.map(\.id))
        data.foods.removeAll { ids.contains($0.id) }
        data.foods.append(FoodEntry(items: entries.flatMap { $0.items ?? [$0] }, meal: meal, day: day))
    }

    func split(id: UUID) {
        func apart(_ list: inout [FoodEntry]) {
            guard let i = list.firstIndex(where: { $0.id == id }), let items = list[i].items else { return }
            let entry = list[i]
            list.replaceSubrange(i...i, with: items.map { item in
                var new = item
                new.id = UUID(); new.day = entry.day; new.meal = entry.slot; new.fromPlan = nil
                return new
            })
        }
        apart(&data.foods)
        apart(&data.plannedFoods)
    }

    /// Saves a food where it already is. New food for a day that hasn't come yet goes in the plan.
    func log(_ entry: FoodEntry) {
        if let i = data.foods.firstIndex(where: { $0.id == entry.id }) {
            var new = entry
            new.fromPlan = data.foods[i].fromPlan
            data.foods[i] = new
        } else if let i = data.plannedFoods.firstIndex(where: { $0.id == entry.id }) {
            var new = entry
            new.planID = data.plannedFoods[i].planID
            data.plannedFoods[i] = new
        } else if entry.day > today {
            plan(entry)
        } else {
            data.foods.append(entry)
        }
    }

    func isLogged(_ id: UUID) -> Bool { data.foods.contains { $0.id == id } || data.plannedFoods.contains { $0.id == id } }

    func removeFood(_ id: UUID) {
        data.foods.removeAll { $0.id == id }
        data.plannedFoods.removeAll { $0.id == id }
    }

    /// Copies a meal onto another day as new entries.
    func copy(_ entries: [FoodEntry], to day: String, meal: Meal? = nil) {
        for old in entries {
            var new = old
            new.id = UUID()
            new.day = day
            new.fromPlan = nil
            new.planID = nil
            if let meal { new.meal = meal }
            log(new)
        }
    }

    // MARK: Planned food

    func planned(on day: String) -> [FoodEntry] { data.plannedFoods.filter { $0.day == day } }

    func plan(_ entry: FoodEntry) {
        var new = entry
        new.fromPlan = nil
        data.plannedFoods.append(new)
    }

    /// Ate it: from here on it counts like any other food.
    func eat(_ ids: Set<UUID>) {
        let eaten = data.plannedFoods.filter { ids.contains($0.id) }
        data.plannedFoods.removeAll { ids.contains($0.id) }
        data.foods += eaten.map { var new = $0; new.fromPlan = true; return new }
    }

    /// Takes the tick back.
    func uneat(_ id: UUID) {
        guard let i = data.foods.firstIndex(where: { $0.id == id }) else { return }
        plan(data.foods.remove(at: i))
    }

    /// Had something else instead.
    func swap(_ old: FoodEntry, for new: FoodEntry) {
        data.plannedFoods.removeAll { $0.id == old.id }
        var new = new
        new.day = old.day
        new.meal = old.slot
        log(new)
    }

    /// Different foods you've logged, newest first.
    var recentFoods: [FoodEntry] {
        var seen = Set<String>()
        return Array(data.foods.reversed().filter { seen.insert($0.name.lowercased()).inserted }.prefix(25))
    }

    /// Foods of your own that a typed meal can use.
    var ownFoods: [FoodItem] { data.savedMeals.map(\.food) + data.savedFoods + recentFoods.compactMap(\.food) }

    /// A rough estimate: about 0.57 calories per kg per 1,000 steps, and 3.5 METs above rest for lifting.
    func burned(on day: String, steps: Int) -> Int {
        guard settings.addBurned else { return 0 }
        let kg = data.weights.last?.kg ?? 75
        // Your steps already hold the runs. Without steps, the runs count by themselves.
        let ran = data.runs.filter { Day.key($0.start) == day }.reduce(0) { $0 + $1.calories }
        let walked = settings.showSteps ? max(Double(steps) / 1000 * kg * 0.57, Double(ran)) : Double(ran)
        let minutes = data.workouts.filter { Day.key($0.start) == day }.reduce(0) { $0 + $1.lengthInMinutes }
        return Int(((walked + 3.5 * kg * Double(minutes) / 60) / 5).rounded()) * 5
    }

    /// Days in a row with food logged, counting today only once something is in.
    var foodStreak: Int {
        let days = Set(data.foods.map(\.day))
        var day = days.contains(today) ? today : Day.add(-1, to: today)
        var count = 0
        while days.contains(day) { count += 1; day = Day.add(-1, to: day) }
        return count
    }

    func logWeight(_ kg: Double, on day: String, fromHealth: Bool = false) {
        data.weights.removeAll { $0.day == day }
        data.weights.append(WeightEntry(day: day, kg: kg, fromHealth: fromHealth ? true : nil))
        data.weights.sort { $0.day < $1.day }
    }

    func weightText(_ kg: Double) -> String {
        settings.weightInKg ? "\(kg.formatted(.number.precision(.fractionLength(0...1)))) kg"
            : "\((kg * 2.20462).formatted(.number.precision(.fractionLength(0...1)))) lb"
    }
}
