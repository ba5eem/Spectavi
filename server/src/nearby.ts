// Everything worth drawing as a marker around the user: named buildings and
// recent ships. The phone calls this every few seconds, places each result in
// the camera view by bearing and distance, and lets the user tap a marker.
// /identify is still the answer for a tap on empty camera view.

import type pg from 'pg';
import { bearing, distance, distanceBand, type Band, type LatLon } from './geo.js';
import { displayName } from './identify.js';
import { shipCategory } from './ais/parse.js';

export interface NearbyRequest {
  lat: number;
  lon: number;
  /** Search radius for buildings. Defaults to 2 km. */
  radiusM?: number;
  /** Search radius for ships. Defaults to 3 miles, the outer colour band. */
  shipRadiusM?: number;
  /** Most buildings to return, largest first. */
  limit?: number;
}

export interface NearbyBuilding {
  kind: 'building';
  id: string;
  name: string;
  displayName: string;
  heightM: number | null;
  levels: number | null;
  center: LatLon;
  distanceM: number;
  bearingDeg: number;
  band: Band;
}

export interface NearbyShip {
  kind: 'ship';
  mmsi: number;
  name: string | null;
  shipType: number | null;
  category: string;
  destination: string | null;
  sogKnots: number | null;
  cogDeg: number | null;
  headingDeg: number | null;
  position: LatLon;
  distanceM: number;
  bearingDeg: number;
  band: Band;
  ageSeconds: number;
}

const MILES_3 = 3 * 1609.344;
const SHIP_MAX_AGE_MIN = 15;

// Named footprints only: an unnamed marker is noise. Rank by a rough size score
// so the landmarks a person can actually see from far away come first.
const BUILDINGS_SQL = `
WITH obs AS (SELECT ST_SetSRID(ST_MakePoint($1, $2), 4326) AS g)
SELECT id, name, height_m, levels,
       ST_Y(ST_PointOnSurface(geom)) AS lat, ST_X(ST_PointOnSurface(geom)) AS lon
FROM buildings, obs
WHERE name IS NOT NULL
  AND ST_DWithin(geom::geography, obs.g::geography, $3)
  AND NOT ST_Contains(geom, obs.g)
ORDER BY coalesce(height_m, levels * 3.0, 6) * sqrt(ST_Area(geom::geography)) DESC
LIMIT $4
`;

const SHIPS_SQL = `
SELECT mmsi, name, ship_type, destination, sog_knots, cog_deg, heading_deg,
       ST_Y(geom) AS lat, ST_X(geom) AS lon,
       EXTRACT(EPOCH FROM now() - updated_at)::int AS age_s
FROM vessels
WHERE geom IS NOT NULL
  AND updated_at > now() - make_interval(mins => $4)
  AND ST_DWithin(geom::geography, ST_SetSRID(ST_MakePoint($1, $2), 4326)::geography, $3)
`;

export async function nearby(pool: pg.Pool, input: NearbyRequest) {
  const req = { radiusM: 2000, shipRadiusM: MILES_3, limit: 40, ...input };
  const observer = { lat: req.lat, lon: req.lon };

  const [b, s] = await Promise.all([
    pool.query(BUILDINGS_SQL, [req.lon, req.lat, req.radiusM, req.limit]),
    pool.query(SHIPS_SQL, [req.lon, req.lat, req.shipRadiusM, SHIP_MAX_AGE_MIN]),
  ]);

  const buildings: NearbyBuilding[] = b.rows.map((r) => {
    const center = { lat: r.lat, lon: r.lon };
    const d = distance(observer, center);
    return {
      kind: 'building',
      id: r.id,
      name: r.name,
      displayName: displayName(r.name, r.levels, r.height_m),
      heightM: r.height_m,
      levels: r.levels,
      center,
      distanceM: Math.round(d),
      bearingDeg: Number(bearing(observer, center).toFixed(1)),
      band: distanceBand(d),
    };
  });

  const ships: NearbyShip[] = s.rows
    .map((r) => {
      const position = { lat: r.lat, lon: r.lon };
      const d = distance(observer, position);
      return {
        kind: 'ship' as const,
        mmsi: Number(r.mmsi),
        name: r.name,
        shipType: r.ship_type,
        category: shipCategory(r.ship_type),
        destination: r.destination,
        sogKnots: r.sog_knots,
        cogDeg: r.cog_deg,
        headingDeg: r.heading_deg,
        position,
        distanceM: Math.round(d),
        bearingDeg: Number(bearing(observer, position).toFixed(1)),
        band: distanceBand(d),
        ageSeconds: r.age_s,
      };
    })
    .sort((x, y) => x.distanceM - y.distanceM);

  return { buildings, ships };
}
