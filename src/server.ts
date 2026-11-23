import {
  AngularNodeAppEngine, createNodeRequestHandler, isMainModule, writeResponseToNodeResponse,
} from '@angular/ssr/node';
import express from 'express';
import compression from 'compression';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { documentPolicy } from './security-policy';

const browserDistFolder = join(import.meta.dirname, '../browser');
const app = express();
const angularApp = new AngularNodeAppEngine({
  allowedHosts: (process.env['SSR_ALLOWED_HOSTS'] ?? 'localhost,127.0.0.1').split(',').map(host => host.trim()).filter(Boolean),
});
app.disable('x-powered-by');
app.use(compression());
app.use((_req, res, next) => {
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('X-Frame-Options', 'DENY');
  res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
  res.setHeader('Permissions-Policy', 'camera=(), microphone=(), geolocation=()');
  next();
});

const prerenderedHome = join(browserDistFolder, 'index.html');
if (existsSync(prerenderedHome)) {
  const html = readFileSync(prerenderedHome, 'utf8');
  const policy = documentPolicy(html);
  app.get('/', (_req, res) => {
    res.setHeader('Content-Security-Policy', policy);
    res.setHeader('Cache-Control', 'no-cache');
    res.type('html').send(html);
  });
}

app.use(express.static(browserDistFolder, {
  maxAge: '1y', index: false, redirect: false,
  setHeaders(res, path) {
    if (path.endsWith('.html')) {
      res.setHeader('Content-Security-Policy', documentPolicy(readFileSync(path, 'utf8')));
      res.setHeader('Cache-Control', 'no-cache');
    }
  },
}));

app.use((req, res, next) => {
  angularApp.handle(req).then(async response => {
    if (!response) return next();
    if (response.headers.get('content-type')?.includes('text/html')) {
      const html = await response.text();
      const headers = new Headers(response.headers);
      headers.set('Content-Security-Policy', documentPolicy(html));
      headers.set('Cache-Control', 'no-cache');
      headers.delete('content-length');
      await writeResponseToNodeResponse(new Response(html, { status: response.status, headers }), res);
    } else {
      await writeResponseToNodeResponse(response, res);
    }
  }).catch(next);
});

if (isMainModule(import.meta.url) || process.env['pm_id']) {
  const port = process.env['PORT'] || 4000;
  app.listen(port, error => {
    if (error) throw error;
    console.log(`Node Express server listening on http://localhost:${port}`);
  });
}
export const reqHandler = createNodeRequestHandler(app);
