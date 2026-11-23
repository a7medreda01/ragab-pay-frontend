import { expect, test, type Page } from '@playwright/test';
import { randomUUID } from 'node:crypto';

const openFirstListing = async (page: Page) => {
  if ((page.viewportSize()?.width ?? 1280) > 560) {
    await page.setViewportSize({ width: 390, height: 844 });
  }
  await page.goto('/');
  const firstCard = page.locator('.card').first();
  await expect(firstCard).toBeVisible();
  await firstCard.click();
  const dialog = page.getByRole('dialog');
  await expect(dialog).toBeVisible();
  return { dialog, firstCard };
};

test('desktop cards open the stay page and show gallery photos and aggregate reviews', async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto('/');
  const card = page.locator('.card').first();
  const path = await card.getAttribute('href');
  expect(path).toMatch(/^\/stay\//);
  await card.click();
  await expect(page).toHaveURL(url => url.pathname === path);
  await expect(page.getByRole('dialog')).toHaveCount(0);
  await expect(page.locator('.booking-card')).toBeVisible();

  await page.goto('/stay/dev-capital-family');
  await expect(page.locator('.photo-tile')).toHaveCount(5);
  await page.getByRole('button', { name: 'إظهار كل الصور' }).click();
  const gallery = page.getByRole('dialog', { name: 'الصور' });
  await expect(gallery.getByRole('img', { name: 'صورة 1 من 5' })).toBeVisible();
  await gallery.getByRole('button', { name: 'التالي' }).click();
  await expect(gallery.getByRole('img', { name: 'صورة 2 من 5' })).toBeVisible();
  await page.keyboard.press('Escape');

  await page.locator('.detail-nav').getByRole('link', { name: 'تقييمات الإقامة' }).click();
  await expect(page).toHaveURL(url => url.pathname === '/stay/dev-capital-family' && url.hash === '#stay-reviews');
  const reviews = page.getByRole('region', { name: 'تقييمات الإقامة' });
  await expect(reviews.locator('.review-overview')).toContainText('12 تقييم');
  const criterion = reviews.getByRole('button', { name: /^النظافة / });
  const [filtered] = await Promise.all([
    page.waitForResponse(response => response.url().includes('/reviews?') &&
      new URL(response.url()).searchParams.get('criterion') === 'cleanliness'),
    criterion.click(),
  ]);
  expect(filtered.ok()).toBe(true);
  const data = await filtered.json();
  expect(data.items.every((item: { cleanliness: number }) => item.cleanliness === 5)).toBe(true);
  await expect(criterion).toHaveAttribute('aria-pressed', 'true');
  await expect(reviews.locator('.review-list article')).toHaveCount(4);
  await reviews.getByRole('link', { name: 'عرض المزيد من تقييمات الإقامة' }).click();
  await expect(page).toHaveURL(url => url.pathname === '/stay/dev-capital-family/reviews' &&
    url.searchParams.get('criterion') === 'cleanliness');
  await expect(page.locator('.review-list article')).toHaveCount(10);
});

test('mobile stay previews link to the complete amenities and description pages', async ({ page }) => {
  const description = ['وصف طويل للإقامة. '.repeat(24).trim(), 'نهاية الوصف الكامل مع تفاصيل الوصول.'].join('\n\n');
  await page.setViewportSize({ width: 390, height: 844 });
  await page.route('**/api/v1/listings/dev-capital-family?*', async route => {
    const response = await route.fetch();
    await route.fulfill({ response, json: { ...await response.json(), description } });
  });
  await page.goto('/stay/dev-capital-family');
  await expect(page.locator('.amenities li')).toHaveCount(6);
  await expect(page.locator('.amenities li app-icon')).toHaveCount(6);
  await page.getByRole('link', { name: 'عرض المزيد من مميزات الوحدة' }).click();
  await expect(page).toHaveURL(/\/stay\/dev-capital-family\/amenities$/);
  await expect(page.locator('.amenities li')).toHaveCount(8);

  await page.getByRole('link', { name: 'الرجوع للإقامة' }).click();
  await expect(page.locator('app-listing-description p')).not.toContainText('نهاية الوصف الكامل');
  await page.getByRole('link', { name: 'عرض المزيد عن الإقامة' }).click();
  await expect(page).toHaveURL(/\/stay\/dev-capital-family\/about$/);
  await expect(page.locator('app-listing-description p')).toContainText('نهاية الوصف الكامل');
});

test('mobile navigation compacts on scroll and reveals private tabs after sign-in', async ({ page, request }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/');
  const nav = page.locator('.mobile-nav');
  await expect(nav.getByRole('link', { name: 'حجوزاتي' })).toHaveCount(0);
  await expect(nav.getByRole('link', { name: 'الرسائل' })).toHaveCount(0);

  await nav.getByRole('link', { name: 'مساعد AI' }).click();
  await expect(page.getByRole('heading', { name: 'مساعد AI' })).toBeVisible();
  await expect(page.getByText('تحت التطوير', { exact: true })).toBeVisible();
  await nav.getByRole('link', { name: 'استكشف' }).click();
  await expect(page.locator('.card').first()).toBeVisible();
  await page.evaluate(() => window.scrollTo(0, 300));
  await expect(nav).toHaveClass(/compact/);
  await page.evaluate(() => window.scrollTo(0, 0));
  await expect(nav).not.toHaveClass(/compact/);

  const email = `navigation-${randomUUID()}@example.test`;
  const password = `Navigation!${randomUUID()}`;
  const signup = await request.post('http://127.0.0.1:5080/api/v1/auth/register', {
    data: { email, password, firstName: 'Guest', lastName: 'Fixture', preferredLanguage: 'ar' },
  });
  expect(signup.status()).toBe(201);
  await nav.getByRole('link', { name: 'حسابي' }).click();
  await page.locator('#account-email').fill(email);
  await page.locator('#account-password').fill(password);
  await page.getByRole('main').getByRole('button', { name: 'تسجيل الدخول', exact: true }).click();
  await expect(nav.getByRole('link', { name: 'حجوزاتي' })).toBeVisible();
  await expect(nav.getByRole('link', { name: 'الرسائل' })).toBeVisible();
});

test('desktop search shows date controls and applies the guest count', async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto('/');
  await page.getByRole('button', { name: /إضافة التواريخ/ }).click();
  await expect(page.getByRole('button', { name: /^الوصول ·/ })).toBeVisible();
  await expect(page.getByRole('button', { name: /^المغادرة ·/ })).toBeVisible();
  await page.getByRole('spinbutton', { name: 'الضيوف' }).fill('9');
  const [results] = await Promise.all([
    page.waitForResponse(response => new URL(response.url()).searchParams.get('guests') === '9'),
    page.getByRole('button', { name: 'ابحث عن وجهة أو إقامة' }).click(),
  ]);
  expect(results.ok()).toBe(true);
  expect((await results.json()).items.every((item: { guests: number }) => item.guests >= 9)).toBe(true);
});

test('catalog fits the required viewport widths without horizontal overflow', async ({ page }) => {
  await page.goto('/');
  await expect(page.locator('.card').first()).toBeVisible();

  for (const width of [320, 360, 390, 430, 768, 1024, 1280]) {
    await page.setViewportSize({ width, height: 900 });
    const documentWidth = await page.evaluate(() => document.documentElement.scrollWidth);
    expect(documentWidth, `horizontal overflow at ${width}px`).toBeLessThanOrEqual(width);
    await expect(page.locator('.grid')).toBeVisible();
  }
});

test('destination search applies a server-side filter', async ({ page }) => {
  await page.goto('/');
  await expect(page.locator('.card').first()).toBeVisible();
  const search = page.getByRole('searchbox');
  await search.fill('الساحل الشمالي');
  await search.press('Enter');
  await page.getByRole('button', { name: 'شاليه', exact: true }).click();
  await expect(page.locator('.card')).toHaveCount(1);
  await expect(page.locator('.card').first()).toContainText('شاليه بإطلالة على البحر');
});

test('language switch updates copy and RTL direction', async ({ page }) => {
  await page.goto('/');
  await page.getByRole('button', { name: 'تغيير اللغة' }).click();
  await expect(page.getByRole('heading', { name: 'Your next stay starts here' })).toBeVisible();
  await expect(page.locator('html')).toHaveAttribute('dir', 'ltr');
});

test('details dialog closes with X', async ({ page }) => {
  const { dialog } = await openFirstListing(page);
  await dialog.getByRole('button', { name: 'إغلاق التفاصيل' }).click();
  await expect(dialog).not.toBeVisible();
});

test('details dialog closes with Escape', async ({ page }) => {
  const { dialog } = await openFirstListing(page);
  await page.keyboard.press('Escape');
  await expect(dialog).not.toBeVisible();
});

test('details dialog closes when the backdrop is clicked', async ({ page }) => {
  const { dialog } = await openFirstListing(page);
  await page.mouse.click(1, 1);
  await expect(dialog).not.toBeVisible();
});

test('details sheet follows a downward pointer drag and closes', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  const { dialog } = await openFirstListing(page);
  const handle = page.locator('.handle');
  const bounds = await handle.boundingBox();
  expect(bounds).not.toBeNull();
  const x = bounds!.x + bounds!.width / 2;
  const y = bounds!.y + bounds!.height / 2;
  await page.mouse.move(x, y);
  await page.mouse.down();
  await page.mouse.move(x, y + 125, { steps: 8 });
  await page.mouse.up();
  await expect(dialog).not.toBeVisible();
});

test('scrolling details content does not dismiss the sheet', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 640 });
  const { dialog } = await openFirstListing(page);
  await page.locator('.content').hover();
  await page.mouse.wheel(0, 280);
  await expect(dialog).toBeVisible();
});

test('a guest can request a price from the mobile details sheet', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  const { dialog } = await openFirstListing(page);
  await dialog.getByRole('button', { name: 'اختار التواريخ' }).click();

  const today = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Africa/Cairo', year: 'numeric', month: '2-digit', day: '2-digit',
  }).format(new Date());
  const futureDate = (days: number) => new Date(Date.parse(today + 'T00:00:00Z') + days * 86_400_000)
    .toISOString().slice(0, 10);

  async function chooseDate(label: string, initial: string, date: string) {
    await dialog.getByRole('button', { name: new RegExp('^' + label + ' ·') }).click();
    const calendar = page.getByRole('dialog', { name: label, exact: true });
    if (initial.slice(0, 7) !== date.slice(0, 7)) {
      await calendar.getByRole('button', { name: 'الشهر التالي' }).click();
    }
    await calendar.locator(`button[data-date="${date}"]`).click();
    await expect(calendar).not.toBeVisible();
  }

  await chooseDate('الوصول', today, futureDate(14));
  await chooseDate('المغادرة', futureDate(15), futureDate(16));
  await dialog.getByRole('button', { name: 'احسب السعر' }).click();

  await expect(dialog.getByRole('status').filter({ hasText: 'الإجمالي' })).toBeVisible();
});
