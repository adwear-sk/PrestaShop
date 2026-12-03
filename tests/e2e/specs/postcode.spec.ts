import { test, expect } from '../lib/fixtures';
import { one } from '../lib/db';
import { productUrl } from '../lib/fixtures';
import { stepReached, testEmail } from '../lib/checkout';

// PSČ typed as '04001' must be stored as '040 01' (Slovak format NNN NN), also when the
// browser runs no JS at all: the theme's formatter is a convenience, the server normalises.
test.describe('postcode without JavaScript', () => {
  test.use({ javaScriptEnabled: false });

  test("'04001' is saved as '040 01'", async ({ page, fx }) => {
    const email = testEmail('nojs-psc');
    // Without JS the product form never sends add=1 (core relies on its JS for that),
    // so the cart is filled through core's add link; the address form is the subject here.
    await page.goto(productUrl(fx.simple));
    const token = await page.locator('#add-to-cart-or-refresh input[name="token"]').inputValue();
    await page.goto(`/kosik?add=1&id_product=${fx.simple.idProduct}&id_product_attribute=${fx.simple.idProductAttribute}&qty=1&token=${token}`);
    await page.goto('/objednavka');
    await expect(page.locator('body#checkout')).toBeVisible();

    const personal = page.locator('#customer-form');
    await personal.locator('[name="firstname"]').fill('Automat');
    await personal.locator('[name="lastname"]').fill('Test');
    await personal.locator('[name="email"]').fill(email);
    for (const box of await personal.locator('input[type="checkbox"][required]').all()) await box.check();
    await personal.locator('[name="continue"]').click();

    const address = page.locator('#checkout-addresses-step form').first();
    await address.locator('[name="address1"]').fill('Testovacia 1');
    await address.locator('[name="postcode"]').fill('04001');
    await address.locator('[name="city"]').fill('Košice');
    await address.locator('[name="phone"]').fill('0900000000');
    // force: with page JS off, Playwright's stability check on this button stalls ~28 s
    // (no request, no DOM change); the submit itself is a plain form POST either way.
    await address.locator('[name="confirm-addresses"]').click({ force: true });

    await stepReached(page, page.locator('[name="confirmDeliveryOption"]'), 'addresses'); // accepted, on to carriers
    const saved = await one<{ postcode: string }>(
      `SELECT a.postcode FROM ps_address a JOIN ps_customer c ON c.id_customer = a.id_customer
        WHERE c.email = ? ORDER BY a.id_address DESC LIMIT 1`, [email]);
    expect(saved.postcode).toBe('040 01');
  });
});
