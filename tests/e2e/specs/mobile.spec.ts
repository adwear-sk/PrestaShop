import { test, expect } from '../lib/fixtures';
import { openProduct, addToCart } from '../lib/shop';
import { checkoutToPayment, placeOrder, orderRow, overflow, testEmail } from '../lib/checkout';

// One full order on a phone (WebKit, 390 px): every step fits the screen.
test('phone order: bank transfer + courier @mobile', async ({ page, fx }) => {
  const email = testEmail('mobile');
  await openProduct(page, fx.simple);
  // The project renders at 390 px regardless (no isMobile), so a real phone needs this tag.
  await expect(page.locator('meta[name="viewport"]')).toHaveAttribute('content', /width=device-width/);
  expect(await overflow(page), 'product page overflow').toBeLessThanOrEqual(0);
  await addToCart(page);
  await page.goto('/kosik?action=show');
  expect(await overflow(page), 'cart overflow').toBeLessThanOrEqual(0);

  await checkoutToPayment(page, email, fx.carriers.courier);
  expect(await overflow(page), 'checkout overflow').toBeLessThanOrEqual(0);
  const id = await placeOrder(page, 'ps_wirepayment');
  expect(await overflow(page), 'confirmation overflow').toBeLessThanOrEqual(0);
  expect((await orderRow(id)).current_state).toBe(fx.states.wire);
});
