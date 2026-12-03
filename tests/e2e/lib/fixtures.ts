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

/** Logs the per-run test employee into the BO; ends on the dashboard. */
export async function boLogin(page: Page): Promise<void> {
  await page.goto(`/${adminDir}/login`);
  await page.locator('input[name="email"]').fill(process.env.E2E_EMPLOYEE_EMAIL ?? '');
  await page.locator('input[name="passwd"]').fill(process.env.E2E_EMPLOYEE_PASSWORD ?? '');
  await page.locator('[name="submit_login"]').click();
  await expect(page.locator('#login_form')).toHaveCount(0);
}

export const test = base.extend<{ fx: Fixtures; adminDir: string }>({
  fx: async ({}, use) => use(JSON.parse(readFileSync(FIXTURES_FILE, 'utf8')) as Fixtures),
  adminDir: async ({}, use) => use(adminDir),
});
export { expect };
