package com.jackabee.mealie

import com.jackabee.mealie.data.model.RecipeSource
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RecipeSourceTest {
    @Test fun knownSitesUseTheirPublicationName() {
        assertEquals("Cookie and Kate", RecipeSource.siteName("https://cookieandkate.com/beet-salad"))
        assertEquals("Love and Lemons", RecipeSource.siteName("https://www.loveandlemons.com/pesto/"))
        assertEquals("Serious Eats", RecipeSource.siteName(" HTTPS://WWW.SeriousEats.com/x "))
    }

    @Test fun mostSpecificHostWins() {
        assertEquals("NYT Cooking", RecipeSource.siteName("https://cooking.nytimes.com/recipes/1"))
        assertEquals("The New York Times", RecipeSource.siteName("https://www.nytimes.com/2026/01/01/dining/x.html"))
        assertEquals("BBC Food", RecipeSource.siteName("https://www.bbc.co.uk/food/recipes/x"))
    }

    @Test fun unknownSitesFallBackToBareDomain() {
        assertEquals("example.com", RecipeSource.siteName("https://www.example.com/soup?a=1"))
        assertEquals("recipes.grandma.example", RecipeSource.siteName("https://recipes.grandma.example/soup"))
        assertEquals("example.org", RecipeSource.siteName("http://m.example.org/x"))
    }

    @Test fun missingOrHostlessURLsHaveNoName() {
        listOf(null, "", "  ", "not a URL", "https:///", "soup").forEach { source ->
            assertNull(source, RecipeSource.siteName(source))
        }
    }
}
