import { randomUUID } from 'node:crypto';
import { expect, test } from '@playwright/test';

test('admin grants and revokes Finance, invalidating the old token and recording both actions', async ({ page, request, browser }) => {
  test.setTimeout(60_000);
  const api = 'http://127.0.0.1:5080/api/v1';
  const email = 'role-' + randomUUID() + '@example.test';
  const password = 'Role!' + randomUUID();
  const adminPassword = process.env['RAGAB_E2E_ADMIN_PASSWORD']!;
  const signup = await request.post(api + '/auth/register', {
    data: { email, password, firstName: 'Role', lastName: 'Fixture', preferredLanguage: 'ar' },
  });
  expect(signup.status()).toBe(201);
  const { userId, accessToken: oldGuestToken } = await signup.json();
  const bearer = (token: string) => ({ Authorization: 'Bearer ' + token });
  const login = async (account: string, secret: string) => {
    const response = await request.post(api + '/auth/login', { data: { email: account, password: secret } });
    expect(response.ok()).toBeTruthy();
    return response.json();
  };
  const admin = await login('e2e-admin@example.test', adminPassword);
  expect((await request.get(api + '/admin/users', { headers: bearer(oldGuestToken) })).status()).toBe(403);

  await page.setViewportSize({ width: 360, height: 850 });
  await page.goto('/account/login');
  await page.getByLabel('البريد الإلكتروني').fill('e2e-admin@example.test');
  await page.getByLabel('كلمة المرور').fill(adminPassword);
  await page.getByRole('button', { name: 'تسجيل الدخول', exact: true }).click();
  await expect(page).toHaveURL(/\/$/);
  await page.goto('/admin');
  await page.getByRole('link', { name: 'المستخدمون والأدوار' }).click();
  await page.getByLabel('البحث بالاسم أو البريد أو معرّف المستخدم').fill(email);
  await page.getByRole('button', { name: 'ابحث', exact: true }).click();
  const card = page.getByRole('article').filter({ hasText: new RegExp(email, 'i') });
  await card.getByRole('button', { name: 'منح مالية', exact: true }).click();
  await expect(card.getByRole('button', { name: 'إلغاء دور مالية' })).toBeVisible();
  expect((await request.get(api + '/auth/me', { headers: bearer(oldGuestToken) })).status()).toBe(401);
  const finance = await login(email, password);
  expect((await request.get(api + '/finance/refunds', { headers: bearer(finance.accessToken) })).status()).toBe(200);
  expect((await request.get(api + '/admin/users/role-audit', { headers: bearer(finance.accessToken) })).status()).toBe(403);
  const targetRole = api + '/admin/users/' + userId + '/roles';
  expect((await request.post(targetRole, { headers: bearer(admin.accessToken), data: { role: 'Finance' } })).status()).toBe(204);

  const financeContext = await browser.newContext();
  try {
    const financePage = await financeContext.newPage();
    await financePage.goto('/account/login');
    await financePage.getByLabel('البريد الإلكتروني').fill(email);
    await financePage.getByLabel('كلمة المرور').fill(password);
    await financePage.getByRole('button', { name: 'تسجيل الدخول', exact: true }).click();
    await expect(financePage).toHaveURL(/\/$/);
    await financePage.goto('/finance/payments');
    await expect(financePage.getByText('استعلام Paymob التجريبي غير مفعّل.')).toBeVisible();
    await card.getByRole('button', { name: 'إلغاء دور مالية' }).click();
    await expect(card.getByRole('button', { name: 'منح مالية', exact: true })).toBeVisible();
    const sessionRefresh = financePage.waitForResponse(response =>
      response.url().endsWith('/api/v1/auth/refresh') && response.ok());
    const denied = financePage.waitForResponse(response =>
      response.url().includes('/api/v1/finance/payment-review') && response.status() === 403);
    await financePage.getByRole('button', { name: 'حاول تاني' }).click();
    await Promise.all([sessionRefresh, denied]);
    await financePage.locator('.account-menu summary').click();
    await financePage.locator('.account-menu').getByRole('link', { name: 'حسابي', exact: true }).click();
    await expect(financePage.getByRole('link', { name: 'مراجعة المدفوعات' })).toHaveCount(0);
  } finally {
    await financeContext.close();
  }
  expect((await request.get(api + '/finance/refunds', { headers: bearer(finance.accessToken) })).status()).toBe(401);
  const refreshed = await login(email, password);
  expect((await request.get(api + '/finance/refunds', { headers: bearer(refreshed.accessToken) })).status()).toBe(403);
  const audit = await request.get(api + '/admin/users/role-audit', { headers: bearer(admin.accessToken), params: { userId } });
  expect(audit.ok()).toBeTruthy();
  const events = await audit.json();
  expect(events.map((entry: { action: string }) => entry.action)).toEqual(['Revoked', 'Granted']);
  expect(events.every((entry: { actorId: string }) => entry.actorId === admin.userId)).toBeTruthy();
  expect(await page.locator('body').evaluate(body => body.scrollWidth)).toBeLessThanOrEqual(360);
});
