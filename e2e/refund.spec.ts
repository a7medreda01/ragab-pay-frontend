import { randomUUID } from 'node:crypto';
import { expect, test } from '@playwright/test';

test('guest reviews and cancels a paid booking and sees the simulated refund after reload', async ({ page, request }) => {
  const api = 'http://127.0.0.1:5080/api/v1';
  const email = 'refund-' + randomUUID() + '@example.test';
  const password = 'Refund!' + randomUUID();
  const account = await request.post(api + '/auth/register', {
    data: { email, password, firstName: 'Refund', lastName: 'Fixture', preferredLanguage: 'ar' },
  });
  expect(account.status()).toBe(201);
  const headers = { Authorization: 'Bearer ' + (await account.json()).accessToken, 'Idempotency-Key': randomUUID() };
  const day = (offset: number) => new Date(Date.now() + offset * 86_400_000).toISOString().slice(0, 10);
  const days = { chromium: 215, firefox: 220, webkit: 225 };
  const offset = days[test.info().project.name as keyof typeof days];
  const hold = await request.post(api + '/bookings', {
    headers, data: { listingId: 'dev-north-coast-chalet', checkIn: day(offset), checkOut: day(offset + 2), guests: 1 },
  });
  expect(hold.status()).toBe(201);
  const { id } = await hold.json();
  expect((await request.post(api + '/payments/' + id + '/simulate', { headers })).ok()).toBeTruthy();

  await page.goto('/account/login');
  await page.getByLabel('البريد الإلكتروني').fill(email);
  await page.getByLabel('كلمة المرور').fill(password);
  await page.getByRole('button', { name: 'تسجيل الدخول', exact: true }).click();
  await expect(page).toHaveURL(/\/$/);
  await page.goto('/trips');
  const booking = page.getByRole('article').filter({ hasText: id });
  await booking.getByRole('button', { name: 'راجع الإلغاء والاسترداد' }).click();
  await expect(booking.getByText('مبلغ الاسترداد', { exact: false })).toBeVisible();
  await booking.getByRole('button', { name: 'أكد إلغاء الحجز' }).click();
  await expect(booking.getByText('تم الاسترداد في المحاكاة')).toBeVisible();
  await page.reload();
  await expect(booking.getByText('تم الاسترداد في المحاكاة')).toBeVisible();
});
