import { test, expect } from '../lib/fixtures';
import { openProduct, addToCart, cartQuantity } from '../lib/shop';

test('simple product: adds one piece', async ({ page, fx }) => {
  const qty = await openProduct(page, fx.simple);
  await expect(qty).toHaveValue('1');
  expect(await addToCart(page)).toBe(1);
  expect(await cartQuantity(page, fx.simple.idProduct)).toBe(1);
});

test('product without combinations: adds one piece', async ({ page, fx }) => {
  await openProduct(page, fx.plain);
  expect(await addToCart(page)).toBe(1);
  expect(await cartQuantity(page, fx.plain.idProduct)).toBe(1);
});

test('MOQ product: starts at the minimum and never lands below it', async ({ page, fx }) => {
  const min = fx.moq.minimal;
  const qty = await openProduct(page, fx.moq);
  await expect(qty).toHaveValue(String(min));
  await expect(qty).toHaveAttribute('min', String(min));

  // Below the minimum: the page or the cart refuses it (clamped or an error), never a short line.
  await qty.fill(String(min - 1));
  await qty.blur();
  await page.locator('[data-button-action="add-to-cart"]').first().click();
  await page.waitForLoadState('networkidle');
  const afterShort = await cartQuantity(page, fx.moq.idProduct);
  expect(afterShort === 0 || afterShort >= min, `cart holds ${afterShort} (< ${min})`).toBe(true);

  await openProduct(page, fx.moq);
  await addToCart(page);
  expect(await cartQuantity(page, fx.moq.idProduct)).toBeGreaterThanOrEqual(min);
});

test('step product: page and cart move in whole steps', async ({ page, fx }) => {
  const step = fx.step.step;
  const qty = await openProduct(page, fx.step);
  await expect(page.locator('[data-anda-step]')).toHaveAttribute('data-anda-step', String(step));
  await expect(qty).toHaveValue(String(step));

  await page.locator('.product__actions .js-increment-button').first().click();
  await expect(qty).toHaveValue(String(2 * step));
  await qty.fill(String(step + 1)); // typed odd amounts round up to the next step
  await qty.blur();
  await expect(qty).toHaveValue(String(2 * step));
  expect(await addToCart(page)).toBe(2 * step);

  // Cart '−' posts quantity − 1; the server snaps it down to the previous step.
  expect(await cartQuantity(page, fx.step.idProduct)).toBe(2 * step);
  await page.locator(`#decrement_button_${fx.step.idProduct}`).click();
  await expect(page.locator(`#quantity_input_${fx.step.idProduct}`)).toHaveValue(String(step));
  expect(await cartQuantity(page, fx.step.idProduct)).toBe(step);
});
