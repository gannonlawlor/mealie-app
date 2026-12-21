package com.jackabee.mealie.data.model

import kotlinx.serialization.EncodeDefault
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** Ported from ios/Sources/MealieModel/Models/Recipe.swift. All fields nullable so decoding never fails on missing keys. */
@Serializable
data class Recipe(
    val id: String? = null,
    val slug: String? = null,
    val name: String? = null,
    val description: String? = null,
    val image: String? = null,
    val recipeCategory: List<RecipeCategory>? = null,
    val tags: List<RecipeTag>? = null,
    val tools: List<RecipeTool>? = null,
    val rating: Int? = null,
    val recipeYield: String? = null,
    val recipeIngredient: List<RecipeIngredient>? = null,
    val recipeInstructions: List<RecipeInstruction>? = null,
    val totalTime: String? = null,
    val prepTime: String? = null,
    val performTime: String? = null,
    val nutrition: Nutrition? = null,
    val settings: RecipeSettings? = null,
    val dateAdded: String? = null,
    val dateUpdated: String? = null,
    val createdAt: String? = null,
    val updatedAt: String? = null,
    val orgURL: String? = null,
    val extras: Map<String, String>? = null,
)

@Serializable
data class RecipeSummary(
    val id: String? = null,
    val slug: String? = null,
    val name: String? = null,
    val description: String? = null,
    val image: String? = null,
    val recipeCategory: List<RecipeCategory>? = null,
    val tags: List<RecipeTag>? = null,
    val rating: Int? = null,
    val dateAdded: String? = null,
    val dateUpdated: String? = null,
)

@Serializable
data class RecipeCategory(
    val id: String? = null,
    val name: String? = null,
    val slug: String? = null,
)

@Serializable
data class RecipeTag(
    val id: String? = null,
    val name: String? = null,
    val slug: String? = null,
)

@Serializable
data class RecipeTool(
    val id: String? = null,
    val name: String? = null,
    val slug: String? = null,
    val onHand: Boolean? = null,
)

@Serializable
data class RecipeIngredient(
    val quantity: Double? = null,
    val unit: IngredientUnit? = null,
    val food: IngredientFood? = null,
    val note: String? = null,
    val isFood: Boolean? = null,
    val disableAmount: Boolean? = null,
    val display: String? = null,
    val title: String? = null,
    val originalText: String? = null,
    val referenceId: String? = null,
) {
    /** Mirrors Swift `displayText`: prefers `display`, else "quantity unit food note", stripping leading checkboxes. */
    val displayText: String
        get() {
            if (!display.isNullOrEmpty()) {
                val cleaned = stripLeadingCheckbox(display)
                if (cleaned.isNotEmpty()) return cleaned
            }
            val parts = mutableListOf<String>()
            quantity?.takeIf { it > 0 }?.let { q ->
                parts.add(if (q % 1.0 == 0.0) q.toInt().toString() else q.toString())
            }
            unit?.name?.takeIf { it.isNotEmpty() }?.let { parts.add(it) }
            food?.name?.takeIf { it.isNotEmpty() }?.let { parts.add(it) }
            note?.takeIf { it.isNotEmpty() }?.let {
                val cleanedNote = stripLeadingCheckbox(it)
                if (cleanedNote.isNotEmpty()) parts.add(cleanedNote)
            }
            return parts.joinToString(" ")
        }

    companion object {
        private val LEADING_CHECKBOX_REGEX = Regex(
            """^(?:[\s\u00A0]*(?:[\u25A0\u25A1\u25A2\u25AB\u25FB\u2610\u2611\u2612\u2B1C][\uFE0E\uFE0F]?[\s\u00A0]*|(?:[-*][\s\u00A0]+)?\[[ xX]\](?:[\s\u00A0]+|$)))+"""
        )

        /** Strips leading checkbox glyphs (e.g. WP Recipe Maker's `▢`, `☐`, `[ ]`) scraped from recipe sites. */
        fun stripLeadingCheckbox(text: String): String =
            LEADING_CHECKBOX_REGEX.replaceFirst(text, "")
    }
}

@Serializable
data class IngredientUnit(
    val id: String? = null,
    val name: String? = null,
    val abbreviation: String? = null,
    val description: String? = null,
)

@Serializable
data class IngredientFood(
    val id: String? = null,
    val name: String? = null,
    val description: String? = null,
    val labelId: String? = null,
)

@Serializable
data class RecipeInstruction(
    val id: String? = null,
    val title: String? = null,
    val text: String? = null,
    val ingredientReferences: List<String>? = null,
)

@Serializable
data class Nutrition(
    val calories: String? = null,
    val fatContent: String? = null,
    val proteinContent: String? = null,
    val carbohydrateContent: String? = null,
    val fiberContent: String? = null,
    val sodiumContent: String? = null,
    val sugarContent: String? = null,
)

@Serializable
data class RecipeSettings(
    @SerialName("public") val isPublic: Boolean? = null,
    val showNutrition: Boolean? = null,
    val showAssets: Boolean? = null,
    val landscapeView: Boolean? = null,
    val disableComments: Boolean? = null,
    val disableAmount: Boolean? = null,
)

@Serializable
data class CreateRecipe(
    val name: String,
)

@OptIn(ExperimentalSerializationApi::class)
@Serializable
data class CreateRecipeFromURL(
    val url: String,
    @EncodeDefault(EncodeDefault.Mode.ALWAYS) val includeTags: Boolean = true,
)
