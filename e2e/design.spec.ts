import { expect, test } from '@playwright/test';

test('home route hydrates a single copy of the page shell and discovery view', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/');
  await page.waitForLoadState('networkidle');
  await expect(page.locator('app-root header.header')).toHaveCount(1);
  await expect(page.locator('app-root .layout')).toHaveCount(1);
  await expect(page.locator('header #public-navigation')).toHaveCount(1);
  await expect(page.locator('main .discovery-tabs')).toHaveCount(0);
  await expect(page.getByRole('searchbox').first()).toBeVisible();
  await expect(page.getByRole('link', { name: 'Ragab Pay' })).toHaveCount(1);
  await expect(page.locator('.brand img')).toHaveAttribute('src', 'assets/logo-blue.png');
});

const publicPages = ['/', '/map', '/trips', '/account/login', '/account/register', '/experiences',
  '/stay/dev-capital-family'];
const accountPages = ['/favorites', '/account/verification', '/account/notifications', '/support',
  '/support/disputes', '/offers', '/offers/00000000-0000-4000-8000-000000000001',
  '/trips/00000000-0000-4000-8000-000000000001/review', '/experiences/reservations', '/corporate/contracts'];
const operationsPages = ['/host', '/host/check-in', '/host/earnings', '/host/bookings', '/host/experiences',
  '/admin', '/admin/experiences', '/admin/listings', '/admin/users', '/admin/booking-policy', '/admin/reports',
  '/admin/translations', '/admin/bookings', '/admin/kyc', '/support/desk', '/finance/refunds',
  '/finance/payments', '/finance/payouts', '/finance/corporate', '/finance/disputes'];

test('the route layouts fit mobile and desktop with a dark operating system preference', async ({ page }) => {
  test.setTimeout(240_000);
  await page.emulateMedia({ colorScheme: 'dark', reducedMotion: 'reduce' });
  await page.setViewportSize({ width: 360, height: 844 });

  async function check(path: string) {
    await page.goto(path, { waitUntil: 'domcontentloaded' });
    await expect(page.getByRole('main').getByRole('heading', { level: 1 }), path).toBeVisible();
    expect(new URL(page.url()).pathname, path).toBe(path);
    for (const width of [320, 360, 1280]) {
      await page.setViewportSize({ width, height: 844 });
      const state = await page.evaluate(() => ({
        content: document.documentElement.scrollWidth,
        viewport: document.documentElement.clientWidth,
        scheme: getComputedStyle(document.documentElement).colorScheme,
        overflow: [...document.querySelectorAll('main *')].filter(node => {
          const rect = node.getBoundingClientRect();
          return rect.width && (rect.left < -1 || rect.right > document.documentElement.clientWidth + 1);
        }).slice(0, 5).map(node => node.tagName),
      }));
      expect.soft(state.content, path + ' at ' + width + 'px ' + state.overflow.join(', ')).toBeLessThanOrEqual(state.viewport + 1);
      expect(state.scheme, path).toBe('light');
    }
  }

  for (const path of publicPages) await check(path);
  await page.goto('/account/login');
  await page.getByLabel('البريد الإلكتروني').fill('e2e-admin@example.test');
  await page.getByLabel('كلمة المرور').fill(process.env['RAGAB_E2E_ADMIN_PASSWORD']!);
  await page.getByRole('button', { name: 'تسجيل الدخول', exact: true }).click();
  await expect(page).toHaveURL(/\/$/);
  for (const path of [...accountPages, ...operationsPages]) await check(path);
});

test('demo photos and the Arabic typeface load from the app', async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 844 });
  await page.goto('/');
  const header = page.getByRole('heading', { level: 1 });
  await expect(header).toBeVisible();
  const font = await header.evaluate(async heading => {
    const matches = await document.fonts.load('700 26px "Alexandria Arabic"', heading.textContent!);
    return matches.some(face => face.status === 'loaded') && getComputedStyle(heading).fontFamily.includes('Alexandria Arabic');
  });
  expect(font).toBeTruthy();

  const photo = page.locator('.card[href="/stay/dev-capital-family"] .photo img').first();
  await photo.scrollIntoViewIfNeeded();
  await expect(photo).toHaveAttribute('src', /^\/assets\/demo-stays\//);
  await expect.poll(() => photo.evaluate(node => (node as HTMLImageElement).naturalWidth)).toBeGreaterThan(100);
  await page.locator('.card[href="/stay/dev-capital-family"]').first().click();
  const dialog = page.getByRole('dialog');
  await expect(dialog).toBeVisible();
  await expect(dialog.locator('img')).toHaveAttribute('src', /^\/assets\/demo-stays\//);
  await expect(dialog.getByRole('button', { name: 'إغلاق التفاصيل' })).toBeVisible();
});
