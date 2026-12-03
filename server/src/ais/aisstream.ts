// Live AIS feed over WebSocket, in the AISStream wire format.
//
// Providers that speak this format:
//   - Open Waters  wss://ais.openwaters.io/v0/stream   (free personal token)
//   - aisstream.io wss://stream.aisstream.io/v0/stream (announced shutdown 2026-12-31)
// Set AIS_STREAM_URL to choose; Open Waters is the default.
//
// A local receiver (RTL-SDR + AIS-catcher, or a dAISy board) can be added as a
// second source later by feeding parsed NMEA into the same upsert.

import type pg from 'pg';
import WebSocket from 'ws';
import { parseAisMessage, type VesselUpdate } from './parse.js';

export const DEFAULT_AIS_URL = 'wss://ais.openwaters.io/v0/stream';

export interface AisOptions {
  apiKey: string;
  url?: string;
  /** [[south, west, north, east], ...]. Defaults to the imported regions. */
  boxes?: [number, number, number, number][];
  userAgent?: string;
  log?: { info: (...a: any[]) => void; warn: (...a: any[]) => void; error: (...a: any[]) => void };
}

/** Build the subscription message. Corners are [lat, lon] pairs. */
export function subscription(apiKey: string, boxes: [number, number, number, number][]) {
  return {
    APIKey: apiKey,
    BoundingBoxes: boxes.map(([s, w, n, e]) => [
      [n, w],
      [s, e],
    ]),
    FilterMessageTypes: [
      'PositionReport',
      'StandardClassBPositionReport',
      'ExtendedClassBPositionReport',
      'ShipStaticData',
    ],
  };
}

const UPSERT_SQL = `
INSERT INTO vessels (mmsi, name, ship_type, callsign, imo, destination, sog_knots, cog_deg, heading_deg, geom, updated_at)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9,
        CASE WHEN $10::float8 IS NULL OR $11::float8 IS NULL THEN NULL
             ELSE ST_SetSRID(ST_MakePoint($11, $10), 4326) END,
        now())
ON CONFLICT (mmsi) DO UPDATE SET
  name        = COALESCE(EXCLUDED.name, vessels.name),
  ship_type   = COALESCE(EXCLUDED.ship_type, vessels.ship_type),
  callsign    = COALESCE(EXCLUDED.callsign, vessels.callsign),
  imo         = COALESCE(EXCLUDED.imo, vessels.imo),
  destination = COALESCE(EXCLUDED.destination, vessels.destination),
  sog_knots   = COALESCE(EXCLUDED.sog_knots, vessels.sog_knots),
  cog_deg     = COALESCE(EXCLUDED.cog_deg, vessels.cog_deg),
  heading_deg = COALESCE(EXCLUDED.heading_deg, vessels.heading_deg),
  geom        = COALESCE(EXCLUDED.geom, vessels.geom),
  updated_at  = CASE WHEN EXCLUDED.geom IS NOT NULL THEN now() ELSE vessels.updated_at END
`;

export async function upsertVessel(pool: pg.Pool, u: VesselUpdate) {
  await pool.query(UPSERT_SQL, [
    u.mmsi,
    u.name ?? null,
    u.shipType ?? null,
    u.callsign ?? null,
    u.imo ?? null,
    u.destination ?? null,
    u.sogKnots ?? null,
    u.cogDeg ?? null,
    u.headingDeg ?? null,
    u.lat ?? null,
    u.lon ?? null,
  ]);
}

async function regionBoxes(pool: pg.Pool): Promise<[number, number, number, number][]> {
  const { rows } = await pool.query(
    `SELECT ST_YMin(bbox) s, ST_XMin(bbox) w, ST_YMax(bbox) n, ST_XMax(bbox) e FROM regions`,
  );
  return rows.map((r) => [r.s, r.w, r.n, r.e]);
}

/** Connect, subscribe, upsert every update, and reconnect with backoff. */
export function startAisStream(pool: pg.Pool, opts: AisOptions) {
  const log = opts.log ?? console;
  const url = opts.url ?? process.env.AIS_STREAM_URL ?? DEFAULT_AIS_URL;
  const userAgent = opts.userAgent ?? process.env.AIS_USER_AGENT ?? 'spectavi-server/0.1 (+https://github.com/ba5eem/Spectavi)';
  let attempt = 0;
  let stopped = false;
  let ws: WebSocket | undefined;

  const connect = async () => {
    const boxes = opts.boxes ?? (await regionBoxes(pool));
    if (!boxes.length) {
      log.warn('AIS: no regions imported yet, nothing to subscribe to');
      return;
    }
    ws = new WebSocket(url, { perMessageDeflate: true, headers: { 'User-Agent': userAgent } });
    ws.on('open', () => {
      attempt = 0;
      ws!.send(JSON.stringify(subscription(opts.apiKey, boxes))); // must arrive within 3 s
      log.info({ url, boxes: boxes.length }, 'AIS: subscribed');
    });
    ws.on('message', (data) => {
      let msg: unknown;
      try {
        msg = JSON.parse(data.toString('utf8'));
      } catch {
        return;
      }
      const update = parseAisMessage(msg);
      if (update) upsertVessel(pool, update).catch((err) => log.error({ err }, 'AIS: upsert failed'));
    });
    ws.on('close', (code) => {
      if (stopped) return;
      const delay = Math.min(60_000, 1000 * 2 ** attempt++) * (0.5 + Math.random() / 2);
      log.warn({ code, delay }, 'AIS: disconnected, retrying');
      setTimeout(connect, delay);
    });
    ws.on('error', (err) => log.error({ err: err.message }, 'AIS: socket error'));
  };

  connect().catch((err) => log.error({ err }, 'AIS: failed to start'));
  return () => {
    stopped = true;
    ws?.close();
  };
}
