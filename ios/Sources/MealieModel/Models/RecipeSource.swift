import Foundation

/// Names the site a recipe was imported from, derived from its `orgURL`.
/// Mealie stores only the URL, so well-known hosts map to their publication name
/// and everything else falls back to the bare domain. Keep `knownSites` identical
/// to the Android `RecipeSource` table.
public enum RecipeSource {
    /// "Cookie and Kate" for a known host, "example.com" otherwise; nil when the
    /// string has no usable host.
    public static func siteName(forURL raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
              let host = URL(string: raw)?.host?.lowercased(), !host.isEmpty else { return nil }
        var labels = host.split(separator: ".").map(String.init)
        if labels.first == "www" || labels.first == "m" { labels.removeFirst() }
        guard !labels.isEmpty else { return nil }
        // Longest match first, so cooking.nytimes.com wins over nytimes.com.
        var candidate = labels
        while candidate.count >= 2 {
            if let name = knownSites[candidate.joined(separator: ".")] { return name }
            candidate.removeFirst()
        }
        return labels.joined(separator: ".")
    }

    static let knownSites: [String: String] = [
        "101cookbooks.com": "101 Cookbooks",
        "allrecipes.com": "Allrecipes",
        "ambitiouskitchen.com": "Ambitious Kitchen",
        "americastestkitchen.com": "America's Test Kitchen",
        "bbc.co.uk": "BBC Food",
        "bbcgoodfood.com": "BBC Good Food",
        "bettycrocker.com": "Betty Crocker",
        "bhg.com": "Better Homes & Gardens",
        "bonappetit.com": "Bon Appétit",
        "budgetbytes.com": "Budget Bytes",
        "cafedelites.com": "Cafe Delites",
        "chefkoch.de": "Chefkoch",
        "cookieandkate.com": "Cookie and Kate",
        "cooking.nytimes.com": "NYT Cooking",
        "cookingclassy.com": "Cooking Classy",
        "cooksillustrated.com": "Cook's Illustrated",
        "damndelicious.net": "Damn Delicious",
        "davidlebovitz.com": "David Lebovitz",
        "delish.com": "Delish",
        "downshiftology.com": "Downshiftology",
        "eatingwell.com": "EatingWell",
        "epicurious.com": "Epicurious",
        "feelgoodfoodie.net": "Feel Good Foodie",
        "food.com": "Food.com",
        "food52.com": "Food52",
        "foodandwine.com": "Food & Wine",
        "foodnetwork.com": "Food Network",
        "gimmesomeoven.com": "Gimme Some Oven",
        "halfbakedharvest.com": "Half Baked Harvest",
        "hellofresh.com": "HelloFresh",
        "howsweeteats.com": "How Sweet Eats",
        "inspiredtaste.net": "Inspired Taste",
        "jamieoliver.com": "Jamie Oliver",
        "joythebaker.com": "Joy the Baker",
        "justonecookbook.com": "Just One Cookbook",
        "kingarthurbaking.com": "King Arthur Baking",
        "loveandlemons.com": "Love and Lemons",
        "maangchi.com": "Maangchi",
        "marmiton.org": "Marmiton",
        "marthastewart.com": "Martha Stewart",
        "minimalistbaker.com": "Minimalist Baker",
        "natashaskitchen.com": "Natasha's Kitchen",
        "nomnompaleo.com": "Nom Nom Paleo",
        "noracooks.com": "Nora Cooks",
        "nytimes.com": "The New York Times",
        "ohsheglows.com": "Oh She Glows",
        "onceuponachef.com": "Once Upon a Chef",
        "pinchofyum.com": "Pinch of Yum",
        "preppykitchen.com": "Preppy Kitchen",
        "rainbowplantlife.com": "Rainbow Plant Life",
        "recipetineats.com": "RecipeTin Eats",
        "sallysbakingaddiction.com": "Sally's Baking Addiction",
        "saveur.com": "Saveur",
        "seriouseats.com": "Serious Eats",
        "simplyrecipes.com": "Simply Recipes",
        "skinnytaste.com": "Skinnytaste",
        "smittenkitchen.com": "Smitten Kitchen",
        "southernliving.com": "Southern Living",
        "spendwithpennies.com": "Spend with Pennies",
        "tasteofhome.com": "Taste of Home",
        "tasty.co": "Tasty",
        "theguardian.com": "The Guardian",
        "thekitchn.com": "The Kitchn",
        "themediterraneandish.com": "The Mediterranean Dish",
        "thepioneerwoman.com": "The Pioneer Woman",
        "thewoksoflife.com": "The Woks of Life",
        "twopeasandtheirpod.com": "Two Peas & Their Pod",
        "veganricha.com": "Vegan Richa",
        "washingtonpost.com": "The Washington Post",
        "wellplated.com": "Well Plated",
    ]
}
