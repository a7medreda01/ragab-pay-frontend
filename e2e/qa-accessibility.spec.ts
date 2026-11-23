import AxeBuilder from '@axe-core/playwright';
import { expect, test } from '@playwright/test';

const widths = [320, 360, 390, 430, 768, 1024, 1280, 1440];
for (const language of ['ar', 'en']) {
  test(`stay layout, accessibility and screenshot baseline (${language})`, async ({ page }) => {
    test.setTimeout(180_000);
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await page.goto('/stay/dev-capital-family');
    await expect(page.locator('.photo-tile').first()).toBeVisible();
    if (language === 'en') await page.getByRole('button', { name: 'تغيير اللغة · English' }).click();
    await expect(page.locator('html')).toHaveAttribute('dir', language === 'ar' ? 'rtl' : 'ltr');
    await page.evaluate(() => document.fonts.ready);
    for (const width of widths) {
      await page.setViewportSize({ width, height: 900 });
      const overflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
      expect(overflow, `${language} at ${width}px`).toBeLessThanOrEqual(1);
      const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21aa']).analyze();
      const severe = results.violations.filter(v => v.impact === 'critical' || v.impact === 'serious');
      expect(severe.map(v => ({ id: v.id, nodes: v.nodes.map(n => n.target) }))).toEqual([]);
      await expect(page).toHaveScreenshot(`stay-${language}-${width}.png`, { animations: 'disabled', maxDiffPixelRatio: 0.01 });
    }
  });
}

test('main public and operations pages have no serious or critical axe findings', async ({ page }, testInfo) => {
  test.setTimeout(240_000);
  await page.setViewportSize({ width: 360, height: 844 });
  const findings: object[] = [];
  async function scan(route: string) {
    await page.goto(route);
    await expect(page.getByRole('main').getByRole('heading', { level: 1 })).toBeVisible();
    const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21aa']).analyze();
    findings.push({ route, violations: result.violations });
    expect.soft(result.violations.filter(v => ['serious', 'critical'].includes(v.impact ?? '')).map(v => ({ id: v.id, targets: v.nodes.map(n => n.target) })), route).toEqual([]);
  }
  for (const route of ['/', '/account/login', '/account/register', '/map', '/experiences']) await scan(route);
  await page.goto('/account/login');
  await page.getByLabel('البريد الإلكتروني').fill('e2e-admin@example.test');
  await page.getByLabel('كلمة المرور').fill(process.env['RAGAB_E2E_ADMIN_PASSWORD']!);
  await page.getByRole('button', { name: 'تسجيل الدخول', exact: true }).click();
  await expect(page).toHaveURL(/\/$/);
  for (const route of ['/account/verification', '/trips', '/favorites', '/offers', '/support', '/support/desk', '/host', '/host/bookings', '/host/earnings', '/admin', '/admin/listings', '/admin/users', '/admin/kyc', '/admin/booking-policy', '/admin/reports', '/admin/translations', '/finance/payments', '/finance/refunds', '/finance/payouts']) await scan(route);
  await testInfo.attach('axe-page-findings', { body: JSON.stringify(findings, null, 2), contentType: 'application/json' });
});
