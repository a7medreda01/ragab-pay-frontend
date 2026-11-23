import { randomUUID } from 'node:crypto';
import { expect, test } from '@playwright/test';

test('finance can open both queues from the mobile account page', async ({ page, request }) => {
  const api = 'http://127.0.0.1:5080/api/v1';
  const email = 'finance-' + randomUUID() + '@example.test';
  const password = 'Finance!' + randomUUID();
  const signup = await request.post(api + '/auth/register', {
    data: { email, password, firstName: 'Finance', lastName: 'Fixture', preferredLanguage: 'ar' },
  });
  expect(signup.status()).toBe(201);
  const { userId } = await signup.json();
  const login = await request.post(api + '/auth/login', {
    data: { email: 'e2e-admin@example.test', password: process.env['RAGAB_E2E_ADMIN_PASSWORD'] },
  });
  expect(login.ok()).toBeTruthy();
  const role = await request.post(api + '/admin/users/' + userId + '/roles', {
    headers: { Authorization: 'Bearer ' + (await login.json()).accessToken }, data: { role: 'Finance' },
  });
  expect(role.status()).toBe(204);

  await page.setViewportSize({ width: 360, height: 800 });
  await page.goto('/account/login');
  await page.getByLabel('البريد الإلكتروني').fill(email);
  await page.getByLabel('كلمة المرور').fill(password);
  await page.getByRole('button', { name: 'تسجيل الدخول', exact: true }).click();
  await expect(page).toHaveURL(/\/$/);
  await page.getByRole('link', { name: 'حسابي', exact: true }).click();
  await page.getByRole('link', { name: 'طلبات الاسترداد' }).click();
  await expect(page.getByRole('heading', { name: 'طلبات الاسترداد' })).toBeVisible();
  await expect(page.getByText('مفيش طلبات استرداد معلقة.')).toBeVisible();
  await page.goBack();
  await page.getByRole('link', { name: 'طلبات صرف المستحقات' }).click();
  await expect(page.getByRole('heading', { name: 'طلبات صرف المستحقات' })).toBeVisible();
  await expect(page.getByText('مفيش طلبات صرف مفتوحة.')).toBeVisible();
  await page.goBack();
  await page.getByRole('link', { name: 'مراجعة المدفوعات' }).click();
  await expect(page.getByRole('heading', { name: 'مراجعة المدفوعات' })).toBeVisible();
  await expect(page.getByText('استعلام Paymob التجريبي غير مفعّل.')).toBeVisible();
  expect(await page.locator('body').evaluate(body => body.scrollWidth)).toBeLessThanOrEqual(360);
});
