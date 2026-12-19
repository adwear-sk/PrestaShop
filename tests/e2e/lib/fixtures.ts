import { createHmac } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { test as base, expect, type Page } from '@playwright/test';

export const FIXTURES_FILE = '.state/fixtures.json';

export type Buyable = {
  idProduct: number;
  idProductAttribute: number;
  name: string;
  quantity: number;
  minimal: number; // effective minimal quantity (product or default combination)
  step: number; // adwear_anda quantity step, 1 = none
};

export type Fixtures = {
  simple: Buyable;
  plain: Buyable; // no combinations at all: the cart row has id_product_attribute 0
  moq: Buyable;
  step: Buyable;
  facetCategory: { idCategory: number; linkRewrite: string; products: number };
  maxOrderId: number; // orders above this id were placed by this run
  carriers: { courier: number; pickup: number }; // id_carrier of Kuriér / Osobný odber
  states: { wire: number; cod: number; quote: number; paid: number }; // order states each payment should reach
  merchantEmails: string[]; // ps_emailalerts' new-order recipients (MA_MERCHANT_ORDER_EMAILS)
};

const adminDir = process.env.E2E_ADMIN_DIR ?? '';

/** Product page through the core controller; the shop redirects to the friendly URL. */
export const productUrl = (p: Buyable) =>
  `/index.php?controller=product&id_product=${p.idProduct}` + (p.idProductAttribute ? `&id_product_attribute=${p.idProductAttribute}` : '');

/** RFC 6238 code (SHA-1, 30 s, 6 digits) for the adwear_bo2fa test secret at a time step. */
function totp(base32: string, step: number): string {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  const bits = [...base32.toUpperCase()].map((c) => alphabet.indexOf(c).toString(2).padStart(5, '0')).join('');
  const key = Buffer.from(bits.match(/.{8}/g)!.map((b) => parseInt(b, 2)));
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(step));
  const h = createHmac('sha1', key).update(counter).digest();
  return String((h.readUInt32BE(h[19] & 15) & 0x7fffffff) % 1e6).padStart(6, '0');
}

/** Logs the per-run test employee into the BO (and through adwear_bo2fa's code page); ends on the dashboard. */
export async function boLogin(page: Page): Promise<void> {
  await page.goto(`/${adminDir}/login`);
  await page.locator('input[name="email"]').fill(process.env.E2E_EMPLOYEE_EMAIL ?? '');
  await page.locator('input[name="passwd"]').fill(process.env.E2E_EMPLOYEE_PASSWORD ?? '');
  await page.locator('[name="submit_login"]').click();
  await expect(page.locator('#login_form')).toHaveCount(0);
  // Each code works once, so a refused code (a step an earlier login already used) waits for the next step.
  for (let attempt = 0; attempt < 3 && /\/modules\/bo2fa\/verify/.test(page.url()); attempt++) {
    const secret = process.env.E2E_BO2FA_SECRET ?? '';
    if (!secret) throw new Error('BO asks for a 2FA code but E2E_BO2FA_SECRET is empty (adwear_bo2fa probe/enrol in bin/e2e.sh)');
    if (attempt > 0) await page.waitForTimeout(30000 - (Date.now() % 30000) + 500);
    await page.locator('input[name="code"]').fill(totp(secret, Math.floor(Date.now() / 30000)));
    await Promise.all([
      page.waitForResponse((r) => r.request().method() === 'POST' && /\/modules\/bo2fa\/verify/.test(r.url())),
      page.locator('button[type="submit"]').click(),
    ]);
    await page.waitForLoadState();
  }
  await expect(page).not.toHaveURL(/\/modules\/bo2fa\//);
}

export const test = base.extend<{ fx: Fixtures; adminDir: string }>({
  fx: async ({}, use) => use(JSON.parse(readFileSync(FIXTURES_FILE, 'utf8')) as Fixtures),
  adminDir: async ({}, use) => use(adminDir),
});
export { expect };
