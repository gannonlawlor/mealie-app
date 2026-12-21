/*
 * common.test.mjs — unit tests for extension/src/common.js checkbox cleanup.
 * Run with:  node --test extension/test/common.test.mjs
 */

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import vm from "node:vm";

const source = await readFile(new URL("../src/common.js", import.meta.url), "utf8");

function loadCommon(fetchImpl) {
  const warnings = [];
  const context = {
    browser: {},
    fetch: fetchImpl,
    URLSearchParams,
    console: { warn: (...args) => warnings.push(args) },
  };
  vm.runInNewContext(source, context);
  return { Common: context.MealieCommon, warnings };
}

test("stripLeadingCheckbox removes WP Recipe Maker and unicode/markdown checkboxes", () => {
  const { Common } = loadCommon(async () => { throw new Error("unexpected fetch"); });

  assert.equal(Common.stripLeadingCheckbox("\u25A2 2 tablespoons extra-virgin olive oil"), "2 tablespoons extra-virgin olive oil");
  assert.equal(Common.stripLeadingCheckbox("\u2610 1 bunch scallions, chopped"), "1 bunch scallions, chopped");
  assert.equal(Common.stripLeadingCheckbox("\u2610\u00A03 cups cooked chickpeas"), "3 cups cooked chickpeas");
  assert.equal(Common.stripLeadingCheckbox("  \u25A1  1 cup flour"), "1 cup flour");
  assert.equal(Common.stripLeadingCheckbox("\u2611\uFE0F 2 eggs"), "2 eggs");
  assert.equal(Common.stripLeadingCheckbox("\u2612 1 tsp salt"), "1 tsp salt");
  assert.equal(Common.stripLeadingCheckbox("\u2B1C 1 onion"), "1 onion");
  assert.equal(Common.stripLeadingCheckbox("\u26101 cup water"), "1 cup water");
  assert.equal(Common.stripLeadingCheckbox("[ ] 2 cups milk"), "2 cups milk");
  assert.equal(Common.stripLeadingCheckbox("- [ ] 2 cups milk"), "2 cups milk");
  assert.equal(Common.stripLeadingCheckbox("[x] 1 tsp salt"), "1 tsp salt");
  assert.equal(Common.stripLeadingCheckbox("\u25A2 \u25A2 salt"), "salt");
  assert.equal(Common.stripLeadingCheckbox("\u25A2"), "");

  // Ordinary ingredients and bracketed notes must stay untouched.
  assert.equal(Common.stripLeadingCheckbox("2 cups flour"), "2 cups flour");
  assert.equal(Common.stripLeadingCheckbox("[optional] red pepper flakes"), "[optional] red pepper flakes");
  assert.equal(Common.stripLeadingCheckbox("1 cup [warm] water"), "1 cup [warm] water");
});

test("createRecipeFromUrl strips scraped checkboxes via PATCH while preserving ingredient fields", async () => {
  const calls = [];
  const settings = { serverUrl: "https://mealie.example", token: "tok" };

  const { Common } = loadCommon(async (url, opts) => {
    calls.push({ url, method: opts.method || "GET", body: opts.body ? JSON.parse(opts.body) : null });
    if (url.endsWith("/api/recipes/create/url")) {
      return { ok: true, json: async () => "lemon-chickpea-soup" };
    }
    if (url.endsWith("/api/recipes/lemon-chickpea-soup") && (!opts.method || opts.method === "GET")) {
      return {
        ok: true,
        json: async () => ({
          slug: "lemon-chickpea-soup",
          recipeIngredient: [
            {
              quantity: 1,
              unit: null,
              food: null,
              note: "\u25A2 2 tablespoons extra-virgin olive oil",
              display: "\u25A2 2 tablespoons extra-virgin olive oil",
              originalText: "\u25A2 2 tablespoons extra-virgin olive oil",
              referenceId: "ref-1",
            },
            {
              quantity: 1,
              unit: null,
              food: null,
              note: "Freshly ground black pepper",
              display: "Freshly ground black pepper",
              originalText: "Freshly ground black pepper",
              referenceId: "ref-2",
            },
          ],
        }),
      };
    }
    if (url.endsWith("/api/recipes/lemon-chickpea-soup") && opts.method === "PATCH") {
      return { ok: true, json: async () => ({}) };
    }
    throw new Error("unexpected request: " + url);
  });

  const slug = await Common.createRecipeFromUrl(settings, "https://www.loveandlemons.com/chickpea-soup/");
  assert.equal(slug, "lemon-chickpea-soup");
  assert.equal(calls.length, 3);
  assert.equal(calls[2].method, "PATCH");
  assert.deepEqual(calls[2].body.recipeIngredient[0], {
    quantity: 1,
    unit: null,
    food: null,
    note: "2 tablespoons extra-virgin olive oil",
    display: "2 tablespoons extra-virgin olive oil",
    originalText: "2 tablespoons extra-virgin olive oil",
    referenceId: "ref-1",
  });
  assert.equal(calls[2].body.recipeIngredient[1].display, "Freshly ground black pepper");
});

test("createRecipeFromUrl skips PATCH when ingredients have no checkboxes", async () => {
  const calls = [];
  const settings = { serverUrl: "https://mealie.example", token: "tok" };

  const { Common } = loadCommon(async (url, opts) => {
    calls.push({ url, method: opts.method || "GET" });
    if (url.endsWith("/api/recipes/create/url")) {
      return { ok: true, json: async () => "clean-soup" };
    }
    return {
      ok: true,
      json: async () => ({
        slug: "clean-soup",
        recipeIngredient: [{ display: "2 cups broth", note: "2 cups broth", originalText: "2 cups broth" }],
      }),
    };
  });

  const slug = await Common.createRecipeFromUrl(settings, "https://example.com/soup");
  assert.equal(slug, "clean-soup");
  assert.deepEqual(calls.map((c) => c.method), ["POST", "GET"]);
});

test("createRecipeFromUrl still succeeds if optional ingredient cleanup fails", async () => {
  const settings = { serverUrl: "https://mealie.example", token: "tok" };

  const { Common, warnings } = loadCommon(async (url) => {
    if (url.endsWith("/api/recipes/create/url")) {
      return { ok: true, json: async () => "fallback-soup" };
    }
    return { ok: false, status: 500, text: async () => "boom" };
  });

  const slug = await Common.createRecipeFromUrl(settings, "https://example.com/soup");
  assert.equal(slug, "fallback-soup");
  assert.equal(warnings.length, 1);
});
