import { test, expect } from '../lib/fixtures';
import { openProduct, addToCart, cartQuantity } from '../lib/shop';
import type { BrowserContext, Locator, Page } from '@playwright/test';

// Cookie consent banner (theme src/js/cookie-consent.ts, vanilla-cookieconsent). The library hides itself from
// automation (navigator.webdriver), which keeps it out of the money-path specs; here a visitor is a real browser.
test.beforeEach(async ({ context }) => {
  await context.addInitScript(() => Object.defineProperty(navigator, 'webdriver', { get: () => false }));
});

const cookieNames = async (context: BrowserContext) => (await context.cookies()).map((c) => c.name).sort();

/** Only what the cookie policy lists as necessary: PrestaShop-…, PHPSESSID and, after a choice, cc_cookie. */
const expectOnlyNecessary = async (page: Page, context: BrowserContext) => {
  // Late scripts (async, on load, timers) get their chance to set something first
  await page.waitForLoadState('networkidle');
  for (const name of await cookieNames(context)) {
    expect(name, 'cookie the policy does not list').toMatch(/^(PrestaShop-[0-9a-f]+|PHPSESSID|cc_cookie)$/);
  }
};

const consentCategories = async (context: BrowserContext): Promise<string[]> => {
  const cookie = (await context.cookies()).find((c) => c.name === 'cc_cookie');
  expect(cookie, 'cc_cookie after a choice').toBeTruthy();
  expect((cookie!.expires - Date.now() / 1000) / 86400).toBeGreaterThan(360);
  return JSON.parse(decodeURIComponent(cookie!.value)).categories;
};

/** The last Consent Mode call the page pushed to the dataLayer (gtag pushes Arguments objects). */
const lastConsent = (page: Page) =>
  page.evaluate(() => {
    const calls = ((window as unknown as { dataLayer?: IArguments[] }).dataLayer ?? []).map((a) => Array.from(a));
    return calls.filter((c) => c[0] === 'consent').pop();
  });

/** All four Consent Mode v2 signals in one state. */
const signals = (state: 'granted' | 'denied') => ({
  analytics_storage: state,
  ad_storage: state,
  ad_user_data: state,
  ad_personalization: state,
});

/** Accept and Reject must look the same, so neither is the easy choice. */
const expectSameLook = async (accept: Locator, reject: Locator) => {
  const look = (button: Locator) =>
    button.evaluate((el) => {
      const s = getComputedStyle(el);
      return [s.backgroundColor, s.color, s.borderColor, s.fontWeight, s.fontSize, s.padding, s.height,
        Math.round(el.getBoundingClientRect().width / 10)].join('|');
    });
  await expect(accept).toBeVisible();
  await expect(reject).toBeVisible();
  expect(await look(reject)).toBe(await look(accept));
};

test('consent: only necessary cookies before a choice, Reject keeps it that way', async ({ page, context, baseURL, fx }) => {
  const foreign: string[] = [];
  page.on('request', (r) => {
    if (new URL(r.url()).host !== new URL(baseURL!).host) foreign.push(r.url());
  });

  await page.goto('/');
  const banner = page.locator('#cc-main .cm');
  await expect(banner).toBeVisible();
  expect(await lastConsent(page)).toEqual(['consent', 'default', { ...signals('denied'), wait_for_update: 500 }]);
  await expectOnlyNecessary(page, context);
  expect(await cookieNames(context)).not.toContain('cc_cookie');
  await expectSameLook(banner.locator('[data-role="all"]'), banner.locator('[data-role="necessary"]'));

  // A leftover analytics cookie is cleared by the refusal (autoClear)
  await context.addCookies([{ name: '_ga', value: 'GA1.1.1.1', url: baseURL! }]);
  await banner.locator('[data-role="necessary"]').click();
  await expect(banner).toBeHidden();
  expect(await consentCategories(context)).toEqual(['necessary']);
  expect(await lastConsent(page)).toEqual(['consent', 'update', signals('denied')]);
  await expectOnlyNecessary(page, context);

  // Beyond the home page: product page and cart set nothing more and call no other host
  await openProduct(page, fx.simple);
  await addToCart(page);
  expect(await cartQuantity(page, fx.simple.idProduct)).toBeGreaterThan(0);
  await expectOnlyNecessary(page, context);

  // A returning visitor: no banner, and the stored refusal reaches Consent Mode on every page
  await page.goto('/');
  await expect(page.locator('#cc-main .cm')).toHaveCount(0);
  await expect.poll(() => lastConsent(page)).toEqual(['consent', 'update', signals('denied')]);
  await expectOnlyNecessary(page, context);
  expect(foreign, 'requests to other hosts').toEqual([]);
});

test('consent: the footer link and icon reopen the choice and Accept all grants it', async ({ page, context }) => {
  await page.goto('/');
  await page.locator('#cc-main .cm [data-role="necessary"]').click();

  // The cookie icon in the footer corner opens the same choice as the text link
  const prefs = page.locator('#cc-main .pm');
  await page.locator('footer .footer__cookie-icon[data-cc="show-preferencesModal"]').click();
  await expect(prefs).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(prefs).toBeHidden();

  await page.locator('footer [data-cc="show-preferencesModal"][data-cookie-policy]').click();
  await expect(prefs).toBeVisible();
  await expect(prefs.locator('.section__toggle').first()).toBeDisabled();
  await expectSameLook(prefs.locator('[data-role="all"]'), prefs.locator('[data-role="necessary"]'));
  await prefs.locator('[data-role="all"]').click();
  await expect(prefs).toBeHidden();

  expect((await consentCategories(context)).sort()).toEqual(['analytics', 'marketing', 'necessary']);
  expect(await lastConsent(page)).toEqual(['consent', 'update', signals('granted')]);
  // Nothing non-essential exists yet, so even a yes sets no new cookie
  await expectOnlyNecessary(page, context);
});
