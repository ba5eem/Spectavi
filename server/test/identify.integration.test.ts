// Runs against a real PostGIS database when TEST_DATABASE_URL is set.
// The database is wiped and loaded with a small synthetic city.
import { readFileSync } from 'node:fs';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { destination } from '../src/geo.js';
import { calibrate, identify } from '../src/identify.js';
import { upsertVessel } from '../src/ais/aisstream.js';
import { buildApp } from '../src/app.js';
import { nearby } from '../src/nearby.js';

const url = process.env.TEST_DATABASE_URL;
const origin = { lat: 10.3, lon: 124.0 };

/** Square footprint of `size` metres centred `dist` metres away on `brg`. */
function square(brg: number, dist: number, size: number) {
  const c = destination(origin, brg, dist);
  const h = size / 2;
  const corners = [
    destination(destination(c, 0, h), 270, h),
    destination(destination(c, 0, h), 90, h),
    destination(destination(c, 180, h), 90, h),
    destination(destination(c, 180, h), 270, h),
  ];
  const ring = [...corners, corners[0]].map((p) => `${p.lon} ${p.lat}`).join(',');
  return `MULTIPOLYGON(((${ring})))`;
}

describe.skipIf(!url)('identify against PostGIS', () => {
  let pool: pg.Pool;

  beforeAll(async () => {
    pool = new pg.Pool({ connectionString: url });
    await pool.query('DROP TABLE IF EXISTS buildings, places, vessels, regions');
    await pool.query(readFileSync(new URL('../db/schema.sql', import.meta.url), 'utf8'));
    const rows = [
      ['shop', 'Corner Shop', 6, 90, 80, 20],
      ['tower', 'Harbour Tower', 90, 90, 400, 40],
      ['north', 'North Hall', 30, 0, 300, 40],
      ['home', 'My Condo', 40, 0, 0, 30], // the observer stands inside this one
      ['plain', null, 9, 180, 250, 30],
    ] as const;
    for (const [id, name, h, brg, dist, size] of rows) {
      await pool.query(
        `INSERT INTO buildings (id, name, height_m, geom) VALUES ($1, $2, $3, ST_GeomFromText($4, 4326))`,
        [id, name, h, square(brg, dist, size)],
      );
    }
  });

  afterAll(async () => pool?.end());

  it('finds the building straight ahead and ignores the one you stand in', async () => {
    const r = await identify(pool, { ...origin, headingDeg: 0, headingSigmaDeg: 3, include: ['buildings'] });
    expect(r.buildings[0].name).toBe('North Hall');
    expect(r.buildings.map((b) => b.id)).not.toContain('home');
    expect(r.buildings[0].distanceM).toBeGreaterThan(270);
    expect(r.buildings[0].distanceM).toBeLessThan(290);
  });

  it('the low shop blocks the tower from street level but not from a balcony', async () => {
    const street = await identify(pool, { ...origin, headingDeg: 90, headingSigmaDeg: 2, include: ['buildings'] });
    expect(street.buildings[0].id).toBe('shop');
    const balcony = await identify(pool, { ...origin, headingDeg: 90, headingSigmaDeg: 2, eyeHeightM: 40, include: ['buildings'] });
    expect(balcony.buildings[0].id).toBe('tower');
  });

  it('describes unnamed buildings by size', async () => {
    const r = await identify(pool, { ...origin, headingDeg: 180, headingSigmaDeg: 3, include: ['buildings'] });
    expect(r.buildings[0].displayName).toBe('Unnamed building, about 3 floors');
  });

  it('returns ships near the heading from the AIS table', async () => {
    const pos = destination(origin, 270, 2500);
    await upsertVessel(pool, { mmsi: 548000001, name: 'OCEAN JET 8', shipType: 60, lat: pos.lat, lon: pos.lon, sogKnots: 20 });
    const off = destination(origin, 200, 2500);
    await upsertVessel(pool, { mmsi: 548000002, name: 'FAR AWAY', lat: off.lat, lon: off.lon });
    const r = await identify(pool, { ...origin, headingDeg: 272, headingSigmaDeg: 4, include: ['ships'] });
    expect(r.ships).toHaveLength(1);
    expect(r.ships[0]).toMatchObject({ name: 'OCEAN JET 8', category: 'Passenger ship', band: 'yellow' });
  });

  it('calibration returns the compass offset', async () => {
    const c = await calibrate(pool, { ...origin, buildingId: 'north', measuredHeadingDeg: 352 });
    expect(c!.offsetDeg).toBeCloseTo(8, 0);
  });

  it('lists named buildings and nearby ships as markers', async () => {
    const r = await nearby(pool, { ...origin, radiusM: 1000 });
    const ids = r.buildings.map((b) => b.id);
    expect(ids).toEqual(['tower', 'north', 'shop']); // largest first, unnamed and own building skipped
    expect(r.buildings[0]).toMatchObject({ name: 'Harbour Tower', band: 'red' });
    expect(r.buildings[0].bearingDeg).toBeCloseTo(90, 0);
    const jet = r.ships.find((s) => s.name === 'OCEAN JET 8')!;
    expect(r.ships).toHaveLength(2);
    expect(jet).toMatchObject({ category: 'Passenger ship', band: 'yellow' });
    expect(jet.bearingDeg).toBeCloseTo(270, 0);
  });

  it('serves /nearby over HTTP with validation', async () => {
    const app = buildApp(pool);
    const ok = await app.inject({ method: 'GET', url: `/nearby?lat=${origin.lat}&lon=${origin.lon}&limit=1` });
    expect(ok.statusCode).toBe(200);
    expect(ok.json().buildings).toHaveLength(1);
    const bad = await app.inject({ method: 'GET', url: '/nearby?lat=10' });
    expect(bad.statusCode).toBe(400);
    await app.close();
  });

  it('serves /identify over HTTP with validation', async () => {
    const app = buildApp(pool);
    const ok = await app.inject({ method: 'POST', url: '/identify', payload: { ...origin, headingDeg: 0 } });
    expect(ok.statusCode).toBe(200);
    expect(ok.json().buildings[0].name).toBe('North Hall');
    const bad = await app.inject({ method: 'POST', url: '/identify', payload: { lat: 200, lon: 0, headingDeg: 0 } });
    expect(bad.statusCode).toBe(400);
    await app.close();
  });
});
