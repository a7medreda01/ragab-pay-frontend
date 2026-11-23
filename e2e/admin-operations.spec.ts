import { randomUUID } from 'node:crypto';
import { expect, test } from '@playwright/test';
import { chooseDate } from './calendar';

const api = 'http://127.0.0.1:5080/api/v1';
const policyUrl = api + '/admin/booking-policy';
const reportUrl = api + '/admin/reports';
const adminAccount = {
  email: 'e2e-admin@example.test',
  password: process.env['RAGAB_E2E_ADMIN_PASSWORD']!,
};
const bearer = (token: string) => ({ Authorization: 'Bearer ' + token });
const date = (offset: number) => new Date(Date.now() + offset * 86_400_000).toISOString().slice(0, 10);

test('admin edits booking policy with an audit record and views isolated payment totals', async ({ page, request }) => {
  test.setTimeout(75_000);
  await page.setViewportSize({ width: 360, height: 850 });
  const adminLogin = await request.post(api + '/auth/login', { data: adminAccount });
  expect(adminLogin.ok()).toBeTruthy();
  const adminSession = await adminLogin.json();
  const admin = bearer(adminSession.accessToken);
  const signup = await request.post(api + '/auth/register', {
    data: { email: randomUUID() + '@example.test', password: 'Test!' + randomUUID(),
      firstName: 'Booking', lastName: 'Fixture', preferredLanguage: 'ar' },
  });
  expect(signup.status()).toBe(201);
  const guest = bearer((await signup.json()).accessToken);
  expect((await request.get(policyUrl, { headers: guest })).status()).toBe(403);
  expect((await request.get(reportUrl, { headers: guest })).status()).toBe(403);

  const initial = await request.get(policyUrl, { headers: admin });
  expect(initial.ok()).toBeTruthy();
  const original = await initial.json();
  const draft = await request.post(api + '/host/listings', {
    headers: admin, data: { name: 'Report fixture stay', category: 'apartment', location: 'Cairo',
      description: 'A published test stay for the settings and reports workflow.', nightlyRate: 1000, guests: 2 },
  });
  expect(draft.status()).toBe(201);
  const listingId = (await draft.json()).id;
  expect((await request.put(api + '/host/listings/' + listingId + '/publication', { headers: admin, data: true })).ok()).toBeTruthy();
  expect((await request.put(api + '/admin/listings/' + listingId + '/publication', { headers: admin, data: true })).ok()).toBeTruthy();

  const today = date(0);
  const report = async () => {
    const response = await request.get(reportUrl, { headers: admin, params: { from: today, through: date(0) } });
    expect(response.ok(), await response.text()).toBeTruthy();
    return (await response.json()).days[0];
  };
  const book = async (checkIn: number) => {
    const response = await request.post(api + '/bookings', {
      headers: { ...guest, 'Idempotency-Key': randomUUID() },
      data: { listingId, checkIn: date(checkIn), checkOut: date(checkIn + 1), guests: 1 },
    });
    expect(response.status(), await response.text()).toBe(201);
    const booking = await response.json();
    expect((await request.post(api + '/payments/' + booking.id + '/simulate', { headers: guest })).ok()).toBeTruthy();
    return booking;
  };
  const refund = async (id: string) => {
    const response = await request.get(api + '/bookings/' + id + '/refund', { headers: guest });
    expect(response.ok()).toBeTruthy();
    return (await response.json()).amount;
  };

  const baseline = await report();
  const existing = await book(55);
  expect(await refund(existing.id)).toBe(existing.total);

  await page.goto('/account/login');
  await page.getByLabel('البريد الإلكتروني').fill(adminAccount.email);
  await page.getByLabel('كلمة المرور').fill(adminAccount.password);
  await page.getByRole('button', { name: 'تسجيل الدخول', exact: true }).click();
  await expect(page).toHaveURL(/\/$/);
  await page.goto('/admin');
  await page.getByRole('link', { name: 'إعدادات الحجز' }).click();
  try {
    await page.getByLabel('رسوم الخدمة للشريحة الأولى (%)').fill('17');
    const refunds = page.getByLabel('نسبة استرداد قيمة الإقامة (%)');
    for (const input of await refunds.all()) await input.fill('0');
    const refundFees = page.getByLabel('استرداد رسوم الخدمة', { exact: true });
    for (const input of await refundFees.all()) await input.uncheck();
    await page.getByRole('button', { name: 'أضف كوبون' }).click();
    await page.getByLabel('رمز الكوبون').fill('FIXTURE10');
    await page.getByLabel('نسبة الخصم (%)').fill('10');
    await page.getByLabel('أقصى خصم (ج.م.)').fill('500');
    await chooseDate(page, 'آخر يوم صالح بتوقيت القاهرة', date(3));
    await page.getByRole('button', { name: 'احفظ الإعدادات' }).click();
    await expect(page.getByText('تم حفظ إعدادات الحجز.')).toBeVisible();
    const revision = page.locator('details').filter({ has: page.locator('summary', {
      hasText: new RegExp('الإصدار ' + (original.version + 1) + ' ·'),
    }) });
    await revision.locator('summary').click();
    await expect(revision.getByText(adminSession.userId, { exact: true })).toBeVisible();
    expect((await request.put(policyUrl, { headers: admin, data: original })).status()).toBe(409);
    const discounted = await request.post(api + '/bookings/quote', {
      data: { listingId, checkIn: date(65), checkOut: date(66), guests: 1, couponCode: 'fixture10' },
    });
    expect(discounted.ok()).toBeTruthy();
    const quote = await discounted.json();
    expect(quote.discount).toBe(quote.subtotal / 10);

    const next = await book(59);
    expect(next.quote.serviceFee).toBe(Math.round(next.quote.subtotal * 17) / 100);
    expect(await refund(existing.id)).toBe(existing.total);
    expect(await refund(next.id)).toBe(0);
    const daily = await report();
    expect(daily.bookings - baseline.bookings).toBe(2);
    expect(daily.simulatedPayments - baseline.simulatedPayments).toBe(2);
    expect(daily.simulatedAmount - baseline.simulatedAmount).toBeCloseTo(existing.total + next.total, 2);
    expect(daily.sandboxAmount).toBe(baseline.sandboxAmount);

    await page.getByRole('link', { name: 'لوحة الإدارة', exact: true }).last().click();
    await page.getByRole('link', { name: 'تقارير التشغيل' }).click();
    await expect(page.getByRole('table', { name: 'التفاصيل اليومية' })).toBeVisible();
    await expect(page.getByRole('rowheader', { name: today })).toBeVisible();
    expect(await page.locator('body').evaluate(body => body.scrollWidth)).toBeLessThanOrEqual(360);
  } finally {
    const current = await (await request.get(policyUrl, { headers: admin })).json();
    if (current.version !== original.version) {
      const restore = await request.put(policyUrl, { headers: admin,
        data: { version: current.version, policy: original.policy } });
      expect(restore.ok()).toBeTruthy();
    }
  }
});
