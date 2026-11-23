# Ragab Pay Frontend

Angular web client for Ragab Pay, including the guest, host, and administration experiences.

## Requirements

- Node.js 20.19+ or 22.12+
- npm

## Run locally

```bash
npm ci
npm start
```

The frontend runs at `http://localhost:4200`. To proxy `/api` requests to a local backend on port `5080`, run:

```bash
npx ng serve --proxy-config proxy.conf.json
```

The backend is maintained separately in `../Templet 3-tire Backend`.

## Build

```bash
npm run build
```

## Browser tests

```bash
npm run e2e
```
