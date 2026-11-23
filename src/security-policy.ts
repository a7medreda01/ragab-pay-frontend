import { createHash } from 'node:crypto';

/** Hash only the inline scripts in Angular's rendered document; no unsafe-inline scripts or eval. */
export function documentPolicy(html: string): string {
  const hashes = new Set<string>();
  for (const match of html.matchAll(/<script\b[^>]*>([\s\S]*?)<\/script\s*>/gi)) {
    if (match[1].trim()) hashes.add(`'sha256-${createHash('sha256').update(match[1]).digest('base64')}'`);
  }
  // Angular's critical-CSS loader sets this fixed attribute on its generated stylesheet link.
  const cssLoader = createHash('sha256').update("this.media='all'").digest('base64');
  return [
    "default-src 'self'", `script-src 'self' ${[...hashes].join(' ')}`,
    `script-src-attr 'unsafe-hashes' 'sha256-${cssLoader}'`,
    "style-src 'self' 'unsafe-inline'", "img-src 'self' data: blob: https:",
    "font-src 'self'", "connect-src 'self'", "object-src 'none'",
    "base-uri 'self'", "frame-ancestors 'none'", "form-action 'self'",
  ].join('; ');
}
