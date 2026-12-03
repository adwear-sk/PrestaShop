import { defineConfig, devices } from '@playwright/test';

// Runs inside the "runner" service of docker-compose.yml (bin/e2e.sh), against
// the hermetic copy at http://e2e-app. One worker: specs place orders on one
// shop and read one mailbox, so they must not interleave.
export default defineConfig({
  testDir: './specs',
  globalSetup: './lib/global-setup.ts',
  workers: 1,
  retries: 1,
  timeout: 90_000,
  expect: { timeout: 15_000 },
  reporter: [['list'], ['html', { open: 'never', outputFolder: 'playwright-report' }]],
  use: {
    baseURL: process.env.E2E_BASE_URL ?? 'http://e2e-app',
    locale: 'sk-SK',
    timezoneId: 'Europe/Bratislava',
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
  },
  projects: [
    // Device presets send a plain Chrome/Safari user agent: the Adwear bot filter
    // treats "HeadlessChrome" as a bot, and bots get no cart.
    { name: 'desktop', use: { ...devices['Desktop Chrome'], viewport: { width: 1440, height: 900 } }, grepInvert: /@mobile/ },
    // iPhone without isMobile: headless WebKit in the Playwright image crashes with it
    // (found in checkout-zip-format); Safari UA, 390 px, touch and DPR 3 remain. Without
    // isMobile the viewport meta tag is ignored, so mobile.spec.ts checks it exists.
    { name: 'mobile', use: { ...devices['iPhone 13'], isMobile: false }, grep: /@mobile/ },
  ],
});
