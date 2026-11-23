import { expect, test } from '@playwright/test';

test('catalog exposes later pages and applies ordered price ranges on mobile', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/');
  await expect(page.locator('.card').first()).toBeVisible();
  await expect(page.getByRole('button', { name: /إضافة التواريخ/ })).toBeVisible();
  await expect(page.getByLabel('الضيوف', { exact: true })).toBeVisible();
  const original = await page.locator('.card').evaluateAll(cards => cards.map(card => card.getAttribute('href')));
  const pages = page.getByRole('navigation', { name: 'صفحات الإقامات' });
  await pages.getByRole('button', { name: 'التالي', exact: true }).click();
  await expect(pages.getByRole('status')).toContainText('صفحة 2');
  await expect(page.locator('.card').first()).toBeVisible();
  const next = await page.locator('.card').evaluateAll(cards => cards.map(card => card.getAttribute('href')));
  expect(next.length).toBeGreaterThan(0);
  expect(next.filter(id => original.includes(id))).toEqual([]);

  await page.locator('.refine summary').click();
  await page.getByLabel('أقل سعر لليلة (ج.م.)').fill('5000');
  await page.getByLabel('أعلى سعر لليلة (ج.م.)').fill('7000');
  await page.getByLabel('ترتيب النتائج').selectOption('price_desc');
  const response = page.waitForResponse(r => r.url().includes('/api/v1/listings?') && r.url().includes('minimumPrice=5000'));
  await page.getByRole('button', { name: 'تطبيق الفلاتر' }).click();
  const data = await (await response).json();
  expect(data.page).toBe(1);
  expect(data.items.length).toBeGreaterThan(0);
  expect(data.items.every((item: { nightlyRate: number }) => item.nightlyRate >= 5000 && item.nightlyRate <= 7000)).toBe(true);
  const prices = data.items.map((item: { nightlyRate: number }) => item.nightlyRate);
  expect(prices).toEqual([...prices].sort((a, b) => b - a));
  await expect(page.locator('.card')).toHaveCount(data.items.length);
  expect(await page.locator('.card').evaluateAll(cards => cards.map(card => card.getAttribute('href'))))
    .toEqual(data.items.map((item: { id: string }) => '/stay/' + item.id));
  await page.getByLabel('أقل سعر لليلة (ج.م.)').fill('8000');
  await page.getByRole('button', { name: 'تطبيق الفلاتر' }).click();
  await expect(page.getByRole('alert')).toContainText('أدخل نطاق سعر صحيحًا.');
});

test('English mobile search keeps the guest placeholder readable', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/');
  await page.getByRole('button', { name: 'تغيير اللغة · English' }).click();
  await expect(page.locator('html')).toHaveAttribute('dir', 'ltr');
  const guestInput = page.getByPlaceholder('Add guests');
  await expect(guestInput).toBeVisible();
  const width = await guestInput.evaluate(element => element.getBoundingClientRect().width);
  expect(width).toBeGreaterThanOrEqual(100);
  await expect(page.getByRole('button', { name: 'Switch language · العربية' })).toBeVisible();
});

test('mobile search uses a rounded focus treatment without a square input outline', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/');
  await page.waitForLoadState('networkidle');
  const form = page.locator('.search:visible').first();
  const input = form.getByRole('searchbox');
  await input.click();
  await expect(input).toBeFocused();
  expect(await input.evaluate(element => getComputedStyle(element).outlineStyle)).toBe('none');
  expect(await form.evaluate(element => getComputedStyle(element).borderRadius)).not.toBe('0px');
  expect(await form.evaluate(element => getComputedStyle(element).outlineStyle)).toBe('solid');
});
