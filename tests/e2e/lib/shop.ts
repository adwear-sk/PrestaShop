import { expect, type Page } from '@playwright/test';
import { productUrl, type Buyable } from './fixtures';

/** Opens the product page (default combination) and returns the quantity input. */
export async function openProduct(page: Page, p: Buyable) {
  await page.goto(productUrl(p));
  await expect(page.locator('body#product')).toBeVisible();
  return page.locator('#quantity_wanted');
}

/** Clicks add-to-cart and returns the quantity the cart modal reports ("50 × 0,21 €"). */
export async function addToCart(page: Page): Promise<number> {
  await page.locator('[data-button-action="add-to-cart"]').first().click();
  const modal = page.locator('#blockcart-modal');
  await expect(modal).toBeVisible();
  const qty = Number((await modal.locator('.blockcart-modal__quantity').innerText()).split('×')[0].replace(/\D/g, ''));
  await modal.locator('.blockcart-modal__continue').click();
  await expect(modal).toBeHidden();
  return qty;
}

/** Quantity of a product's line on the cart page, or 0 when it is not in the cart. */
export async function cartQuantity(page: Page, idProduct: number): Promise<number> {
  await page.goto('/kosik?action=show');
  await expect(page.locator('body#cart')).toBeVisible();
  const input = page.locator(`#quantity_input_${idProduct}`);
  return (await input.count()) ? Number(await input.inputValue()) : 0;
}
