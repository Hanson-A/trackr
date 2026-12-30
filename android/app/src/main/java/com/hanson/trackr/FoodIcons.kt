package com.hanson.trackr

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp

/** Picks an icon from what a food is called, unless you chose one yourself. Same rules as the iPhone app. */
object FoodIcons {
    /** The first line that fits wins, so whole dishes come before what's in them. */
    private val rules = listOf(
        "bowl" to listOf("stir fry"),
        "icecream" to listOf("blizzard", "mcflurry", "ice cream"),
        "chocolate" to listOf("coffee crisp"),
        "cookie" to listOf("chocolate chip cookie", "cookie", "oreo", "biscuit", "cracker", "arrowroot"),
        "milk" to listOf("chocolate milk", "almond milk", "oat milk", "soy milk", "coconut milk", "lactose free milk"),
        "icecream" to listOf("ice cream", "gelato", "popsicle", "blizzard", "mcflurry", "sundae", "sorbet", "drumstick cone", "frozen yogurt"),
        "shake" to listOf("milkshake", "shake", "smoothie", "frappe", "frappuccino", "slush", "slushie", "iced capp", "whey", "protein powder"),
        "coffee" to listOf("coffee", "latte", "cappuccino", "espresso", "mocha", "americano", "macchiato", "double double"),
        "tea" to listOf("tea", "chai", "matcha", "kombucha"),
        "can" to listOf("pepsi", "coke", "cola", "sprite", "fanta", "dr pepper", "mountain dew", "7up", "ginger ale", "root beer", "cream soda", "soda", "red bull", "redbull", "monster energy", "celsius", "energy drink", "rockstar", "bubly", "canada dry", "crush", "soft drink", "mtn dew"),
        "pizza" to listOf("pizza", "calzone", "garlic finger"),
        "soup" to listOf("soup", "stew", "chowder", "chili", "broth", "curry"),
        "noodles" to listOf("noodle", "ramen", "spaghetti", "pasta", "macaroni", "lasagna", "fettuccine", "linguine", "penne", "kraft dinner", "pho", "chow mein", "udon", "ravioli", "alfredo"),
        "sushi" to listOf("sushi", "maki", "nigiri", "california roll"),
        "salad" to listOf("salad", "coleslaw", "slaw"),
        "taco" to listOf("taco", "burrito", "quesadilla", "fajita", "wrap", "enchilada", "shawarma"),
        "hotdog" to listOf("hot dog", "hotdog", "wiener", "sausage", "bratwurst", "corn dog"),
        "burger" to listOf("burger", "hamburger", "cheeseburger", "whopper", "big mac", "mcdouble", "quarter pounder", "junior chicken", "mcchicken", "big mary"),
        "fries" to listOf("french fry", "fry", "poutine", "hash brown", "potato wedge", "tater", "onion ring"),
        "sandwich" to listOf("sandwich", "sub", "panini", "blt", "grilled cheese"),
        "donut" to listOf("donut", "doughnut", "timbit", "fritter", "cruller", "bagel"),
        "cake" to listOf("cake", "cheesecake", "cupcake", "muffin", "brownie", "pie", "tart", "pop tart", "loaf cake"),
        "croissant" to listOf("croissant", "pastry", "danish", "cinnamon roll", "strudel"),
        "popcorn" to listOf("popcorn"),
        "chips" to listOf("potato chip", "tortilla chip", "corn chip", "chip", "crisp", "dorito", "lay", "pringle", "cheeto", "nacho", "pretzel", "ruffle", "tostito"),
        "honey" to listOf("peanut butter", "almond butter", "honey", "jam", "marmalade", "nutella", "maple syrup", "syrup", "hazelnut spread"),
        "cereal" to listOf("cereal", "cheerio", "oat", "oatmeal", "porridge", "granola", "muesli", "corn flake", "bran flake", "frosted flake", "weetabix", "krispie", "mini wheat", "shreddie", "quinoa"),
        "chocolate" to listOf("chocolate", "kitkat", "kit kat", "snicker", "twix", "mars", "reese", "hershey", "cocoa", "protein bar", "aero", "coffee crisp", "bar"),
        "candy" to listOf("candy", "gum", "gummy", "skittle", "starburst", "jelly bean", "lollipop", "marshmallow", "caramel", "licorice"),
        "yogurt" to listOf("yogurt", "yoghurt", "skyr", "parfait", "pudding", "kefir"),
        "rice" to listOf("rice", "risotto", "biryani", "jollof", "couscous"),
        "shrimp" to listOf("shrimp", "prawn", "lobster", "crab", "scallop"),
        "fish" to listOf("fish", "salmon", "tuna", "cod", "tilapia", "trout", "haddock", "sardine", "halibut", "mackerel"),
        "chicken" to listOf("chicken", "turkey", "wing", "drumstick", "nugget", "mcnugget"),
        "steak" to listOf("steak", "beef", "veal", "lamb", "brisket", "goat", "meatball"),
        "ham" to listOf("ham", "bacon", "pork", "rib", "pepperoni", "salami", "prosciutto"),
        "egg" to listOf("egg", "omelette", "omelet"),
        "cheese" to listOf("cheese", "cheddar", "mozzarella", "parmesan", "feta", "babybel"),
        "bread" to listOf("bread", "toast", "bun", "roll", "pita", "naan", "tortilla", "pancake", "waffle", "baguette", "loaf"),
        "beer" to listOf("beer", "lager", "ipa", "cider", "ale"),
        "wine" to listOf("wine", "champagne", "prosecco"),
        "water" to listOf("water", "juice", "lemonade", "nectar", "fruit punch"),
        "bottle" to listOf("gatorade", "powerade", "prime", "vitamin water", "ketchup", "mustard", "mayonnaise", "mayo", "sauce", "dressing", "oil", "vinegar", "salsa"),
        "milk" to listOf("milk", "cream", "creamer"),
        "watermelon" to listOf("watermelon", "melon", "cantaloupe"),
        "banana" to listOf("banana", "plantain"),
        "grape" to listOf("grape", "raisin"),
        "cherry" to listOf("cherry", "berry", "strawberry", "blueberry", "raspberry", "blackberry", "cranberry"),
        "orange" to listOf("orange", "lemon", "lime", "grapefruit", "mandarin", "clementine", "tangerine"),
        "avocado" to listOf("avocado", "guacamole"),
        "carrot" to listOf("carrot"),
        "broccoli" to listOf("broccoli", "cauliflower", "kale", "spinach", "vegetable", "lettuce", "bean sprout"),
        "corn" to listOf("corn"),
        "nut" to listOf("nut", "almond", "peanut", "cashew", "walnut", "pistachio", "pecan", "trail mix"),
        "apple" to listOf("apple", "pear", "peach", "mango", "plum", "pineapple", "fruit"),
    )
    private val split = rules.map { (icon, names) -> icon to names.map { FoodList.words(it) } }

    /** Everything you can choose from. */
    val all: List<String> = (listOf("bowl", "burger", "chips", "apple", "soda") + rules.map { it.first }).distinct()

    fun guess(name: String, kind: FoodKind, source: FoodSource?): String {
        val words = FoodList.words(name).toSet()
        val hit = split.firstOrNull { rule -> rule.second.any { it.isNotEmpty() && words.containsAll(it) } }?.first
        // Pop from a fast food place comes in a cup.
        if (hit != null) return if (hit == "can" && source == FoodSource.Menu) "soda" else hit
        return if (kind == FoodKind.Drink && source == FoodSource.OpenFoodFacts) "bottle" else kind.icon
    }
}

/** The same food keeps its icon everywhere. Meals and older entries go by name. */
val FoodEntry.iconKey: String get() = food?.id ?: "name-${name.lowercase()}"
val FoodEntry.icon: String get() = Store.data.foodIcons[iconKey] ?: FoodIcons.guess(name, kind, food?.source)
val FoodItem.icon: String get() = Store.data.foodIcons[id] ?: FoodIcons.guess(name, kind, source)

/** What the icon chooser is open for. */
data class IconChoice(val id: String, val name: String, val now: String)

@Composable
fun IconPicker(choice: IconChoice) {
    val theme = LocalTheme.current
    val close = LocalClose.current
    fun pick(icon: String?) { Store.change { copy(foodIcons = if (icon == null) foodIcons - choice.id else foodIcons + (choice.id to icon)) }; close() }
    Column(Modifier.fillMaxSize()) {
        SheetTop("Icon for ${choice.name}")
        Column(Modifier.scrolls().navigationBarsPadding().padding(20.dp), Arrangement.spacedBy(10.dp)) {
            for (line in FoodIcons.all.chunked(5)) Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                for (icon in line) {
                    val on = icon == choice.now
                    Box(Modifier.weight(1f).semantics { selected = on }.tap("${icon.replaceFirstChar { it.uppercase() }} icon", 0.9f) { pick(icon) }
                        .box(if (on) theme.highlight else theme.surface, theme.outline, RoundedCornerShape(16.dp)).height(58.dp), Alignment.Center) {
                        Icon(icon, 34.dp, if (on) theme.onHighlight else theme.ink)
                    }
                }
                repeat(5 - line.size) { Spacer(Modifier.weight(1f)) }
            }
            if (choice.id in Store.data.foodIcons) FlatButton("Let Trackr pick", Modifier.fillMaxWidth().padding(top = 8.dp), quiet = true, height = 44.dp) { pick(null) }
        }
    }
}
