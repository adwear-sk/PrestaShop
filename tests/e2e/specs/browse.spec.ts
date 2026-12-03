import { test, expect } from '../lib/fixtures';

test('category lists products and one filter narrows the listing', async ({ page, fx }) => {
  await page.goto(`/${fx.facetCategory.idCategory}-${fx.facetCategory.linkRewrite}`);
  await expect(page.locator('body#category')).toBeVisible();
  await expect(page.locator('.js-product-miniature').first()).toBeVisible();

  // A visible filter value matching 1–23 products: fewer than one page (24 cards) and
  // fewer than the unfiltered listing, so the card count proves the filter applied.
  const links = page.locator('.facet-bar .facet-label a.js-search-link');
  let target = -1;
  let expected = 0;
  for (let i = 0; i < (await links.count()); i++) {
    if (!(await links.nth(i).isVisible())) continue;
    const n = Number((await links.nth(i).locator('.search-filters__magnitude').innerText()).replace(/\D/g, ''));
    if (n >= 1 && n < 24) { target = i; expected = n; break; }
  }
  expect(target, 'no visible filter value with 1–23 products in the facet category').toBeGreaterThanOrEqual(0);
  const unfiltered = await page.locator('.js-product-miniature').count();
  expect(unfiltered).toBeGreaterThan(expected);

  await links.nth(target).click();
  await expect(page).toHaveURL(/[?&]q=/);
  await expect(page.locator('.js-product-miniature')).toHaveCount(expected);
});
