import { describe, expect, it } from 'vitest';
import { angleDiff, bearing, destination, distance, distanceBand, rayHeightAt } from '../src/geo.js';

const cebu = { lat: 10.3157, lon: 123.8854 };

describe('geo', () => {
  it('destination and distance round-trip', () => {
    for (const b of [0, 45, 133, 270, 359]) {
      const q = destination(cebu, b, 1500);
      expect(distance(cebu, q)).toBeCloseTo(1500, 3);
      expect(bearing(cebu, q)).toBeCloseTo(b, 3);
    }
  });

  it('angleDiff wraps around north', () => {
    expect(angleDiff(5, 355)).toBe(10);
    expect(angleDiff(355, 5)).toBe(-10);
    expect(angleDiff(180, 0)).toBe(180);
  });

  it('sight line drops with earth curvature', () => {
    expect(rayHeightAt(0, 30, 0)).toBe(30);
    // About 6.8 m of drop at 10 km with refraction.
    expect(30 - rayHeightAt(10_000, 30, 0)).toBeCloseTo(6.83, 1);
    expect(rayHeightAt(100, 1.6, 10)).toBeCloseTo(1.6 + 100 * Math.tan(Math.PI / 18), 2);
  });

  it('uses the original AISHUD colour bands', () => {
    expect(distanceBand(800)).toBe('red');
    expect(distanceBand(2000)).toBe('yellow');
    expect(distanceBand(4000)).toBe('green');
    expect(distanceBand(6000)).toBe('grey');
  });
});
