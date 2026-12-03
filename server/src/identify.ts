import type pg from 'pg';
import { bearing, destination, distance, distanceBand, horizonDistance, type Band, type LatLon } from './geo.js';
import { rankBuildings, rankShips, type RayCrossing } from './hit.js';
import { shipCategory } from './ais/parse.js';

export interface IdentifyRequest {
  lat: number;
  lon: number;
  /** Compass heading of the tap, degrees from true north (after calibration). */
  headingDeg: number;
  /** Camera pitch at the tap, degrees above the horizon. */
  pitchDeg?: number;
  /** One-sigma heading uncertainty. ~3 with VPS, 5-10 with a raw compass. */
  headingSigmaDeg?: number;
  /** Eye height above ground, e.g. 40 on a 13th-floor balcony. */
  eyeHeightM?: number;
  maxDistanceM?: number;
  include?: ('buildings' | 'ships')[];
}

export interface BuildingHit {
  kind: 'building';
  id: string;
  name: string | null;
  displayName: string;
  nameSource: string | null;
  heightM: number | null;
  levels: number | null;
  source: string | null;
  center: LatLon;
  distanceM: number;
  band: Band;
  offsetDeg: number;
  confidence: number;
}

export interface ShipHit {
  kind: 'ship';
  mmsi: number;
  name: string | null;
  shipType: number | null;
  category: string;
  destination: string | null;
  sogKnots: number | null;
  cogDeg: number | null;
  position: LatLon;
  distanceM: number;
  bearingDeg: number;
  band: Band;
  offsetDeg: number;
  confidence: number;
  ageSeconds: number;
}

const RAY_COUNT = 9;

/** Fan of rays spanning +/- 2 sigma around the heading. */
export function buildRays(req: Required<Pick<IdentifyRequest, 'lat' | 'lon' | 'headingDeg' | 'headingSigmaDeg' | 'maxDistanceM'>>) {
  const span = 2 * req.headingSigmaDeg;
  return Array.from({ length: RAY_COUNT }, (_, i) => {
    const offsetDeg = -span + (2 * span * i) / (RAY_COUNT - 1);
    const end = destination(req, req.headingDeg + offsetDeg, req.maxDistanceM);
    return { offsetDeg, end };
  });
}

const CROSSINGS_SQL = `
WITH obs AS (SELECT ST_SetSRID(ST_MakePoint($1, $2), 4326) AS g),
rays AS (
  SELECT (r.i - 1)::int AS idx, r.off,
         ST_MakeLine((SELECT g FROM obs), ST_SetSRID(ST_MakePoint(r.elon, r.elat), 4326)) AS line
  FROM unnest($3::float8[], $4::float8[], $5::float8[]) WITH ORDINALITY AS r(off, elon, elat, i)
)
SELECT r.idx, r.off, b.id, b.height_m,
       ST_Distance((SELECT g FROM obs)::geography,
                   ST_ClosestPoint(ST_Intersection(b.geom, r.line), (SELECT g FROM obs))::geography) AS entry_m
FROM rays r
JOIN buildings b ON ST_Intersects(b.geom, r.line)
WHERE NOT ST_Contains(b.geom, (SELECT g FROM obs))  -- skip the building you are standing in
`;

const BUILDINGS_SQL = `
SELECT id, name, name_source, height_m, levels, source,
       ST_Y(ST_PointOnSurface(geom)) AS lat, ST_X(ST_PointOnSurface(geom)) AS lon
FROM buildings WHERE id = ANY($1::text[])
`;

const SHIPS_SQL = `
SELECT mmsi, name, ship_type, destination, sog_knots, cog_deg,
       ST_Y(geom) AS lat, ST_X(geom) AS lon,
       EXTRACT(EPOCH FROM now() - updated_at)::int AS age_s
FROM vessels
WHERE geom IS NOT NULL
  AND updated_at > now() - make_interval(mins => $4)
  AND ST_DWithin(geom::geography, ST_SetSRID(ST_MakePoint($1, $2), 4326)::geography, $3)
`;

export function displayName(name: string | null, levels: number | null, heightM: number | null): string {
  if (name) return name;
  const floors = levels ?? (heightM ? Math.max(1, Math.round(heightM / 3)) : null);
  return floors ? `Unnamed building, about ${floors} floor${floors === 1 ? '' : 's'}` : 'Unnamed building';
}

export async function identify(pool: pg.Pool, input: IdentifyRequest) {
  const req = {
    pitchDeg: 0,
    headingSigmaDeg: 6,
    eyeHeightM: 1.6,
    maxDistanceM: 3000,
    include: ['buildings', 'ships'] as ('buildings' | 'ships')[],
    ...input,
  };
  const observer = { lat: req.lat, lon: req.lon };
  const result: { buildings: BuildingHit[]; ships: ShipHit[] } = { buildings: [], ships: [] };

  if (req.include.includes('buildings')) {
    const rays = buildRays(req);
    const { rows } = await pool.query(CROSSINGS_SQL, [
      req.lon,
      req.lat,
      rays.map((r) => r.offsetDeg),
      rays.map((r) => r.end.lon),
      rays.map((r) => r.end.lat),
    ]);
    const crossings: RayCrossing[] = rows.map((r) => ({
      rayIndex: r.idx,
      offsetDeg: r.off,
      buildingId: r.id,
      entryM: r.entry_m,
      heightM: r.height_m,
    }));
    const ranked = rankBuildings(crossings, req).slice(0, 3);
    if (ranked.length) {
      const details = await pool.query(BUILDINGS_SQL, [ranked.map((r) => r.buildingId)]);
      const byId = new Map(details.rows.map((d) => [d.id, d]));
      result.buildings = ranked.map((r) => {
        const d = byId.get(r.buildingId);
        return {
          kind: 'building',
          id: r.buildingId,
          name: d.name,
          displayName: displayName(d.name, d.levels, d.height_m),
          nameSource: d.name_source,
          heightM: d.height_m,
          levels: d.levels,
          source: d.source,
          center: { lat: d.lat, lon: d.lon },
          distanceM: Math.round(r.entryM),
          band: distanceBand(r.entryM),
          offsetDeg: Number(r.offsetDeg.toFixed(1)),
          confidence: Number(r.score.toFixed(2)),
        };
      });
    }
  }

  if (req.include.includes('ships')) {
    // Ships beyond the horizon are hidden by the earth; use the larger of the
    // requested range and the horizon plus a typical ship's own height.
    const shipRange = Math.max(req.maxDistanceM, horizonDistance(req.eyeHeightM) + horizonDistance(15));
    const { rows } = await pool.query(SHIPS_SQL, [req.lon, req.lat, shipRange, 15]);
    const candidates = rows.map((r) => {
      const position = { lat: r.lat, lon: r.lon };
      return {
        mmsi: Number(r.mmsi),
        row: r,
        position,
        bearingDeg: bearing(observer, position),
        distanceM: distance(observer, position),
      };
    });
    result.ships = rankShips(candidates, req.headingDeg, req.headingSigmaDeg)
      .filter((s) => Math.abs(s.offsetDeg) <= 3 * req.headingSigmaDeg)
      .slice(0, 3)
      .map((s) => ({
        kind: 'ship',
        mmsi: s.mmsi,
        name: s.row.name,
        shipType: s.row.ship_type,
        category: shipCategory(s.row.ship_type),
        destination: s.row.destination,
        sogKnots: s.row.sog_knots,
        cogDeg: s.row.cog_deg,
        position: s.position,
        distanceM: Math.round(s.distanceM),
        bearingDeg: Number(s.bearingDeg.toFixed(1)),
        band: distanceBand(s.distanceM),
        offsetDeg: Number(s.offsetDeg.toFixed(1)),
        confidence: Number(s.score.toFixed(2)),
        ageSeconds: s.row.age_s,
      }));
  }

  return result;
}

/**
 * One-tap calibration: the user taps a building they can identify for sure.
 * Returns the true bearing to it and the compass offset to apply to later taps.
 */
export async function calibrate(
  pool: pg.Pool,
  args: { lat: number; lon: number; buildingId: string; measuredHeadingDeg: number },
) {
  const { rows } = await pool.query(
    `SELECT ST_Y(ST_PointOnSurface(geom)) AS lat, ST_X(ST_PointOnSurface(geom)) AS lon FROM buildings WHERE id = $1`,
    [args.buildingId],
  );
  if (!rows.length) return null;
  const trueBearing = bearing(args, rows[0]);
  let offset = trueBearing - args.measuredHeadingDeg;
  offset = ((offset + 540) % 360) - 180;
  return { trueBearingDeg: Number(trueBearing.toFixed(2)), offsetDeg: Number(offset.toFixed(2)) };
}
