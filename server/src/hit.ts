// Pure ranking logic for a tap. The database finds, for each ray in a fan
// around the tapped heading, every footprint the ray crosses and how far away
// it enters. This module decides which one the user most likely meant.

import { angleDiff, rayHeightAt } from './geo.js';

export interface RayCrossing {
  rayIndex: number;
  /** Offset of this ray from the tapped heading, degrees. */
  offsetDeg: number;
  buildingId: string;
  /** Distance from the observer to where the ray first enters the footprint. */
  entryM: number;
  heightM: number | null;
}

export interface Ranked {
  buildingId: string;
  score: number;
  entryM: number;
  offsetDeg: number;
}

export interface RankOptions {
  eyeHeightM: number;
  pitchDeg: number;
  /** One-sigma heading uncertainty in degrees. Rays are weighted by it. */
  headingSigmaDeg: number;
  /** Height assumed for footprints with no height data. */
  defaultHeightM?: number;
}

/**
 * For each ray, walk its crossings from near to far and take the first
 * building tall enough to block the sight line. Each ray votes for its
 * blocker with a Gaussian weight on its offset from the tapped heading.
 */
export function rankBuildings(crossings: RayCrossing[], opts: RankOptions): Ranked[] {
  const defaultH = opts.defaultHeightM ?? 6;
  const byRay = new Map<number, RayCrossing[]>();
  for (const c of crossings) {
    const list = byRay.get(c.rayIndex) ?? [];
    list.push(c);
    byRay.set(c.rayIndex, list);
  }

  const votes = new Map<string, Ranked>();
  for (const list of byRay.values()) {
    list.sort((a, b) => a.entryM - b.entryM);
    const blocker = list.find((c) => {
      const h = c.heightM ?? defaultH;
      return h >= rayHeightAt(c.entryM, opts.eyeHeightM, opts.pitchDeg);
    });
    if (!blocker) continue;
    const w = Math.exp(-0.5 * (blocker.offsetDeg / opts.headingSigmaDeg) ** 2);
    const prev = votes.get(blocker.buildingId);
    if (prev) {
      prev.score += w;
      if (Math.abs(blocker.offsetDeg) < Math.abs(prev.offsetDeg)) prev.offsetDeg = blocker.offsetDeg;
      prev.entryM = Math.min(prev.entryM, blocker.entryM);
    } else {
      votes.set(blocker.buildingId, {
        buildingId: blocker.buildingId,
        score: w,
        entryM: blocker.entryM,
        offsetDeg: blocker.offsetDeg,
      });
    }
  }

  const ranked = [...votes.values()];
  const total = ranked.reduce((s, r) => s + r.score, 0) || 1;
  for (const r of ranked) r.score = r.score / total;
  return ranked.sort((a, b) => b.score - a.score);
}

export interface ShipCandidate {
  mmsi: number;
  bearingDeg: number;
  distanceM: number;
}

/**
 * Ships are points, so rank by angular offset from the tapped heading,
 * normalised by heading uncertainty, with a mild preference for nearer ships.
 */
export function rankShips<T extends ShipCandidate>(
  ships: T[],
  headingDeg: number,
  headingSigmaDeg: number,
): (T & { offsetDeg: number; score: number })[] {
  const scored = ships.map((s) => {
    const offsetDeg = angleDiff(s.bearingDeg, headingDeg);
    const angular = Math.exp(-0.5 * (offsetDeg / headingSigmaDeg) ** 2);
    const nearness = 1 / (1 + s.distanceM / 5000);
    return { ...s, offsetDeg, score: angular * (0.7 + 0.3 * nearness) };
  });
  const total = scored.reduce((s, r) => s + r.score, 0) || 1;
  return scored
    .map((s) => ({ ...s, score: s.score / total }))
    .sort((a, b) => b.score - a.score);
}
