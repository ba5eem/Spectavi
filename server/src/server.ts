import { buildApp } from './app.js';
import { createPool } from './db.js';
import { startAisStream } from './ais/aisstream.js';

const pool = createPool();
const app = buildApp(pool);

if (process.env.AIS_API_KEY) {
  startAisStream(pool, { apiKey: process.env.AIS_API_KEY, log: app.log });
} else {
  app.log.warn('AIS_API_KEY not set: ship layer will be empty');
}

await app.listen({ port: Number(process.env.PORT ?? 3000), host: '0.0.0.0' });
