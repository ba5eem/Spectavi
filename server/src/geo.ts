// Small spherical-earth helpers. Accurate to well under a metre at the
// distances this app cares about (a few kilometres).

export const EARTH_RADIUS_M = 6_371_008.8;
const toRad = (d: number) => (d * Math.PI) / 180;
const toDeg = (r: number) => (r * 180) / Math.PI;

export interface LatLon {
  lat: number;
  lon: number;
}

/** Normalise any angle to [0, 360). */
export function normBearing(deg: number): number {
  return ((deg % 360) + 360) % 360;
}

/** Smallest signed difference a - b, in (-180, 180]. */
export function angleDiff(a: number, b: number): number {
  const d = normBearing(a - b);
  return d > 180 ? d - 360 : d;
}

/** Initial great-circle bearing from p to q, degrees clockwise from true north. */
export function bearing(p: LatLon, q: LatLon): number {
  const φ1 = toRad(p.lat);
  const φ2 = toRad(q.lat);
  const Δλ = toRad(q.lon - p.lon);
  const y = Math.sin(Δλ) * Math.cos(φ2);
  const x = Math.cos(φ1) * Math.sin(φ2) - Math.sin(φ1) * Math.cos(φ2) * Math.cos(Δλ);
  return normBearing(toDeg(Math.atan2(y, x)));
}

/** Great-circle distance in metres. */
export function distance(p: LatLon, q: LatLon): number {
  const φ1 = toRad(p.lat);
  const φ2 = toRad(q.lat);
  const Δφ = φ2 - φ1;
  const Δλ = toRad(q.lon - p.lon);
  const a = Math.sin(Δφ / 2) ** 2 + Math.cos(φ1) * Math.cos(φ2) * Math.sin(Δλ / 2) ** 2;
  return 2 * EARTH_RADIUS_M * Math.asin(Math.min(1, Math.sqrt(a)));
}

/** Point reached by travelling `meters` from p on `bearingDeg`. */
export function destination(p: LatLon, bearingDeg: number, meters: number): LatLon {
  const δ = meters / EARTH_RADIUS_M;
  const θ = toRad(bearingDeg);
  const φ1 = toRad(p.lat);
  const λ1 = toRad(p.lon);
  const φ2 = Math.asin(Math.sin(φ1) * Math.cos(δ) + Math.cos(φ1) * Math.sin(δ) * Math.cos(θ));
  const λ2 =
    λ1 + Math.atan2(Math.sin(θ) * Math.sin(δ) * Math.cos(φ1), Math.cos(δ) - Math.sin(φ1) * Math.sin(φ2));
  return { lat: toDeg(φ2), lon: ((toDeg(λ2) + 540) % 360) - 180 };
}

/**
 * Height of the sight line above the ground at a given distance, for an eye at
 * `eyeHeightM` looking `pitchDeg` up (negative = down). Includes earth curvature
 * and standard refraction (k = 0.13), which matters past a few kilometres.
 */
export function rayHeightAt(distanceM: number, eyeHeightM: number, pitchDeg: number): number {
  const curvatureDrop = ((1 - 0.13) * distanceM * distanceM) / (2 * EARTH_RADIUS_M);
  return eyeHeightM + distanceM * Math.tan(toRad(pitchDeg)) - curvatureDrop;
}

/** Distance to the visible horizon for an eye height, with refraction. */
export function horizonDistance(eyeHeightM: number): number {
  return Math.sqrt((2 * EARTH_RADIUS_M * Math.max(eyeHeightM, 0)) / (1 - 0.13));
}

/** Original AISHUD colour bands: red < 1 mile, yellow 1-2, green 2-3, grey beyond. */
export type Band = 'red' | 'yellow' | 'green' | 'grey';
export function distanceBand(meters: number): Band {
  const miles = meters / 1609.344;
  if (miles < 1) return 'red';
  if (miles < 2) return 'yellow';
  if (miles < 3) return 'green';
  return 'grey';
}
