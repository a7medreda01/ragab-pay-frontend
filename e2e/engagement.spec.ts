import { randomUUID } from 'node:crypto';
import { APIRequestContext, expect, Page, test } from '@playwright/test';

const api = 'http://127.0.0.1:5080/api/v1';
const admin = { email: 'e2e-admin@example.test', password: process.env['RAGAB_E2E_ADMIN_PASSWORD']! };
const auth = (token: string) => ({ Authorization: 'Bearer ' + token });

async function signup(request: APIRequestContext) {
  const account = { email: randomUUID() + '@example.test', password: 'Fixture!' + randomUUID() };
  const response = await request.post(api + '/auth/register', { data: { ...account,
    firstName: 'Engagement', lastName: 'Fixture', preferredLanguage: 'ar' } });
  expect(response.status()).toBe(201);
  return { ...account, headers: auth((await response.json()).accessToken) };
}

async function credentials(request: APIRequestContext, account: { email: string; password: string }) {
  const response = await request.post(api + '/auth/login', { data: account });
  expect(response.ok()).toBeTruthy();
  return auth((await response.json()).accessToken);
}

async function browserLogin(page: Page, account: { email: string; password: string }) {
  await page.goto('/account/login');
  await page.getByLabel('البريد الإلكتروني').fill(account.email);
  await page.getByLabel('كلمة المرور').fill(account.password);
  await page.getByRole('button', { name: 'تسجيل الدخول', exact: true }).click();
  await expect(page).toHaveURL(/\/$/);
}

test('host completes the seven-step mobile listing wizard and an admin can publish its draft', async ({ page, request }) => {
  test.setTimeout(90_000);
  await page.setViewportSize({ width: 320, height: 800 });
  const host = await signup(request);
  expect((await request.post(api + '/host/account/activate', { headers: host.headers })).status()).toBe(204);
  await browserLogin(page, host);
  await page.goto('/host');
  await page.getByRole('button', { name: 'إضافة إقامة' }).click();
  const next = page.getByRole('button', { name: 'الخطوة التالية' });
  const name = 'Mobile wizard ' + randomUUID().slice(0, 8);
  await next.click();
  await expect(page.getByRole('alert')).toContainText('راجع القيمة');
  await page.getByLabel('اسم الإقامة').fill(name);
  await next.click();
  await page.getByLabel('الوجهة').fill('Cairo');
  await next.click();
  await page.getByLabel('نوع الإقامة').selectOption('chalet');
  await next.click();
  await page.getByLabel('الوصف').fill('A published mobile wizard fixture for the catalog.');
  await next.click();
  await page.getByLabel('عدد الضيوف').fill('4');
  await next.click();
  await page.getByLabel('السعر لليلة بالجنيه').fill('1650');
  await next.click();
  await expect(page.getByRole('heading', { name: 'راجع بيانات الوحدة' })).toBeFocused();
  await expect(page.getByText('الخطوة 7 من 7')).toBeVisible();
  expect(await page.locator('body').evaluate(body => body.scrollWidth)).toBeLessThanOrEqual(320);
  await page.getByRole('button', { name: 'احفظ المسودة' }).click();
  const listing = page.getByRole('article').filter({ has: page.getByRole('heading', { name }) });
  await expect(listing.getByText(/مسودة/)).toBeVisible();
  const hostToken = await credentials(request, host);
  const own = await request.get(api + '/host/listings', { headers: hostToken });
  const row = (await own.json()).find((item: { name: string }) => item.name === name);
  expect((await request.get(api + '/listings/' + row.id)).status()).toBe(404);
  expect((await request.put(api + '/host/listings/' + row.id + '/publication', { headers: hostToken, data: true })).ok()).toBeTruthy();
  expect((await request.put(api + '/admin/listings/' + row.id + '/publication', {
    headers: await credentials(request, admin), data: true,
  })).ok()).toBeTruthy();
  expect((await request.get(api + '/listings/' + row.id)).ok()).toBeTruthy();
});

test('a saved stay survives another mobile session and remains private to its account', async ({ page, browser, request }) => {
  const guest = await signup(request);
  const other = await signup(request);
  const listing = 'dev-capital-family';
  await page.setViewportSize({ width: 360, height: 800 });
  await browserLogin(page, guest);
  await page.goto('/stay/' + listing);
  const save = page.getByRole('button', { name: 'حفظ في المفضلة' });
  await save.click();
  await expect(save).toHaveAttribute('aria-pressed', 'true');
  const separate = await browser.newContext({ viewport: { width: 390, height: 844 } });
  try {
    const phone = await separate.newPage();
    await browserLogin(phone, guest);
    const nav = phone.getByRole('navigation', { name: 'التنقل الرئيسي' });
    await expect(nav).toBeVisible();
    await nav.getByRole('link', { name: 'المفضلة' }).click();
    await expect(phone.getByRole('heading', { name: 'شقة عائلية واسعة' })).toBeVisible();
    const outsider = await request.get(api + '/favorites/ids', { headers: other.headers });
    expect(await outsider.json()).toEqual([]);
    await phone.getByRole('button', { name: 'احذف من المفضلة' }).click();
    await expect(phone.getByText('لسه مفيش إقامات محفوظة.')).toBeVisible();
  } finally { await separate.close(); }
});

test('admin publishes a translation override and can restore the built-in text', async ({ page, request }) => {
  const guest = await signup(request);
  const adminToken = await credentials(request, admin);
  const url = api + '/translations/ar/favorites.empty';
  const history = await request.get(url + '/history', { headers: adminToken });
  expect(history.ok()).toBeTruthy();
  const base = (await history.json())[0]?.version ?? 0;
  const text = 'المفضلة فاضية لسه';
  expect((await request.put(url, { headers: guest.headers, data: { version: base, text } })).status()).toBe(403);
  const saved = await request.put(url, { headers: adminToken, data: { version: base, text } });
  expect(saved.ok()).toBeTruthy();
  const { version } = await saved.json();
  try {
    const stale = await request.put(url, { headers: adminToken, data: { version: base, text: 'قديم' } });
    expect(stale.status()).toBe(409);
    await browserLogin(page, guest);
    await page.goto('/favorites');
    await expect(page.getByText(text, { exact: true })).toBeVisible();
  } finally {
    expect((await request.put(url, { headers: adminToken, data: { version, text: null } })).ok()).toBeTruthy();
  }
  const published = await (await request.get(api + '/translations/ar')).json();
  expect(published['favorites.empty']).toBeUndefined();
});

test('company contract locks accommodation nights and issues private prorated invoices', async ({ request, page }) => {
  test.setTimeout(75_000);
  const company = await signup(request);
  const outsider = await signup(request);
  const adminToken = await credentials(request, admin);
  const companyUrl = api + '/corporate/contracts';
  const staffUrl = api + '/finance/corporate/contracts';
  const offset = ({ chromium: 100, firefox: 150, webkit: 200 })[test.info().project.name] ?? 250;
  const date = (days: number) => new Date(Date.now() + days * 86_400_000).toISOString().slice(0, 10);
  const input = { requestId: randomUUID(), companyEmail: company.email, companyName: 'Company fixture',
    listingId: 'dev-zayed-corporate', start: date(offset), end: date(offset + 35), workers: 2,
    monthlyRate: 30000, monthlyTax: 3000 };
  const create = await request.post(staffUrl, { headers: adminToken, data: input });
  expect(create.ok(), await create.text()).toBeTruthy();
  const contract = await create.json();
  expect(contract.invoices.length).toBeGreaterThan(1);
  expect(contract.invoices[0].from).toBe(input.start);
  expect(contract.invoices.at(-1).throughExclusive).toBe(input.end);
  expect((await request.post(staffUrl, { headers: adminToken, data: { ...input, requestId: randomUUID() } })).status()).toBe(409);
  expect((await request.get(companyUrl + '/' + contract.id, { headers: outsider.headers })).status()).toBe(404);
  expect((await request.get(api + '/admin/bookings', { headers: outsider.headers })).status()).toBe(403);
  const rows = await request.get(api + '/admin/bookings', { headers: adminToken, params: { bookingId: contract.id } });
  expect((await rows.json())[0].status).toBe('Corporate');
  const invoice = contract.invoices[0];
  const payment = staffUrl + '/' + contract.id + '/invoices/' + invoice.id + '/payment';
  const reference = 'TEST-' + randomUUID();
  expect((await request.post(payment, { headers: adminToken, data: { reference, amount: 1 } })).status()).toBe(409);
  expect((await request.post(payment, {
    headers: adminToken, data: { reference, amount: Math.round((invoice.net + invoice.tax) * 100) / 100 },
  })).status()).toBe(204);
  await page.setViewportSize({ width: 360, height: 800 });
  await browserLogin(page, company);
  await page.goto('/corporate/contracts');
  await page.getByRole('button', { name: /Company fixture/ }).click();
  await expect(page.getByRole('heading', { name: 'الفواتير الشهرية' })).toBeVisible();
  await page.getByRole('main').locator('summary').first().click();
  await expect(page.getByText('تم تسجيل السداد', { exact: true })).toBeVisible();
  expect(await page.locator('body').evaluate(body => body.scrollWidth)).toBeLessThanOrEqual(360);
});

test('experience group booking reserves the whole session, pays in simulation and redeems an owner-only voucher',
  async ({ request, page }) => {
    test.setTimeout(95_000);
    const host = await signup(request);
    const guest = await signup(request);
    const other = await signup(request);
    const adminToken = await credentials(request, admin);
    expect((await request.post(api + '/host/account/activate', { headers: host.headers })).status()).toBe(204);
    const hostToken = await credentials(request, host);
    const draft = await request.post(api + '/host/experiences', { headers: hostToken, data: {
      title: 'Private boat fixture', description: 'A private boat trip for the simulated booking case.',
      location: 'Cairo', pricing: 'Group', category: 'marine', unitPrice: 1500, durationMinutes: 90,
    } });
    expect(draft.ok(), await draft.text()).toBeTruthy();
    const { id: activity } = await draft.json();
    const hostSite = api + '/host/experiences/' + activity;
    const start = new Date(Date.now() + 23 * 60_000);
    const local = new Intl.DateTimeFormat('en-CA', {
      timeZone: 'Africa/Cairo', year: 'numeric', month: '2-digit', day: '2-digit',
      hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
    }).formatToParts(start);
    const part = (name: string) => local.find(item => item.type === name)?.value;
    const insert = await request.post(hostSite + '/schedule', { headers: hostToken, data: {
      date: [part('year'), part('month'), part('day')].join('-'), time: part('hour') + ':' + part('minute') + ':00',
      capacity: 3, specialPrice: 1400,
    } });
    expect(insert.status(), await insert.text()).toBe(204);
    const site = api + '/experiences/' + activity;
    expect((await request.get(site + '/schedule')).status()).toBe(404);
    expect((await request.put(hostSite + '/publication', { headers: hostToken, data: true })).ok()).toBeTruthy();
    expect((await request.put(api + '/admin/experiences/' + activity + '/publication', { headers: adminToken, data: true })).ok()).toBeTruthy();
    const [slot] = await (await request.get(site + '/schedule')).json();
    const quote = await (await request.get(site + '/quote', { params: { slot: slot.id, attendees: 2 } })).json();
    expect(quote.subtotal).toBe(1400);
    const reservation = { id: randomUUID(), slot: slot.id, attendees: 2, expectedTotal: quote.total };
    expect((await request.post(site + '/reserve', { headers: guest.headers, data: reservation })).ok()).toBeTruthy();
    expect((await request.post(site + '/reserve', { headers: other.headers, data: { ...reservation, id: randomUUID(), attendees: 1 } })).status()).toBe(409);
    await page.setViewportSize({ width: 390, height: 844 });
    await browserLogin(page, guest);
    await page.goto('/experiences/reservations');
    await page.getByRole('button', { name: 'محاكاة الدفع' }).click();
    await expect(page.getByText('الحجز مؤكد', { exact: true })).toBeVisible();
    const mine = await (await request.get(api + '/experiences/reservations', { headers: guest.headers })).json();
    expect(mine[0].voucherCode).toMatch(/^[0-9A-F]{32}$/);
    expect(await (await request.get(api + '/experiences/reservations', { headers: other.headers })).json()).toEqual([]);
    const voucher = api + '/host/experiences/voucher';
    const data = { code: mine[0].voucherCode };
    expect((await request.post(voucher, { headers: adminToken, data })).status()).toBe(404);
    const checked = await request.post(voucher, { headers: hostToken, data });
    expect(checked.ok(), await checked.text()).toBeTruthy();
    const earnings = await (await request.get(api + '/host/earnings', { headers: hostToken })).json();
    expect(earnings).toContainEqual({ simulation: true, held: 1260, released: 0, currency: 'EGP' });
  });
