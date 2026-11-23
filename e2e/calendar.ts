import { expect, type Page } from '@playwright/test';

/** Select through the visible calendar, including month navigation; never set hidden form values. */
export async function chooseDate(page: Page, label: string, date: string): Promise<void> {
  await page.getByRole('button', { name: new RegExp('^' + label + ' · ') }).click();
  const dialog = page.getByRole('dialog', { name: label, exact: true });
  await expect(dialog).toBeVisible();
  for (let month = 0; month < 24; month++) {
    const day = dialog.locator(`button[data-date="${date}"]`);
    if (await day.count()) {
      await day.click();
      await expect(dialog).not.toBeVisible();
      return;
    }
    const first = await dialog.locator('button[data-date]').first().getAttribute('data-date');
    await dialog.locator(date < first! ? '.previous' : '.next').click();
  }
  throw new Error(`Calendar could not reach ${date}`);
}
