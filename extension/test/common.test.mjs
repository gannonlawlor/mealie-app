/*
 * common.test.mjs — unit tests for checkbox cleanup, createRecipeFromUrl
 * post-save sanitization, and Cocotte appearance/icon helpers.
 * Run with:  node --test extension/test/common.test.mjs
 */

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import vm from "node:vm";

const source = await readFile(new URL("../src/common.js", import.meta.url), "utf8");

function loadCommon(overrides = {}) {
  const storage = new Map(Object.entries(overrides.initialStorage || {}));
  const chrome = {
    storage: {
      local: {
        get: async (keys) => Object.fromEntries(keys.filter((k) => storage.has(k)).map((k) => [k, storage.get(k)])),
        set: async (obj) => { for (const [k, v] of Object.entries(obj)) storage.set(k, v); },
        remove: async (keys) => { for (const k of keys) storage.delete(k); },
      },
    },
  };
  const ctx = {
    chrome,
    fetch: overrides.fetch || (async () => { throw new Error("unexpected fetch"); }),
    URLSearchParams,
    console: overrides.console || { warn() {}, error() {} },
  };
  ctx.globalThis = ctx;
  vm.runInNewContext(source, ctx);
  return { Common: ctx.MealieCommon, storage };
}

test("stripLeadingCheckbox removes Unicode and markdown checkboxes", () => {
  const { Common } = loadCommon();
  assert.equal(
    Common.stripLeadingCheckbox("☐ 2 tablespoons extra-virgin olive oil, plus more for serving"),
    "2 tablespoons extra-virgin olive oil, plus more for serving"
  );
  assert.equal(Common.stripLeadingCheckbox("▢ ¾ teaspoon sea salt, plus more to taste"), "¾ teaspoon sea salt, plus more to taste");
  assert.equal(Common.stripLeadingCheckbox("□ 1 bunch scallions, chopped"), "1 bunch scallions, chopped");
  assert.equal(Common.stripLeadingCheckbox("■ 1 cup lentils"), "1 cup lentils");
  assert.equal(Common.stripLeadingCheckbox("  ☐\u00A0 4 cups vegetable broth"), "4 cups vegetable broth");
  assert.equal(Common.stripLeadingCheckbox("☐\uFE0F Freshly ground black pepper"), "Freshly ground black pepper");
  assert.equal(Common.stripLeadingCheckbox("☑ 2 tablespoons tahini"), "2 tablespoons tahini");
  assert.equal(Common.stripLeadingCheckbox("☒ 1 tsp salt"), "1 tsp salt");
  assert.equal(Common.stripLeadingCheckbox("⬜ 2 cups fresh spinach"), "2 cups fresh spinach");
  assert.equal(Common.stripLeadingCheckbox("☐1 cup water"), "1 cup water");
  assert.equal(Common.stripLeadingCheckbox("☐ ☐ Pita, for serving"), "Pita, for serving");
  assert.equal(Common.stripLeadingCheckbox("▢"), "");
  assert.equal(Common.stripLeadingCheckbox("[ ] 1 cup flour"), "1 cup flour");
  assert.equal(Common.stripLeadingCheckbox("- [ ] 2 cups milk"), "2 cups milk");
  assert.equal(Common.stripLeadingCheckbox("* [x] 2 eggs"), "2 eggs");
  assert.equal(Common.stripLeadingCheckbox("[x] 2 eggs"), "2 eggs");
  assert.equal(Common.stripLeadingCheckbox("[X] Pinch of salt"), "Pinch of salt");
});

test("stripLeadingCheckbox leaves normal text and non-checkbox brackets untouched", () => {
  const { Common } = loadCommon();
  assert.equal(Common.stripLeadingCheckbox("2 cups flour"), "2 cups flour");
  assert.equal(Common.stripLeadingCheckbox("  2 cups flour"), "  2 cups flour");
  assert.equal(Common.stripLeadingCheckbox("[optional] 1 tsp red pepper flakes"), "[optional] 1 tsp red pepper flakes");
  assert.equal(Common.stripLeadingCheckbox("1 cup [warm] water"), "1 cup [warm] water");
  assert.equal(Common.stripLeadingCheckbox("(optional) pita, for serving"), "(optional) pita, for serving");
  assert.equal(Common.stripLeadingCheckbox(""), "");
  assert.equal(Common.stripLeadingCheckbox(null), null);
});

test("cleanRecipeCheckboxes strips checkboxes while preserving ingredient metadata", () => {
  const { Common } = loadCommon();
  const recipe = {
    slug: "lemony-chickpea-soup",
    name: "Lemony Chickpea Soup",
    recipeIngredient: [
      {
        quantity: 1,
        unit: null,
        food: null,
        note: "☐ 2 tablespoons extra-virgin olive oil, plus more for serving",
        isFood: false,
        disableAmount: true,
        display: "☐ 2 tablespoons extra-virgin olive oil, plus more for serving",
        title: "",
        originalText: "☐ 2 tablespoons extra-virgin olive oil, plus more for serving",
        referenceId: "ref-1",
      },
      {
        quantity: 2,
        unit: { id: "u1", name: "cups" },
        food: { id: "f1", name: "spinach" },
        note: "fresh",
        isFood: true,
        disableAmount: false,
        display: "2 cups spinach, fresh",
        title: null,
        originalText: "2 cups fresh spinach",
        referenceId: "ref-2",
      },
    ],
    recipeInstructions: [
      { id: "step-1", title: "", text: "Heat the oil in a large pot." },
    ],
  };

  const result = Common.cleanRecipeCheckboxes(recipe);
  assert.equal(result.changed, true);
  assert.deepEqual(Object.keys(result.patch), ["recipeIngredient"]);
  assert.equal(result.patch.recipeIngredient[0].note, "2 tablespoons extra-virgin olive oil, plus more for serving");
  assert.equal(result.patch.recipeIngredient[0].display, "2 tablespoons extra-virgin olive oil, plus more for serving");
  assert.equal(result.patch.recipeIngredient[0].originalText, "2 tablespoons extra-virgin olive oil, plus more for serving");
  assert.equal(result.patch.recipeIngredient[0].referenceId, "ref-1");
  assert.equal(result.patch.recipeIngredient[0].disableAmount, true);
  assert.deepEqual(result.patch.recipeIngredient[1], recipe.recipeIngredient[1]);
});

test("cleanRecipeCheckboxes returns changed=false when no checkboxes are present", () => {
  const { Common } = loadCommon();
  const result = Common.cleanRecipeCheckboxes({
    recipeIngredient: [{ note: "2 cups flour", display: "2 cups flour", originalText: "2 cups flour" }],
    recipeInstructions: [{ text: "Bake at 350F." }],
  });
  assert.equal(result.changed, false);
  assert.equal(result.patch, null);
});

test("createRecipeFromUrl strips scraped checkboxes via GET + PATCH", async () => {
  const calls = [];
  const { Common } = loadCommon({
    fetch: async (url, opts) => {
      calls.push({ url, method: opts.method || "GET", body: opts.body ? JSON.parse(opts.body) : null });
      if (url.endsWith("/api/recipes/create/url")) {
        return { ok: true, json: async () => "chickpea-soup" };
      }
      if (url.endsWith("/api/recipes/chickpea-soup") && (opts.method || "GET") === "GET") {
        return {
          ok: true,
          json: async () => ({
            slug: "chickpea-soup",
            recipeIngredient: [
              { note: "☐ 1 bunch scallions, chopped", display: "☐ 1 bunch scallions, chopped", originalText: "☐ 1 bunch scallions, chopped", referenceId: "r1" },
            ],
            recipeInstructions: [{ id: "i1", text: "Simmer 15 minutes." }],
          }),
        };
      }
      if (url.endsWith("/api/recipes/chickpea-soup") && opts.method === "PATCH") {
        return { ok: true, json: async () => ({ slug: "chickpea-soup" }) };
      }
      throw new Error("unexpected request: " + url);
    },
  });

  const slug = await Common.createRecipeFromUrl(
    { serverUrl: "https://mealie.example.com", token: "tok" },
    "https://blog.example.com/chickpea-soup"
  );
  assert.equal(slug, "chickpea-soup");
  assert.equal(calls.length, 3);
  assert.equal(calls[0].method, "POST");
  assert.equal(calls[1].method, "GET");
  assert.equal(calls[2].method, "PATCH");
  assert.deepEqual(calls[2].body, {
    recipeIngredient: [
      { note: "1 bunch scallions, chopped", display: "1 bunch scallions, chopped", originalText: "1 bunch scallions, chopped", referenceId: "r1" },
    ],
  });
});

test("createRecipeFromUrl skips PATCH when recipe has no checkboxes", async () => {
  const calls = [];
  const { Common } = loadCommon({
    fetch: async (url, opts) => {
      calls.push(opts.method || "GET");
      if (url.endsWith("/api/recipes/create/url")) {
        return { ok: true, json: async () => "clean-soup" };
      }
      return {
        ok: true,
        json: async () => ({
          slug: "clean-soup",
          recipeIngredient: [{ note: "2 cups broth", display: "2 cups broth", originalText: "2 cups broth" }],
        }),
      };
    },
  });

  const slug = await Common.createRecipeFromUrl(
    { serverUrl: "https://mealie.example.com", token: "tok" },
    "https://blog.example.com/clean-soup"
  );
  assert.equal(slug, "clean-soup");
  assert.deepEqual(calls, ["POST", "GET"]);
});

test("createRecipeFromUrl still succeeds if post-save cleanup fails", async () => {
  const warnings = [];
  const { Common } = loadCommon({
    console: { warn: (...args) => warnings.push(args), error() {} },
    fetch: async (url) => {
      if (url.endsWith("/api/recipes/create/url")) {
        return { ok: true, json: async () => "saved-anyway" };
      }
      return { ok: false, status: 500, text: async () => "server busy" };
    },
  });

  const slug = await Common.createRecipeFromUrl(
    { serverUrl: "https://mealie.example.com", token: "tok" },
    "https://blog.example.com/saved-anyway"
  );
  assert.equal(slug, "saved-anyway");
  assert.equal(warnings.length, 1);
});

test("icon paths and appearance settings preserve preferences across sign-out", async () => {
  const { Common, storage } = loadCommon({
    initialStorage: {
      serverUrl: "https://mealie.example.com",
      token: "secret",
      email: "cook@example.com",
      savedAt: 12345,
      theme: "dark",
      appIcon: "sage",
    },
  });

  assert.equal(Common.iconPath("flame", 128), "icons/icon-128.png");
  assert.equal(Common.iconPath("sage", 32), "icons/sage/icon-32.png");
  assert.equal(Common.iconPath("invalid", 48), "icons/icon-48.png");
  assert.equal(Common.normalizeTheme("dark"), "dark");
  assert.equal(Common.normalizeTheme("neon"), "system");

  await Common.clearSettings();
  assert.equal(storage.has("token"), false);
  assert.equal(storage.has("serverUrl"), false);
  assert.equal(storage.get("theme"), "dark");
  assert.equal(storage.get("appIcon"), "sage");
});
