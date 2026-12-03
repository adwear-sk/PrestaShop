import { test, expect } from '../lib/fixtures';
import { one } from '../lib/db';
import { sentTo, waitForMails } from '../lib/mail';
import { testEmail } from '../lib/checkout';

// Online withdrawal notice (adwear_withdrawal): stored, receipt shown, mails sent.
test('withdrawal form: notice stored, receipt and mails', async ({ page }) => {
  const email = testEmail('withdrawal');
  await page.goto('/module/adwear_withdrawal/form');
  const form = page.locator('form:has([name="submitWithdrawalForm"])');
  await form.locator('[name="fullname"]').fill('Automat Test');
  await form.locator('[name="email"]').fill(email);
  await form.locator('[name="order_number"]').fill('E2ETEST');
  await form.locator('[name="address"]').fill('Testovacia 1, 040 01 Košice');
  await form.locator('[name="submitWithdrawalForm"]').click();

  const receipt = page.locator('p', { hasText: 'Identifikátor oznámenia:' }).first(); // the notice text repeats it
  await expect(receipt).toBeVisible();
  const reference = (await receipt.locator('strong').innerText()).trim();
  expect(reference).toMatch(/^ODS-\d{8}-[0-9A-F]{6}$/);

  // Stored with the order number, and both mails recorded as sent (the module retries unsent ones).
  const notice = await one<{ email: string; contract: string; shop: string | null; customer: string | null }>(
    `SELECT email, contract, shop_mail_sent_at AS shop, customer_mail_sent_at AS customer
       FROM ps_adwear_withdrawal_notice WHERE reference = ?`, [reference]);
  expect(notice.email).toBe(email);
  expect(notice.contract).toContain('E2ETEST');
  expect(notice.shop, 'shop mail sent').not.toBeNull();
  expect(notice.customer, 'customer mail sent').not.toBeNull();

  // Customer confirmation and the shop's copy, both naming the notice reference.
  await waitForMails((m) => sentTo(email)(m) && m.subject.includes(`Potvrdenie prijatia odstúpenia od zmluvy ${reference}`), 1);
  const shopEmail = (await one<{ value: string }>(
    "SELECT value FROM ps_configuration WHERE name = 'PS_SHOP_EMAIL' AND id_shop IS NULL LIMIT 1")).value;
  await waitForMails((m) => sentTo(shopEmail)(m) && m.subject.includes(`Odstúpenie od zmluvy ${reference}`), 1);
});
