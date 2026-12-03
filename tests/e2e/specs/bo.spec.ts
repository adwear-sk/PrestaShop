import { test, expect, boLogin } from '../lib/fixtures';
import { one } from '../lib/db';
import { sentTo, waitForMails } from '../lib/mail';
import { openProduct, addToCart } from '../lib/shop';
import { checkoutToPayment, placeOrder, testEmail } from '../lib/checkout';

// Back office takes a bank-transfer order to paid: invoice number in the accountant's
// scheme (adwear_invoicing: 20 + year + AW + 4-digit counter), PDF, mail with the PDF.
test('BO: order to paid issues a numbered invoice', async ({ page, fx, adminDir }) => {
  const email = testEmail('bo-paid');
  await openProduct(page, fx.simple);
  await addToCart(page);
  await checkoutToPayment(page, email, fx.carriers.courier);
  const id = await placeOrder(page, 'ps_wirepayment');

  await boLogin(page);
  // The login redirect carries the CSRF _token every BO URL needs (never printed).
  const token = new URL(page.url()).searchParams.get('_token') ?? '';
  expect(token.length, '_token after BO login').toBeGreaterThan(0);
  await page.goto(`/${adminDir}/index.php/sell/orders/${id}/view?_token=${token}`);
  const status = page.locator('#update_order_status_action_input');
  await expect(status, 'order page opened').toBeVisible();
  await status.selectOption(String(fx.states.paid));
  const button = page.locator('#update_order_status_action_btn');
  await button.click();
  // Only the page re-rendered after the POST carries the new state.
  await expect(button).toHaveAttribute('data-order-status-id', String(fx.states.paid));

  const order = await one<{ current_state: number }>('SELECT current_state FROM ps_orders WHERE id_order = ?', [id]);
  expect(order.current_state).toBe(fx.states.paid);
  const invoice = await one<{ number: number; date_add: string }>(
    'SELECT number, DATE_FORMAT(date_add, "%Y") AS date_add FROM ps_order_invoice WHERE id_order = ?', [id]);
  const invoiceNo = `20${invoice.date_add}AW${String(invoice.number).padStart(4, '0')}`;
  expect(invoice.number).toBeGreaterThan(0);

  // The order page lists the invoice under its formatted number; the link serves a real PDF.
  const pdfLink = page.locator(`a[href*="/sell/orders/${id}/generate-invoice-pdf"]`, { hasText: invoiceNo }).first();
  await expect(pdfLink).toBeAttached(); // in the (collapsed) documents tab
  const pdf = await page.request.get((await pdfLink.getAttribute('href'))!);
  expect(pdf.headers()['content-type']).toContain('application/pdf');
  const body = await pdf.body();
  expect(body.subarray(0, 4).toString()).toBe('%PDF');
  expect(body.length).toBeGreaterThan(5_000);
  expect(pdf.headers()['content-disposition'] ?? '', 'PDF file name').toContain(`${invoiceNo}.pdf`);

  // Customer gets "Platba akceptovaná" with the invoice attached under that number.
  const [paidMail] = await waitForMails((m) => sentTo(email)(m) && m.subject.includes('Platba akceptovaná'), 1);
  expect(paidMail.attachments?.map((a) => a.fileName)).toContain(`${invoiceNo}.pdf`);
});
