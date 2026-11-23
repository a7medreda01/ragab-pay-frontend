import { randomUUID } from 'node:crypto';
import { APIRequestContext, expect, Page, test } from '@playwright/test';

const api = 'http://127.0.0.1:5080/api/v1';
const auth = (token: string) => ({ Authorization: 'Bearer ' + token });

async function account(request: APIRequestContext, name: string) {
  const email = name + '-' + randomUUID() + '@example.test';
  const password = 'Support!' + randomUUID();
  const response = await request.post(api + '/auth/register', {
    data: { email, password, firstName: name, lastName: 'Fixture', preferredLanguage: 'ar' },
  });
  expect(response.status()).toBe(201);
  const result = await response.json();
  return { email, password, userId: result.userId, headers: auth(result.accessToken) };
}

async function login(page: Page, user: { email: string; password: string }) {
  await page.goto('/account/login');
  await page.getByLabel('البريد الإلكتروني').fill(user.email);
  await page.getByLabel('كلمة المرور').fill(user.password);
  await page.getByRole('button', { name: 'تسجيل الدخول', exact: true }).click();
  await expect(page).toHaveURL(/\/$/);
}

test('guest opens a private booking dispute, receives a live reply, and reopens it after resolution', async ({ page, browser, request }) => {
  test.setTimeout(75_000);
  await page.setViewportSize({ width: 360, height: 850 });
  const guest = await account(request, 'Guest');
  const outsider = await account(request, 'Other');
  const agent = await account(request, 'Agent');
  const adminLogin = await request.post(api + '/auth/login', {
    data: { email: 'e2e-admin@example.test', password: process.env['RAGAB_E2E_ADMIN_PASSWORD'] },
  });
  expect(adminLogin.ok()).toBeTruthy();
  const admin = auth((await adminLogin.json()).accessToken);
  const grant = await request.post(api + '/admin/users/' + agent.userId + '/roles', {
    headers: admin, data: { role: 'Support' },
  });
  expect(grant.status()).toBe(204);
  const draft = await request.post(api + '/host/listings', {
    headers: admin, data: { name: 'Support fixture stay', category: 'apartment', location: 'Cairo',
      description: 'A published test stay for the compensation workflow.', nightlyRate: 1800, guests: 4 },
  });
  expect(draft.status()).toBe(201);
  const listingId = (await draft.json()).id;
  expect((await request.put(api + '/host/listings/' + listingId + '/publication', { headers: admin, data: true })).ok()).toBeTruthy();
  expect((await request.put(api + '/admin/listings/' + listingId + '/publication', { headers: admin, data: true })).ok()).toBeTruthy();

  const date = (days: number) => new Date(Date.now() + days * 86_400_000).toISOString().slice(0, 10);
  const offset = ({ chromium: 242, firefox: 245, webkit: 248 })[test.info().project.name] ?? 250;
  const booking = await request.post(api + '/bookings', {
    headers: { ...guest.headers, 'Idempotency-Key': randomUUID() },
    data: { listingId, checkIn: date(offset), checkOut: date(offset + 2), guests: 1 },
  });
  expect(booking.status()).toBe(201);
  const bookingId = (await booking.json()).id;
  const subject = 'Booking help ' + randomUUID().slice(0, 8);
  expect((await request.post(api + '/support/tickets', {
    headers: outsider.headers, data: { subject, category: 'Dispute', bookingId, message: 'Other user request' },
  })).status()).toBe(404);
  expect((await request.get(api + '/support/desk', { headers: outsider.headers })).status()).toBe(403);

  await login(page, guest);
  await page.goto('/trips');
  await page.getByRole('article').filter({ hasText: bookingId }).getByRole('link', { name: 'اطلب مساعدة للحجز' }).click();
  await expect(page.getByLabel('الرقم المرجعي', { exact: true })).toHaveValue(bookingId);
  await page.getByLabel('عنوان التذكرة').fill(subject);
  await page.getByLabel('نوع الطلب').selectOption('Dispute');
  await page.getByLabel('رسالتك').fill('The booking needs a review.');
  await page.getByRole('button', { name: 'أرسل التذكرة' }).click();
  await expect(page.getByRole('heading', { name: subject })).toBeVisible();
  const id = new URL(page.url()).searchParams.get('ticket');
  const privatePath = api + '/support/tickets/' + id;
  expect((await request.get(privatePath + '/messages', { headers: outsider.headers })).status()).toBe(404);
  const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAOSaZ1sAAAAASUVORK5CYII=', 'base64');
  await page.locator('.attachment-panel summary').click();
  await page.getByLabel('اختار صورة أو ملف PDF بحجم لحد 5 ميجابايت').setInputFiles({
    name: 'booking-proof.png', mimeType: 'image/png', buffer: png,
  });
  await page.getByRole('button', { name: 'ارفع المرفق' }).click();
  await expect(page.getByRole('button', { name: /booking-proof.png/ })).toBeVisible();
  const files = await request.get(privatePath + '/attachments', { headers: guest.headers });
  expect(files.ok()).toBeTruthy();
  const fileId = (await files.json())[0].id;
  expect((await request.get(privatePath + '/attachments/' + fileId, { headers: outsider.headers })).status()).toBe(404);

  const context = await browser.newContext();
  try {
    const desk = await context.newPage();
    await login(desk, agent);
    const connected = desk.waitForResponse(response => response.url().includes('/support/live/negotiate') && response.ok());
    await desk.goto('/support/desk');
    await connected;
    await desk.getByRole('link', { name: subject }).click();
    await expect(desk.getByText('The booking needs a review.')).toBeVisible();
    await desk.getByRole('button', { name: 'تولَّ متابعة التذكرة' }).click();
    await expect(desk.getByText('التذكرة مسندة ليك', { exact: true })).toBeVisible();
    const download = desk.waitForEvent('download');
    await desk.getByRole('button', { name: /booking-proof.png/ }).click();
    expect((await download).suggestedFilename()).toBe('booking-proof.png');
    await desk.getByLabel('رسالتك').fill('We checked the booking with the host.');
    await desk.getByRole('button', { name: 'إرسال', exact: true }).click();
    await expect(page.getByText('We checked the booking with the host.')).toBeVisible({ timeout: 9_000 });
    await desk.getByRole('button', { name: 'حلّ التذكرة' }).click();
    await expect(page.getByText('تم حلّ التذكرة.', { exact: true })).toBeVisible({ timeout: 9_000 });
    expect((await request.post(privatePath + '/messages', { headers: guest.headers, data: { text: 'Closed reply' } })).status()).toBe(409);
    await page.getByRole('button', { name: 'أعد فتح التذكرة' }).click();
    await expect(desk.getByText('اتفتحت التذكرة تاني.', { exact: true })).toBeVisible({ timeout: 9_000 });
    await page.getByLabel('المبلغ المطلوب بالجنيه').fill('250.50');
    await page.getByLabel('سبب المطالبة').fill('The service described in the booking was unavailable.');
    await page.getByRole('button', { name: 'قدّم مطالبة بالتعويض' }).click();
    await expect(desk.getByText('المطالبة قيد المراجعة', { exact: true })).toBeVisible({ timeout: 9_000 });
    await expect(desk.getByRole('button', { name: 'سجّل قرار المطالبة' })).toHaveCount(0);
    const disputes = api + '/support/disputes';
    const response = 'The listing owner provided a written response.';
    expect((await request.post(disputes + '/' + id + '/reply', { headers: outsider.headers, data: { text: response } })).status()).toBe(404);
    const respondent = await request.get(disputes, { headers: admin });
    expect((await respondent.json()).some((row: { id: string }) => row.id === id)).toBeTruthy();
    expect((await request.post(disputes + '/' + id + '/reply', { headers: admin, data: { text: response } })).status()).toBe(200);
    await expect(page.getByText(response, { exact: true })).toBeVisible({ timeout: 9_000 });
    expect((await request.post(disputes + '/' + id + '/reply', { headers: admin, data: { text: response } })).status()).toBe(409);
    const inbox = await request.get(api + '/notifications', { headers: guest.headers });
    const notices = await inbox.json();
    expect(notices.items.some((item: { kind: string }) => item.kind === 'DisputeResponse')).toBeTruthy();
    expect(await page.locator('body').evaluate(body => body.scrollWidth)).toBeLessThanOrEqual(360);
  } finally {
    await context.close();
  }
  const adminContext = await browser.newContext();
  try {
    const review = await adminContext.newPage();
    await login(review, { email: 'e2e-admin@example.test', password: process.env['RAGAB_E2E_ADMIN_PASSWORD']! });
    await review.goto('/support/desk?ticket=' + id);
    await review.getByLabel('المبلغ المقرّر بالجنيه').fill('125');
    await review.getByLabel('سبب القرار').fill('Approved in part based on the booking evidence.');
    await review.getByRole('button', { name: 'سجّل قرار المطالبة' }).click();
    await expect(page.getByText('Approved in part based on the booking evidence.')).toBeVisible({ timeout: 9_000 });
    await expect(page.getByText('تم تسجيل قرار المطالبة.', { exact: true })).toBeVisible();
    await expect(review.getByRole('button', { name: 'سجّل قرار المطالبة' })).toHaveCount(0);
    const financePath = api + '/finance/disputes/' + id + '/settlement';
    const proof = { amount: 125, reference: 'Fixture-' + randomUUID() };
    expect((await request.post(financePath, { headers: guest.headers, data: proof })).status()).toBe(403);
    expect((await request.post(financePath, { headers: admin, data: { ...proof, amount: 126 } })).status()).toBe(409);
    expect((await request.post(financePath, { headers: admin, data: proof })).status()).toBe(204);
    expect((await request.post(financePath, { headers: admin, data: proof })).status()).toBe(204);
    await expect(page.getByText('تم تسجيل تسوية التعويض.', { exact: true })).toBeVisible({ timeout: 9_000 });
  } finally {
    await adminContext.close();
  }
});
