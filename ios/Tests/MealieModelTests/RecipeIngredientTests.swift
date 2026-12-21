import XCTest
import Foundation
@testable import MealieModel

final class RecipeIngredientTests: XCTestCase {

    func testDisplayTextPrefersDisplayField() {
        let ingredient = RecipeIngredient(
            quantity: 2.0, unit: nil, food: nil, note: nil,
            isFood: nil, disableAmount: nil, display: "2 cups flour",
            title: nil, originalText: nil, referenceId: nil
        )
        XCTAssertEqual(ingredient.displayText, "2 cups flour")
    }

    func testDisplayTextBuildsFromParts() {
        let ingredient = RecipeIngredient(
            quantity: 2.0,
            unit: IngredientUnit(id: "u1", name: "cups", abbreviation: nil, description: nil),
            food: IngredientFood(id: "f1", name: "flour", description: nil, labelId: nil),
            note: "sifted",
            isFood: nil, disableAmount: nil, display: nil,
            title: nil, originalText: nil, referenceId: nil
        )
        XCTAssertEqual(ingredient.displayText, "2 cups flour sifted")
    }

    func testDisplayTextWholeNumberTruncatesDecimal() {
        let ingredient = RecipeIngredient(
            quantity: 3.0, unit: nil,
            food: IngredientFood(id: "f1", name: "eggs", description: nil, labelId: nil),
            note: nil, isFood: nil, disableAmount: nil, display: nil,
            title: nil, originalText: nil, referenceId: nil
        )
        XCTAssertEqual(ingredient.displayText, "3 eggs")
    }

    func testDisplayTextFractionalQuantityPreserved() {
        let ingredient = RecipeIngredient(
            quantity: 1.5,
            unit: IngredientUnit(id: "u1", name: "tsp", abbreviation: nil, description: nil),
            food: IngredientFood(id: "f1", name: "salt", description: nil, labelId: nil),
            note: nil, isFood: nil, disableAmount: nil, display: nil,
            title: nil, originalText: nil, referenceId: nil
        )
        XCTAssertEqual(ingredient.displayText, "1.5 tsp salt")
    }

    func testDisplayTextSkipsZeroQuantity() {
        let ingredient = RecipeIngredient(
            quantity: 0.0, unit: nil,
            food: IngredientFood(id: "f1", name: "salt", description: nil, labelId: nil),
            note: nil, isFood: nil, disableAmount: nil, display: nil,
            title: nil, originalText: nil, referenceId: nil
        )
        XCTAssertEqual(ingredient.displayText, "salt")
    }

    func testDisplayTextAllNilFieldsReturnsEmpty() {
        let ingredient = RecipeIngredient(
            quantity: nil, unit: nil, food: nil, note: nil,
            isFood: nil, disableAmount: nil, display: nil,
            title: nil, originalText: nil, referenceId: nil
        )
        XCTAssertEqual(ingredient.displayText, "")
    }

    func testDisplayTextNoteOnly() {
        let ingredient = RecipeIngredient(
            quantity: nil, unit: nil, food: nil, note: "a pinch of salt",
            isFood: nil, disableAmount: nil, display: nil,
            title: nil, originalText: nil, referenceId: nil
        )
        XCTAssertEqual(ingredient.displayText, "a pinch of salt")
    }

    func testDisplayTextEmptyDisplayFallsBackToParts() {
        let ingredient = RecipeIngredient(
            quantity: 1.0, unit: nil,
            food: IngredientFood(id: "f1", name: "onion", description: nil, labelId: nil),
            note: nil, isFood: nil, disableAmount: nil, display: "",
            title: nil, originalText: nil, referenceId: nil
        )
        XCTAssertEqual(ingredient.displayText, "1 onion")
    }

    func testDisplayTextStripsLeadingCheckboxes() {
        let cases: [(String, String)] = [
            ("\u{25A2} 2 tablespoons extra-virgin olive oil", "2 tablespoons extra-virgin olive oil"),
            ("\u{2610} 1 bunch scallions, chopped", "1 bunch scallions, chopped"),
            ("\u{2610}\u{00A0}3 cups cooked chickpeas", "3 cups cooked chickpeas"),
            ("  \u{25A1}  1 cup flour", "1 cup flour"),
            ("\u{2611}\u{FE0F} 2 eggs", "2 eggs"),
            ("\u{2612} 1 tsp salt", "1 tsp salt"),
            ("\u{2B1C} 1 onion", "1 onion"),
            ("[ ] 2 cups milk", "2 cups milk"),
            ("- [ ] 2 cups milk", "2 cups milk"),
            ("[x] 1 tsp salt", "1 tsp salt"),
            ("[optional] red pepper flakes", "[optional] red pepper flakes"),
        ]
        for (input, expected) in cases {
            let ingredient = RecipeIngredient(
                quantity: nil, unit: nil, food: nil, note: nil,
                isFood: nil, disableAmount: nil, display: input,
                title: nil, originalText: nil, referenceId: nil
            )
            XCTAssertEqual(ingredient.displayText, expected, "Input: \(input)")
        }
    }

    func testDisplayTextStripsCheckboxFromNoteAndFallsBackWhenDisplayIsCheckboxOnly() {
        let noteOnly = RecipeIngredient(
            quantity: nil, unit: nil, food: nil, note: "\u{25A2} Freshly ground black pepper",
            isFood: nil, disableAmount: nil, display: nil,
            title: nil, originalText: nil, referenceId: nil
        )
        XCTAssertEqual(noteOnly.displayText, "Freshly ground black pepper")

        let checkboxOnlyDisplay = RecipeIngredient(
            quantity: 1.0, unit: nil,
            food: IngredientFood(id: "f1", name: "lemon", description: nil, labelId: nil),
            note: nil, isFood: nil, disableAmount: nil, display: "\u{25A2}",
            title: nil, originalText: nil, referenceId: nil
        )
        XCTAssertEqual(checkboxOnlyDisplay.displayText, "1 lemon")
    }
}
