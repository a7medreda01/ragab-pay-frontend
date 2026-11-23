import { randomUUID } from 'node:crypto';
import { APIRequestContext, expect, Page, test } from '@playwright/test';
import { chooseDate } from './calendar';

const api = 'http://127.0.0.1:5080/api/v1';

async function token(request: APIRequestContext, email: string, password: string, register = false) {
  const response = await request.post(api + (register ? '/auth/register' : '/auth/login'), {
    data: { email, password, firstName: 'Offer', lastName: 'Fixture', preferredLanguage: 'ar' },
  });
  expect(response.ok()).toBeTruthy();
  return { Authorization: 'Bearer ' + (await response.json()).accessToken };
}

async function login(page: Page, email: string, password: string) {
  await page.goto('/account/login');
  await page.getByLabel('البريد الإلكتروني').fill(email);
  await page.getByLabel('كلمة المرور').fill(password);
  await page.getByRole('button', { name: 'تسجيل الدخول', exact: true }).click();
  await expect(page).toHaveURL(/\/$/);
}

test('guest and host negotiate, confirm test payment, scan a pass and see held earnings', async ({ page, browser, request }) => {
  test.setTimeout(60_000);
  const hostEmail = 'host-' + randomUUID() + '@example.test';
  const guestEmail = 'guest-' + randomUUID() + '@example.test';
  const password = 'Offer!' + randomUUID();
  const initialHost = await token(request, hostEmail, password, true);
  expect((await request.post(api + '/host/account/activate', { headers: initialHost })).status()).toBe(204);
  const host = await token(request, hostEmail, password);
  await token(request, guestEmail, password, true);
  const admin = await token(request, 'e2e-admin@example.test', process.env['RAGAB_E2E_ADMIN_PASSWORD']!);
  const draft = await request.post(api + '/host/listings', {
    headers: host, data: { name: 'Offer browser fixture', location: 'Cairo', category: 'apartment',
      description: 'A private browser fixture for price negotiations.', nightlyRate: 1800, guests: 4 },
  });
  expect(draft.status()).toBe(201);
  const listing = (await draft.json()).id;
  const url = '/host/listings/' + listing;
  expect((await request.put(api + url + '/publication', { headers: host, data: true })).ok()).toBeTruthy();
  expect((await request.put(api + '/admin/listings/' + listing + '/publication', { headers: admin, data: true })).ok()).toBeTruthy();
  expect((await request.put(api + '/negotiations/settings/' + listing, {
    headers: host, data: { enabled: true, minimumSubtotal: 1800 },
  })).ok()).toBeTruthy();

  const date = (days: number) => {
    const parts = new Intl.DateTimeFormat('en-CA', {
      timeZone: 'Africa/Cairo', year: 'numeric', month: '2-digit', day: '2-digit',
    }).formatToParts(new Date(Date.now() + days * 86_400_000));
    return ['year', 'month', 'day'].map(type => parts.find(part => part.type === type)?.value).join('-');
  };
  await login(page, guestEmail, password);
  await page.goto('/stay/' + listing);
  await chooseDate(page, 'الوصول', date(0));
  await chooseDate(page, 'المغادرة', date(2));
  await page.getByRole('button', { name: 'احسب السعر' }).click();
  await page.getByLabel('سعر الإقامة المقترح بالجنيه قبل الرسوم').fill('2600.01');
  await page.getByRole('button', { name: 'قدّم عرض سعر' }).click();
  await expect(page.getByText('في انتظار رد المضيف')).toBeVisible();
  const offerUrl = new URL(page.url()).pathname;

  const hostContext = await browser.newContext();
  try {
    const hostPage = await hostContext.newPage();
    await login(hostPage, hostEmail, password);
    const hubStart = hostPage.waitForResponse(response => response.url().includes('/negotiations/live/negotiate') && response.ok());
    await hostPage.goto(offerUrl);
    await hubStart;
    await expect(hostPage.getByText('في انتظار رد المضيف')).toBeVisible();
    await page.getByLabel('رسالتك').fill('Can we agree on the stay price?');
    await page.getByRole('button', { name: 'إرسال', exact: true }).click();
    await expect(hostPage.getByText('Can we agree on the stay price?')).toBeVisible({ timeout: 7_000 });
    await hostPage.getByLabel('سعر الإقامة المقترح بالجنيه قبل الرسوم').fill('2800.05');
    await hostPage.getByRole('button', { name: 'إرسال عرض مقابل' }).click();
    await page.getByRole('button', { name: 'قبول السعر وحجز الليالي' }).click({ timeout: 7_000 });
    await expect(page.getByText('السعر مقبول والليالي محجوزة مؤقتًا')).toBeVisible();
    await expect(hostPage.getByText('السعر مقبول والليالي محجوزة مؤقتًا')).toBeVisible({ timeout: 7_000 });
    await page.getByRole('button', { name: 'محاكاة الدفع' }).click();
    await expect(page.getByText('الحجز مؤكد')).toBeVisible();
    await page.getByRole('link', { name: 'حجوزاتي' }).last().click();
    await expect(page.getByRole('heading', { name: 'الحجز مؤكد' })).toBeVisible();
    await page.getByRole('button', { name: 'عرض تصريح الدخول' }).click();
    const qr = page.getByRole('img', { name: 'رمز QR للدخول' });
    await expect(qr).toBeVisible();
    const png = (await qr.getAttribute('src'))?.split(',')[1];
    expect(png).toBeTruthy();
    await hostPage.goto('/host/check-in');
    const upload = hostPage.getByLabel('صوّر رمز QR أو اختر صورته');
    const file = { name: 'access-pass.png', mimeType: 'image/png', buffer: Buffer.from(png!, 'base64') };
    await upload.setInputFiles(file);
    await expect(hostPage.getByText('تم تسجيل الوصول.')).toBeVisible();
    await hostPage.goto('/host/bookings?listingId=' + listing);
    await expect(hostPage.getByRole('heading', { name: 'Offer browser fixture' })).toBeVisible();
    await expect(hostPage.getByText('تم تسجيل الوصول.', { exact: false })).toBeVisible();
    const range = hostPage.getByLabel('فترة الحجز');
    await range.selectOption('past');
    await expect(hostPage.getByText('مفيش حجوزات في الفترة دي.')).toBeVisible();
    await range.selectOption('upcoming');
    await hostPage.getByRole('button', { name: 'إلغاء تصريح الدخول' }).click();
    await hostPage.getByRole('button', { name: 'أكد إلغاء التصريح' }).click();
    await expect(hostPage.getByText('تم إلغاء التصريح.')).toBeVisible();
    await hostPage.goto('/host/check-in');
    await upload.setInputFiles(file);
    await expect(hostPage.getByText('التصريح غير متاح. راجع الحجز وموعد الوصول.')).toBeVisible();
    await hostPage.goto('/host/earnings');
    await expect(hostPage.getByRole('heading', { name: 'رصيد المحاكاة' })).toBeVisible();
    await expect(hostPage.getByText('قيد الحجز', { exact: true })).toBeVisible();
  } finally {
    await hostContext.close();
  }
});
