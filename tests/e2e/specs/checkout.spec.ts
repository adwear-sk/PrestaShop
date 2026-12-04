import { test, expect } from '../lib/fixtures';
import { openProduct, addToCart } from '../lib/shop';
import { checkoutToPayment, placeOrder, orderRow, overflow, testEmail, company, type Payment } from '../lib/checkout';
import { sentTo, waitForMails } from '../lib/mail';
import { rows } from '../lib/db';

// Guest company orders for every payment × carrier pair the shop offers.
const matrix: { payment: Payment; carrier: 'courier' | 'pickup' }[] = [
  { payment: 'ps_wirepayment', carrier: 'courier' },
  { payment: 'ps_wirepayment', carrier: 'pickup' },
  { payment: 'ps_cashondelivery', carrier: 'courier' },
  { payment: 'adwear_quote', carrier: 'courier' },
];

// [subject, attachment file name part] the customer gets, and the shop mail subject.
const MAILS: Record<Payment, { customer: [string, string?][]; shop: string }> = {
  ps_wirepayment: {
    customer: [['Potvrdenie objednávky', 'VOP-'], ['Čaká sa na platbu bankovým prevodom', 'paybysquare']],
    shop: 'Nová objednávka',
  },
  ps_cashondelivery: { customer: [['Potvrdenie objednávky', 'VOP-']], shop: 'Nová objednávka' },
  adwear_quote: { customer: [['Prijali sme vašu nezáväznú žiadosť o cenovú ponuku']], shop: 'Nová žiadosť o cenovú ponuku' },
};

for (const { payment, carrier } of matrix) {
  test(`order: ${payment} + ${carrier}`, async ({ page, fx }) => {
    const email = testEmail(`${payment}-${carrier}`);
    await openProduct(page, fx.simple);
    await addToCart(page);
    const offered = await checkoutToPayment(page, email, fx.carriers[carrier]);
    expect(offered).toContain(payment);
    if (carrier === 'pickup') expect(offered, 'no cash on delivery at pickup').not.toContain('ps_cashondelivery');

    const id = await placeOrder(page, payment);
    expect(id).toBeGreaterThan(fx.maxOrderId);
    expect(await overflow(page)).toBeLessThanOrEqual(0);

    const order = await orderRow(id);
    const state = { ps_wirepayment: fx.states.wire, ps_cashondelivery: fx.states.cod, adwear_quote: fx.states.quote }[payment];
    expect(order).toMatchObject({
      current_state: state, module: payment, id_carrier: fx.carriers[carrier], email,
      postcode: '040 01', company: company.name, dni: company.ico, dic: company.dic, vat_number: company.icdph,
    });

    if (payment === 'ps_wirepayment') {
      // The QR is a data-URI PNG with fixed width/height: check it really decoded.
      const qr = page.locator('img[alt="PAY by square"]');
      await expect(qr).toBeVisible();
      expect(await qr.evaluate((img: HTMLImageElement) => img.complete && img.naturalWidth > 0), 'QR image decodes').toBe(true);
      expect((await qr.getAttribute('src'))?.length ?? 0, 'QR data URI is not empty').toBeGreaterThan(500);
    }

    // Customer and shop mails, by subject (+ attachments that carry the money details).
    const expected = MAILS[payment];
    const customer = await waitForMails(sentTo(email), expected.customer.length);
    for (const [subject, attachment] of expected.customer) {
      const mail = customer.find((m) => m.subject.includes(subject));
      expect(mail, `customer mail "${subject}"; got: ${customer.map((m) => m.subject).join(' | ')}`).toBeDefined();
      if (attachment) expect(mail!.attachments?.map((x) => x.fileName)).toContainEqual(expect.stringContaining(attachment));
    }
    expect(fx.merchantEmails.length, 'MA_MERCHANT_ORDER_EMAILS is empty').toBeGreaterThan(0);
    const [shopMail] = await waitForMails((m) => fx.merchantEmails.some((a) => sentTo(a)(m)) && m.subject.includes(`#${id} -`), 1);
    expect(shopMail.subject).toContain(expected.shop);
  });
}

// Checkout hides cash on delivery for Osobný odber, but the module's validation URL used to create
// the order anyway (adwear_shippay_details refuses it since 1.2.0, checkout-cod-pickup-bypass).
test('no cash on delivery at pickup via the validation URL', async ({ page, fx }) => {
  const email = testEmail('cod-pickup-url');
  await openProduct(page, fx.simple);
  await addToCart(page);
  const offered = await checkoutToPayment(page, email, fx.carriers.pickup);
  expect(offered).not.toContain('ps_cashondelivery');

  const refusals = async () => (await rows<{ n: number }>(
    `SELECT COUNT(*) AS n FROM ps_log WHERE message LIKE 'adwear_shippay_details: refused ps_cashondelivery%'`))[0].n;
  const before = await refusals();
  const res = await page.goto('/module/ps_cashondelivery/validation');
  expect(res?.status(), 'the shop error page').toBe(500);
  expect(page.url(), 'no order confirmation').not.toContain('potvrdenie-objednavky');
  expect(await refusals(), 'refused by the carrier guard').toBe(before + 1);
  const placed = await rows<{ id_order: number }>(
    `SELECT o.id_order FROM ps_orders o JOIN ps_customer c ON c.id_customer = o.id_customer WHERE c.email = ?`, [email]);
  expect(placed, 'no order for the refused payment').toHaveLength(0);

  // The same cart still goes through with a payment the carrier allows.
  await page.goto('/objednavka');
  const id = await placeOrder(page, 'ps_wirepayment');
  expect(await orderRow(id)).toMatchObject({ module: 'ps_wirepayment', id_carrier: fx.carriers.pickup, email });
});
