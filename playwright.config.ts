import { defineConfig, devices } from '@playwright/test';
import path from 'node:path';
import { randomBytes } from 'node:crypto';
import os from 'node:os';

const workspaceRoot = path.resolve(__dirname, '..');
const e2eSigningKey = randomBytes(48).toString('hex');
process.env['RAGAB_E2E_ADMIN_PASSWORD'] ??= randomBytes(32).toString('hex');
const e2eDatabase = 'RagabPayOfferE2E_' + randomBytes(5).toString('hex');

export default defineConfig({
  testDir: './e2e',
  fullyParallel: false,
  workers: 1,
  reporter: 'list',
  use: {
    baseURL: 'http://127.0.0.1:4200',
    trace: 'retain-on-failure',
  },
  projects: [
    { name: 'chromium', use: { ...devices['Desktop Chrome'] } },
    { name: 'firefox', use: { ...devices['Desktop Firefox'] } },
    { name: 'webkit', use: { ...devices['Desktop Safari'] } },
  ],
  webServer: [
    {
      command: 'dotnet run --no-build --no-restore --project "Templet 3-tire Backend/AppPL" --no-launch-profile -- --urls http://127.0.0.1:5080',
      cwd: workspaceRoot,
      url: 'http://127.0.0.1:5080/health',
      reuseExistingServer: false,
      timeout: 120_000,
      env: {
        ASPNETCORE_ENVIRONMENT: 'Development',
        ConnectionStrings__RagabPay: `Server=localhost;Database=${e2eDatabase};Trusted_Connection=True;Encrypt=False;TrustServerCertificate=True;MultipleActiveResultSets=true`,
        Media__PrivateDirectory: path.join(os.tmpdir(), e2eDatabase),
        Authentication__Jwt__SigningKey: e2eSigningKey,
        Authentication__Jwt__Issuer: 'ragab-pay-playwright',
        Authentication__Jwt__Audience: 'ragab-pay-playwright-client',
        BootstrapAdmin__Email: 'e2e-admin@example.test',
        BootstrapAdmin__Password: process.env['RAGAB_E2E_ADMIN_PASSWORD'],
        BootstrapAdmin__FirstName: 'Browser',
        BootstrapAdmin__LastName: 'Fixture',
        Payments__EnableSimulation: 'true',
        Payments__CheckInHour: '0',
        // Every browser and fixture request shares the same loopback address.
        RateLimits__AuthRequestsPerMinute: '120',
      },
    },
    {
      command: 'npm start -- --host 127.0.0.1 --hmr=false --live-reload=false',
      cwd: __dirname,
      url: 'http://127.0.0.1:4200',
      reuseExistingServer: false,
      timeout: 120_000,
    },
  ],
});
