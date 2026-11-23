import { expect, test } from '@playwright/test';

test('registration, refresh cookie, and guest-to-host activation preserve one account', async ({ page }) => {
  const unique = `${Date.now()}-${Math.random().toString(16).slice(2)}`;
  await page.goto('/account/register');
  await page.getByLabel('الاسم الأول').fill('Playwright');
  await page.getByLabel('اسم العائلة').fill('Host');
  await page.getByLabel('البريد الإلكتروني').fill(`identity-${unique}@example.invalid`);
  await page.getByLabel('كلمة المرور').fill('RagabPay-Playwright!2026');
  await page.getByRole('button', { name: 'إنشاء حساب' }).click();
  await expect(page).toHaveURL(/\/$/);

  await page.goto('/account/verification');
  await page.getByRole('button', { name: 'تفعيل حساب المضيف' }).click();
  await expect(page.getByRole('link', { name: 'إقاماتي' })).toBeVisible();
  await page.goto('/host');
  await expect(page.getByRole('heading', { name: 'إقاماتي' })).toBeVisible();

  await page.reload();
  await expect(page.getByRole('heading', { name: 'إقاماتي' })).toBeVisible();
});

test('a published listing opens directly from its stable URL', async ({ page }) => {
  await page.goto('/stay/dev-north-coast-chalet');
  await expect(page.getByRole('heading', { name: 'شاليه بإطلالة على البحر' })).toBeVisible();
});
