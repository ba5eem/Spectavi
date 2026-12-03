import { describe, expect, it } from 'vitest';
import { rankBuildings, rankShips, type RayCrossing } from '../src/hit.js';

const opts = { eyeHeightM: 1.6, pitchDeg: 0, headingSigmaDeg: 5 };

describe('rankBuildings', () => {
  it('picks the nearest building tall enough to block the view', () => {
    const crossings: RayCrossing[] = [
      { rayIndex: 0, offsetDeg: 0, buildingId: 'far-tower', entryM: 400, heightM: 80 },
      { rayIndex: 0, offsetDeg: 0, buildingId: 'near-shop', entryM: 50, heightM: 4 },
    ];
    expect(rankBuildings(crossings, opts)[0].buildingId).toBe('near-shop');
  });

  it('looks over low buildings from a high floor', () => {
    const crossings: RayCrossing[] = [
      { rayIndex: 0, offsetDeg: 0, buildingId: 'far-tower', entryM: 400, heightM: 80 },
      { rayIndex: 0, offsetDeg: 0, buildingId: 'near-shop', entryM: 50, heightM: 4 },
    ];
    const ranked = rankBuildings(crossings, { ...opts, eyeHeightM: 40 });
    expect(ranked[0].buildingId).toBe('far-tower');
  });

  it('weights rays near the tapped heading more', () => {
    const crossings: RayCrossing[] = [
      { rayIndex: 0, offsetDeg: -8, buildingId: 'left', entryM: 200, heightM: 30 },
      { rayIndex: 1, offsetDeg: 0, buildingId: 'centre', entryM: 300, heightM: 30 },
      { rayIndex: 2, offsetDeg: 8, buildingId: 'right', entryM: 200, heightM: 30 },
    ];
    const ranked = rankBuildings(crossings, opts);
    expect(ranked[0].buildingId).toBe('centre');
    expect(ranked.reduce((s, r) => s + r.score, 0)).toBeCloseTo(1);
  });

  it('returns nothing when no ray is blocked', () => {
    expect(rankBuildings([], opts)).toEqual([]);
  });
});

describe('rankShips', () => {
  it('prefers the ship closest to the tapped heading', () => {
    const ranked = rankShips(
      [
        { mmsi: 1, bearingDeg: 100, distanceM: 2000 },
        { mmsi: 2, bearingDeg: 92, distanceM: 6000 },
      ],
      90,
      5,
    );
    expect(ranked[0].mmsi).toBe(2);
  });

  it('handles headings across north', () => {
    const ranked = rankShips([{ mmsi: 1, bearingDeg: 358, distanceM: 1000 }], 2, 5);
    expect(ranked[0].offsetDeg).toBeCloseTo(-4);
  });
});
