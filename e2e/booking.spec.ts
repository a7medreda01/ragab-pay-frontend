import { randomUUID } from 'node:crypto';
import { expect, test } from '@playwright/test';
import { chooseDate } from './calendar';

function cairoDateIn(days: number): string {
  const date = new Date(Date.now() + days * 86_400_000);
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Africa/Cairo', year: 'numeric', month: '2-digit', day: '2-digit',
  }).formatToParts(date);
  return ['year', 'month', 'day'].map(type => parts.find(part => part.type === type)?.value).join('-');
}

test('guest can preview a price, hold a stay and release its nights from My trips', async ({ page }) => {
  await page.goto('/account/register');
  await page.getByLabel('الاسم الأول').fill('Booking');
  await page.getByLabel('اسم العائلة').fill('Fixture');
  await page.getByLabel('البريد الإلكتروني').fill(`booking-${randomUUID()}@example.invalid`);
  await page.getByLabel('كلمة المرور').fill('RagabPay-Playwright!2026');
  await page.getByRole('button', { name: 'إنشاء حساب' }).click();
  await expect(page).toHaveURL(/\/$/);

  await page.goto('/stay/dev-north-coast-chalet');
  await chooseDate(page, 'الوصول', cairoDateIn(150));
  await chooseDate(page, 'المغادرة', cairoDateIn(152));
  await page.getByRole('button', { name: 'احسب السعر' }).click();
  await expect(page.getByText('رسوم الخدمة', { exact: false })).toBeVisible();
  await page.getByRole('button', { name: 'احجز مؤقتًا' }).click();
  await expect(page.getByText('تم تسجيل طلب الحجز')).toBeVisible();

  await page.goto('/trips');
  const booking = page.getByRole('article').filter({ hasText: cairoDateIn(150) });
  await expect(booking.getByRole('heading', { name: 'محجوز مؤقتًا' })).toBeVisible();
  await booking.getByRole('button', { name: 'إلغاء الحجز المؤقت' }).click();
  await expect(booking.getByRole('heading', { name: 'ملغي' })).toBeVisible();
});
