import { expect, type Locator, type Page } from '@playwright/test';
import { one } from './db';

export type Payment = 'ps_wirepayment' | 'ps_cashondelivery' | 'adwear_quote';

export const company = { name: 'Automat Test s.r.o.', ico: '12345678', dic: '2020123456', icdph: 'SK2020123456' };

/** Unique per order, so mails and DB rows can be matched to one test. */
export const testEmail = (tag: string) => `e2e-${tag}-${Date.now()}@adwear.test`;

/**
 * Guest company checkout from a filled cart up to the payment step: personal data,
 * a Slovak company address with the PSČ typed without its space, the carrier.
 * Returns the payment modules offered for that carrier.
 */
export async function checkoutToPayment(page: Page, email: string, idCarrier: number, postcode = '04001'): Promise<string[]> {
  await page.goto('/objednavka');
  const personal = page.locator('#customer-form');
  await personal.locator('[name="firstname"]').fill('Automat');
  await personal.locator('[name="lastname"]').fill('Test');
  await personal.locator('[name="email"]').fill(email);
  for (const box of await personal.locator('input[type="checkbox"][required]').all()) await box.check({ force: true });
  await personal.locator('[name="continue"]').click();

  const address = page.locator('#checkout-addresses-step form').first();
  await expect(address.locator('[name="address1"]')).toBeVisible();
  await address.locator('[name="address1"]').fill('Testovacia 1');
  await address.locator('[name="postcode"]').fill(postcode);
  await address.locator('[name="city"]').fill('Košice');
  await address.locator('[name="phone"]').fill('0900000000');
  await address.locator('.js-company-toggle').check();
  await address.locator('[name="company"]').fill(company.name);
  await address.locator('[name="dni"]').fill(company.ico);
  await address.locator('[name="dic"]').fill(company.dic);
  await address.locator('[name="vat_number"]').fill(company.icdph);
  await address.locator('[name="confirm-addresses"]').click();

  const option = page.locator(`#delivery_option_${idCarrier}`);
  await stepReached(page, option, 'addresses');
  await option.check({ force: true });
  await page.waitForLoadState('networkidle');
  await page.locator('[name="confirmDeliveryOption"]').click();

  const payments = page.locator('input[name="payment-option"]');
  await expect(payments.first()).toBeAttached();
  return payments.evaluateAll((els) => els.map((e) => (e as HTMLInputElement).dataset.moduleName ?? ''));
}

/** Waits for the next step's control; a step that stays put fails with the errors it shows. */
export async function stepReached(page: Page, next: Locator, step: 'personal' | 'addresses' | 'delivery'): Promise<void> {
  try {
    await expect(next).toBeAttached({ timeout: 15_000 });
  } catch {
    const section = page.locator({ personal: '#checkout-personal-information-step', addresses: '#checkout-addresses-step', delivery: '#checkout-delivery-step' }[step]);
    const errors = await section.locator('.invalid-feedback:visible, .alert-danger:visible, input:invalid, select:invalid, textarea:invalid')
      .evaluateAll((els) => els.map((e) => (e as HTMLInputElement).name
        ? `${(e as HTMLInputElement).name}: ${(e as HTMLInputElement).validationMessage || 'invalid'}`
        : (e as HTMLElement).innerText.trim()).filter(Boolean));
    throw new Error(`${step} step did not advance; it shows: ${[...new Set(errors)].join(' | ') || 'no visible error'}`);
  }
}

/** Picks the payment, accepts the terms, places the order; returns the new id_order. */
export async function placeOrder(page: Page, payment: Payment): Promise<number> {
  await page.locator(`input[name="payment-option"][data-module-name="${payment}"]`).check({ force: true });
  await page.locator('input[name="conditions_to_approve[terms-and-conditions]"]').check({ force: true });
  await page.locator('button.js-place-order').click();
  await page.waitForURL((u) => !/\/objednavka$/.test(u.pathname), { timeout: 30_000 });
  await expect(page.locator('body#order-confirmation')).toBeVisible();
  const id = Number(new URL(page.url()).searchParams.get('id_order'));
  expect(id, 'id_order in the confirmation URL').toBeGreaterThan(0);
  return id;
}

export type OrderRow = {
  id_order: number; current_state: number; module: string; id_carrier: number; email: string;
  postcode: string; company: string; dni: string; dic: string; vat_number: string;
};

export async function orderRow(id: number): Promise<OrderRow> {
  return one<OrderRow>(
    `SELECT o.id_order, o.current_state, o.module, o.id_carrier, c.email,
            a.postcode, a.company, a.dni, a.dic, a.vat_number
       FROM ps_orders o JOIN ps_customer c ON c.id_customer = o.id_customer
       JOIN ps_address a ON a.id_address = o.id_address_delivery
      WHERE o.id_order = ?`, [id]);
}

/** Horizontal overflow of the current page in px (0 = fits). */
export const overflow = (page: Page) => page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
