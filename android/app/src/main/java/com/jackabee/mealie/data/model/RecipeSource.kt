package com.jackabee.mealie.data.model

import java.net.URI

/**
 * Names the site a recipe was imported from, derived from its `orgURL`.
 * Mealie stores only the URL, so well-known hosts map to their publication name
 * and everything else falls back to the bare domain. Keep [knownSites] identical
 * to the iOS `RecipeSource` table.
 */
object RecipeSource {
    /**
     * "Cookie and Kate" for a known host, "example.com" otherwise; null when the
     * string has no usable host.
     */
    fun siteName(rawUrl: String?): String? {
        val raw = rawUrl?.trim().orEmpty()
        if (raw.isEmpty()) return null
        val host = try {
            URI(raw).host
        } catch (_: java.net.URISyntaxException) {
            null
        }?.lowercase()
        if (host.isNullOrEmpty()) return null
        var labels = host.split(".").filter { it.isNotEmpty() }
        if (labels.firstOrNull() == "www" || labels.firstOrNull() == "m") labels = labels.drop(1)
        if (labels.isEmpty()) return null
        // Longest match first, so cooking.nytimes.com wins over nytimes.com.
        var candidate = labels
        while (candidate.size >= 2) {
            knownSites[candidate.joinToString(".")]?.let { return it }
            candidate = candidate.drop(1)
        }
        return labels.joinToString(".")
    }

    internal val knownSites: Map<String, String> = mapOf(
        "101cookbooks.com" to "101 Cookbooks",
        "allrecipes.com" to "Allrecipes",
        "ambitiouskitchen.com" to "Ambitious Kitchen",
        "americastestkitchen.com" to "America's Test Kitchen",
        "bbc.co.uk" to "BBC Food",
        "bbcgoodfood.com" to "BBC Good Food",
        "bettycrocker.com" to "Betty Crocker",
        "bhg.com" to "Better Homes & Gardens",
        "bonappetit.com" to "Bon Appétit",
        "budgetbytes.com" to "Budget Bytes",
        "cafedelites.com" to "Cafe Delites",
        "chefkoch.de" to "Chefkoch",
        "cookieandkate.com" to "Cookie and Kate",
        "cooking.nytimes.com" to "NYT Cooking",
        "cookingclassy.com" to "Cooking Classy",
        "cooksillustrated.com" to "Cook's Illustrated",
        "damndelicious.net" to "Damn Delicious",
        "davidlebovitz.com" to "David Lebovitz",
        "delish.com" to "Delish",
        "downshiftology.com" to "Downshiftology",
        "eatingwell.com" to "EatingWell",
        "epicurious.com" to "Epicurious",
        "feelgoodfoodie.net" to "Feel Good Foodie",
        "food.com" to "Food.com",
        "food52.com" to "Food52",
        "foodandwine.com" to "Food & Wine",
        "foodnetwork.com" to "Food Network",
        "gimmesomeoven.com" to "Gimme Some Oven",
        "halfbakedharvest.com" to "Half Baked Harvest",
        "hellofresh.com" to "HelloFresh",
        "howsweeteats.com" to "How Sweet Eats",
        "inspiredtaste.net" to "Inspired Taste",
        "jamieoliver.com" to "Jamie Oliver",
        "joythebaker.com" to "Joy the Baker",
        "justonecookbook.com" to "Just One Cookbook",
        "kingarthurbaking.com" to "King Arthur Baking",
        "loveandlemons.com" to "Love and Lemons",
        "maangchi.com" to "Maangchi",
        "marmiton.org" to "Marmiton",
        "marthastewart.com" to "Martha Stewart",
        "minimalistbaker.com" to "Minimalist Baker",
        "natashaskitchen.com" to "Natasha's Kitchen",
        "nomnompaleo.com" to "Nom Nom Paleo",
        "noracooks.com" to "Nora Cooks",
        "nytimes.com" to "The New York Times",
        "ohsheglows.com" to "Oh She Glows",
        "onceuponachef.com" to "Once Upon a Chef",
        "pinchofyum.com" to "Pinch of Yum",
        "preppykitchen.com" to "Preppy Kitchen",
        "rainbowplantlife.com" to "Rainbow Plant Life",
        "recipetineats.com" to "RecipeTin Eats",
        "sallysbakingaddiction.com" to "Sally's Baking Addiction",
        "saveur.com" to "Saveur",
        "seriouseats.com" to "Serious Eats",
        "simplyrecipes.com" to "Simply Recipes",
        "skinnytaste.com" to "Skinnytaste",
        "smittenkitchen.com" to "Smitten Kitchen",
        "southernliving.com" to "Southern Living",
        "spendwithpennies.com" to "Spend with Pennies",
        "tasteofhome.com" to "Taste of Home",
        "tasty.co" to "Tasty",
        "theguardian.com" to "The Guardian",
        "thekitchn.com" to "The Kitchn",
        "themediterraneandish.com" to "The Mediterranean Dish",
        "thepioneerwoman.com" to "The Pioneer Woman",
        "thewoksoflife.com" to "The Woks of Life",
        "twopeasandtheirpod.com" to "Two Peas & Their Pod",
        "veganricha.com" to "Vegan Richa",
        "washingtonpost.com" to "The Washington Post",
        "wellplated.com" to "Well Plated",
    )
}
