import SwiftUI

/// Picks an icon from what a food is called, unless you chose one yourself.
enum FoodIcons {
    /// Your own choices, kept up to date by the store.
    @MainActor static var custom: [String: String] = [:]

    /// The first line that fits wins, so whole dishes come before what's in them.
    private static let rules: [(String, [String])] = [
        ("bowl", ["stir fry"]), ("icecream", ["blizzard", "mcflurry", "ice cream"]), ("chocolate", ["coffee crisp"]),
        ("cookie", ["chocolate chip cookie", "cookie", "oreo", "biscuit", "cracker", "arrowroot"]),
        ("milk", ["chocolate milk", "almond milk", "oat milk", "soy milk", "coconut milk", "lactose free milk"]),
        ("icecream", ["ice cream", "gelato", "popsicle", "blizzard", "mcflurry", "sundae", "sorbet", "drumstick cone", "frozen yogurt"]),
        ("shake", ["milkshake", "shake", "smoothie", "frappe", "frappuccino", "slush", "slushie", "iced capp", "whey", "protein powder"]),
        ("coffee", ["coffee", "latte", "cappuccino", "espresso", "mocha", "americano", "macchiato", "double double"]),
        ("tea", ["tea", "chai", "matcha", "kombucha"]),
        ("can", ["pepsi", "coke", "cola", "sprite", "fanta", "dr pepper", "mountain dew", "7up", "ginger ale", "root beer", "cream soda", "soda",
                 "red bull", "redbull", "monster energy", "celsius", "energy drink", "rockstar", "bubly", "canada dry", "crush", "soft drink", "mtn dew"]),
        ("pizza", ["pizza", "calzone", "garlic finger"]),
        ("soup", ["soup", "stew", "chowder", "chili", "broth", "curry"]),
        ("noodles", ["noodle", "ramen", "spaghetti", "pasta", "macaroni", "lasagna", "fettuccine", "linguine", "penne", "kraft dinner", "pho", "chow mein", "udon", "ravioli", "alfredo"]),
        ("sushi", ["sushi", "maki", "nigiri", "california roll"]),
        ("salad", ["salad", "coleslaw", "slaw"]),
        ("taco", ["taco", "burrito", "quesadilla", "fajita", "wrap", "enchilada", "shawarma"]),
        ("hotdog", ["hot dog", "hotdog", "wiener", "sausage", "bratwurst", "corn dog"]),
        ("burger", ["burger", "hamburger", "cheeseburger", "whopper", "big mac", "mcdouble", "quarter pounder", "junior chicken", "mcchicken", "big mary"]),
        ("fries", ["french fry", "fry", "poutine", "hash brown", "potato wedge", "tater", "onion ring"]),
        ("sandwich", ["sandwich", "sub", "panini", "blt", "grilled cheese"]),
        ("donut", ["donut", "doughnut", "timbit", "fritter", "cruller", "bagel"]),
        ("cake", ["cake", "cheesecake", "cupcake", "muffin", "brownie", "pie", "tart", "pop tart", "loaf cake"]),
        ("croissant", ["croissant", "pastry", "danish", "cinnamon roll", "strudel"]),
        ("popcorn", ["popcorn"]),
        ("chips", ["potato chip", "tortilla chip", "corn chip", "chip", "crisp", "dorito", "lay", "pringle", "cheeto", "nacho", "pretzel", "ruffle", "tostito"]),
        ("honey", ["peanut butter", "almond butter", "honey", "jam", "marmalade", "nutella", "maple syrup", "syrup", "hazelnut spread"]),
        ("cereal", ["cereal", "cheerio", "oat", "oatmeal", "porridge", "granola", "muesli", "corn flake", "bran flake", "frosted flake", "weetabix", "krispie", "mini wheat", "shreddie", "quinoa"]),
        ("chocolate", ["chocolate", "kitkat", "kit kat", "snicker", "twix", "mars", "reese", "hershey", "cocoa", "protein bar", "aero", "coffee crisp", "bar"]),
        ("candy", ["candy", "gum", "gummy", "skittle", "starburst", "jelly bean", "lollipop", "marshmallow", "caramel", "licorice"]),
        ("yogurt", ["yogurt", "yoghurt", "skyr", "parfait", "pudding", "kefir"]),
        ("rice", ["rice", "risotto", "biryani", "jollof", "couscous"]),
        ("shrimp", ["shrimp", "prawn", "lobster", "crab", "scallop"]),
        ("fish", ["fish", "salmon", "tuna", "cod", "tilapia", "trout", "haddock", "sardine", "halibut", "mackerel"]),
        ("chicken", ["chicken", "turkey", "wing", "drumstick", "nugget", "mcnugget"]),
        ("steak", ["steak", "beef", "veal", "lamb", "brisket", "goat", "meatball"]),
        ("ham", ["ham", "bacon", "pork", "rib", "pepperoni", "salami", "prosciutto"]),
        ("egg", ["egg", "omelette", "omelet"]),
        ("cheese", ["cheese", "cheddar", "mozzarella", "parmesan", "feta", "babybel"]),
        ("bread", ["bread", "toast", "bun", "roll", "pita", "naan", "tortilla", "pancake", "waffle", "baguette", "loaf"]),
        ("beer", ["beer", "lager", "ipa", "cider", "ale"]),
        ("wine", ["wine", "champagne", "prosecco"]),
        ("water", ["water", "juice", "lemonade", "nectar", "fruit punch"]),
        ("bottle", ["gatorade", "powerade", "prime", "vitamin water", "ketchup", "mustard", "mayonnaise", "mayo", "sauce", "dressing", "oil", "vinegar", "salsa"]),
        ("milk", ["milk", "cream", "creamer"]),
        ("watermelon", ["watermelon", "melon", "cantaloupe"]), ("banana", ["banana", "plantain"]), ("grape", ["grape", "raisin"]),
        ("cherry", ["cherry", "berry", "strawberry", "blueberry", "raspberry", "blackberry", "cranberry"]),
        ("orange", ["orange", "lemon", "lime", "grapefruit", "mandarin", "clementine", "tangerine"]), ("avocado", ["avocado", "guacamole"]),
        ("carrot", ["carrot"]), ("broccoli", ["broccoli", "cauliflower", "kale", "spinach", "vegetable", "lettuce", "bean sprout"]), ("corn", ["corn"]),
        ("nut", ["nut", "almond", "peanut", "cashew", "walnut", "pistachio", "pecan", "trail mix"]),
        ("apple", ["apple", "pear", "peach", "mango", "plum", "pineapple", "fruit"])
    ]
    private static let split = rules.map { ($0.0, $0.1.map(FoodList.words)) }

    /// Everything you can choose from.
    static let all: [String] = {
        var seen = Set<String>()
        return (["bowl", "burger", "chips", "apple", "soda"] + rules.map(\.0)).filter { seen.insert($0).inserted }
    }()

    static func guess(_ name: String, kind: FoodKind, source: FoodItem.Source?) -> String {
        let words = Set(FoodList.words(name))
        if let hit = split.first(where: { $0.1.contains { !$0.isEmpty && words.isSuperset(of: $0) } })?.0 {
            // Pop from a fast food place comes in a cup.
            return hit == "can" && source == .menu ? "soda" : hit
        }
        return kind == .drink && source == .openFoodFacts ? "bottle" : kind.icon
    }
}

@MainActor extension FoodItem {
    var icon: String { FoodIcons.custom[id] ?? FoodIcons.guess(name, kind: kind, source: source) }
}

@MainActor extension FoodEntry {
    /// The same food keeps its icon everywhere. Meals and older entries go by name.
    var iconKey: String { food?.id ?? "name-" + name.lowercased() }
    var icon: String {
        FoodIcons.custom[iconKey] ?? FoodIcons.guess(name, kind: kind, source: food?.source)
    }
}

/// What the icon chooser is open for.
struct IconChoice: Identifiable { var id: String; var name: String; var now: String }

struct IconPicker: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    var choice: IconChoice

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Icon for \(choice.name)") { Color.clear }
            ScrollView {
                VStack(spacing: 18) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
                        ForEach(FoodIcons.all, id: \.self) { icon in
                            let on = icon == choice.now
                            Button { pick(icon) } label: {
                                Icon(icon, size: 34).foregroundStyle(on ? theme.onHighlight : theme.ink)
                                    .frame(maxWidth: .infinity, minHeight: 58)
                                    .background(on ? theme.highlight : theme.surface, in: RoundedRectangle(cornerRadius: 16))
                                    .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(theme.outline, lineWidth: outlineWidth) }
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(Press()).accessibilityLabel(icon.capitalized + " icon").accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    if store.data.foodIcons[choice.id] != nil {
                        Button("Let Trackr pick") { pick(nil) }.buttonStyle(FlatButton(quiet: true, height: 44))
                    }
                }
                .padding(20)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }

    private func pick(_ icon: String?) {
        store.data.foodIcons[choice.id] = icon
        dismiss()
    }
}
