import { expect, test } from '@playwright/test';

test('home sections stay on the home route and the stay link focuses its map pin', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.route('https://tile.openstreetmap.org/**', route => route.abort());
  await page.goto('/');
  const tabs = page.getByRole('navigation', { name: 'خيارات الاستكشاف' });
  await tabs.getByRole('link', { name: 'التجارب' }).click();
  await expect(page).toHaveURL(url => url.pathname === '/' && url.searchParams.get('view') === 'experiences');
  await expect(page.getByRole('heading', { name: 'التجارب والخدمات' })).toBeVisible();
  await expect(page.getByRole('searchbox')).toBeVisible();

  await tabs.getByRole('link', { name: 'الخريطة' }).click();
  await expect(page).toHaveURL(url => url.pathname === '/' && url.searchParams.get('view') === 'map');
  await expect(page.locator('app-region-map .leaflet-container')).toBeVisible();
  await tabs.getByRole('link', { name: 'الإقامات' }).click();
  await expect(page.locator('.card').first()).toBeVisible();

  await page.goto('/stay/dev-capital-family');
  const section = page.locator('#stay-location');
  await expect(section.getByRole('heading', { name: 'العاصمة الإدارية' })).toBeVisible();
  await section.scrollIntoViewIfNeeded();
  await expect(section.locator('.regional-pin')).toBeVisible();
  await section.getByRole('link', { name: 'شوف موقع الوحدة على الخريطة' }).click();
  await expect(page).toHaveURL(url => url.pathname === '/' && url.searchParams.get('region') === 'new-capital' &&
    url.searchParams.get('listing') === 'dev-capital-family');
  await expect(page.locator('.regional-pin-focused')).toBeVisible();
  const marker = page.locator('.region-pin-name.regional-pin-focused');
  await expect(marker).toHaveText('شقة عائلية واسعة');
  await marker.click();
  const stay = page.getByRole('dialog', { name: 'شقة عائلية واسعة' });
  await expect(stay).toBeVisible();
  await expect(page).toHaveURL(url => url.searchParams.get('listing') === 'dev-capital-family');
  await stay.getByRole('button', { name: 'إغلاق التفاصيل' }).click();
  await expect(stay).toBeHidden();
  await page.reload();
  await expect(page.locator('.regional-pin-focused')).toBeVisible();
});

test('the map displays only the selected region and opens clustered pins', async ({ page }) => {
  await page.route('https://tile.openstreetmap.org/**', route => route.abort());
  await page.goto('/map');
  const region = page.getByLabel('المنطقة', { exact: true });
  await region.selectOption('north-coast');
  await expect(page.getByRole('link', { name: 'شاليه بإطلالة على البحر' })).toBeVisible();
  await expect(page.getByRole('link', { name: 'شقة أنيقة في الزمالك' })).toHaveCount(0);
  const cluster = page.locator('.regional-cluster').first();
  await expect(cluster).toBeVisible();
  await cluster.click();
  const name = page.locator('.region-pin-options button').first();
  const stayName = await name.textContent();
  await name.click();
  const stay = page.getByRole('dialog', { name: stayName! });
  await expect(stay).toBeVisible();
  await expect(page).toHaveURL(url => url.pathname === '/map' && url.searchParams.get('region') === 'north-coast');
  await stay.getByRole('button', { name: 'إغلاق التفاصيل' }).click();

  await region.selectOption('zamalek');
  await expect(page.getByRole('link', { name: 'شقة أنيقة في الزمالك' })).toBeVisible();
  await expect(page.getByRole('link', { name: 'شاليه بإطلالة على البحر' })).toHaveCount(0);
  await expect(page).toHaveURL(/region=zamalek/);
});

test('map tabs and filters have rounded focus and control styling', async ({ page }) => {
  await page.setViewportSize({ width: 768, height: 900 });
  await page.goto('/');
  const mapTab = page.locator('.discovery-tabs:visible').getByRole('link', { name: 'الخريطة' }).first();
  await mapTab.focus();
  expect(await mapTab.evaluate(element => getComputedStyle(element).outlineStyle)).toBe('none');
  expect(await mapTab.evaluate(element => getComputedStyle(element).borderTopLeftRadius)).not.toBe('0px');
  await mapTab.click();
  const region = page.getByLabel('المنطقة').first();
  await expect(region).toBeVisible();
  expect(await region.evaluate(element => getComputedStyle(element).borderRadius)).not.toBe('0px');
  expect(await region.evaluate(element => getComputedStyle(element).minHeight)).toBe('50px');
  const category = page.getByLabel('نوع الإقامة').first();
  await expect(category).toBeVisible();
});
