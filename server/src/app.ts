import Fastify from 'fastify';
import type pg from 'pg';
import { calibrate, identify } from './identify.js';
import { nearby } from './nearby.js';

const identifySchema = {
  body: {
    type: 'object',
    required: ['lat', 'lon', 'headingDeg'],
    additionalProperties: false,
    properties: {
      lat: { type: 'number', minimum: -90, maximum: 90 },
      lon: { type: 'number', minimum: -180, maximum: 180 },
      headingDeg: { type: 'number', minimum: -360, maximum: 720 },
      pitchDeg: { type: 'number', minimum: -90, maximum: 90 },
      headingSigmaDeg: { type: 'number', minimum: 0.5, maximum: 30 },
      eyeHeightM: { type: 'number', minimum: 0, maximum: 1000 },
      maxDistanceM: { type: 'number', minimum: 50, maximum: 10000 },
      include: { type: 'array', items: { enum: ['buildings', 'ships'] }, uniqueItems: true },
    },
  },
} as const;

const calibrateSchema = {
  body: {
    type: 'object',
    required: ['lat', 'lon', 'buildingId', 'measuredHeadingDeg'],
    additionalProperties: false,
    properties: {
      lat: { type: 'number', minimum: -90, maximum: 90 },
      lon: { type: 'number', minimum: -180, maximum: 180 },
      buildingId: { type: 'string', minLength: 1 },
      measuredHeadingDeg: { type: 'number' },
    },
  },
} as const;

const nearbySchema = {
  querystring: {
    type: 'object',
    required: ['lat', 'lon'],
    additionalProperties: false,
    properties: {
      lat: { type: 'number', minimum: -90, maximum: 90 },
      lon: { type: 'number', minimum: -180, maximum: 180 },
      radiusM: { type: 'number', minimum: 50, maximum: 10000 },
      shipRadiusM: { type: 'number', minimum: 50, maximum: 50000 },
      limit: { type: 'integer', minimum: 1, maximum: 200 },
    },
  },
} as const;

export function buildApp(pool: pg.Pool) {
  const app = Fastify({ logger: process.env.NODE_ENV !== 'test' });

  app.get('/health', async () => {
    await pool.query('SELECT 1');
    return { ok: true };
  });

  app.post('/identify', { schema: identifySchema }, async (req) => identify(pool, req.body as any));

  app.get('/nearby', { schema: nearbySchema }, async (req) => nearby(pool, req.query as any));

  app.post('/calibrate', { schema: calibrateSchema }, async (req, reply) => {
    const out = await calibrate(pool, req.body as any);
    if (!out) return reply.code(404).send({ error: 'building not found' });
    return out;
  });

  app.get<{ Params: { id: string } }>('/buildings/:id', async (req, reply) => {
    const { rows } = await pool.query(
      `SELECT id, name, name_source, height_m, levels, source, ST_AsGeoJSON(geom)::json AS geometry
       FROM buildings WHERE id = $1`,
      [req.params.id],
    );
    if (!rows.length) return reply.code(404).send({ error: 'not found' });
    return rows[0];
  });

  return app;
}
