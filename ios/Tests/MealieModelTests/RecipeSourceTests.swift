import XCTest
@testable import MealieModel

final class RecipeSourceTests: XCTestCase {
    func testKnownSitesUseTheirPublicationName() {
        XCTAssertEqual(RecipeSource.siteName(forURL: "https://cookieandkate.com/beet-salad"), "Cookie and Kate")
        XCTAssertEqual(RecipeSource.siteName(forURL: "https://www.loveandlemons.com/pesto/"), "Love and Lemons")
        XCTAssertEqual(RecipeSource.siteName(forURL: " HTTPS://WWW.SeriousEats.com/x "), "Serious Eats")
    }

    func testMostSpecificHostWins() {
        XCTAssertEqual(RecipeSource.siteName(forURL: "https://cooking.nytimes.com/recipes/1"), "NYT Cooking")
        XCTAssertEqual(RecipeSource.siteName(forURL: "https://www.nytimes.com/2026/01/01/dining/x.html"), "The New York Times")
        XCTAssertEqual(RecipeSource.siteName(forURL: "https://www.bbc.co.uk/food/recipes/x"), "BBC Food")
    }

    func testUnknownSitesFallBackToBareDomain() {
        XCTAssertEqual(RecipeSource.siteName(forURL: "https://www.example.com/soup?a=1"), "example.com")
        XCTAssertEqual(RecipeSource.siteName(forURL: "https://recipes.grandma.example/soup"), "recipes.grandma.example")
        XCTAssertEqual(RecipeSource.siteName(forURL: "http://m.example.org/x"), "example.org")
    }

    func testMissingOrHostlessURLsHaveNoName() {
        for source in [nil, "", "  ", "not a URL", "https:///", "soup"] {
            XCTAssertNil(RecipeSource.siteName(forURL: source), source ?? "nil")
        }
    }
}
