import { test, expect, boLogin } from '../lib/fixtures';
import { mails } from '../lib/mail';
import { one } from '../lib/db';

// Proves the harness itself before the money-path specs rely on it (00-: runs first,
// while the mailbox is still empty).
test.describe('harness', () => {
  test('fixtures were found in the e2e copy', async ({ fx }) => {
    expect(fx.simple.minimal).toBe(1);
    expect(fx.moq.minimal).toBeGreaterThan(1);
    expect(fx.step.step).toBeGreaterThan(1);
    expect(fx.facetCategory.products).toBeGreaterThan(10);
  });

  test('browser is not treated as a bot (bots get no cart)', async ({ page }) => {
    await page.goto('/');
    expect(await page.evaluate(() => navigator.userAgent)).not.toMatch(/Headless|bot|spider|crawler/i);
  });

  // Desktop Chromium and the phone's WebKit both: the banner would cover the money-path specs' buttons
  for (const tag of ['', ' @mobile']) {
    test(`cookie banner stays out of the specs (it hides from automation)${tag}`, async ({ page }) => {
      await page.goto('/');
      expect(await page.evaluate(() => navigator.webdriver)).toBe(true);
      await page.waitForLoadState('load');
      await expect(page.locator('#cc-main .cm')).toHaveCount(0);
    });
  }

  test('test DB is the e2e copy and the mailbox starts empty', async () => {
    const domain = await one<{ value: string }>("SELECT value FROM ps_configuration WHERE name = 'PS_SHOP_DOMAIN'");
    expect(domain.value).toBe('e2e-app');
    expect(await mails()).toEqual([]);
  });

  test('BO login with the per-run employee reaches the dashboard', async ({ page }) => {
    const started = Date.now();
    await boLogin(page);
    await expect(page).toHaveURL(/AdminDashboard|dashboard/i);
    await expect(page.locator('#main-div, #content').first()).toBeVisible();
    test.info().annotations.push({ type: 'bo-login-ms', description: String(Date.now() - started) });
  });
});
