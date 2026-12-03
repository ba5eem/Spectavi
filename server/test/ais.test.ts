import { describe, expect, it } from 'vitest';
import { parseAisMessage, shipCategory } from '../src/ais/parse.js';
import { subscription } from '../src/ais/aisstream.js';

describe('parseAisMessage', () => {
  it('parses a position report', () => {
    const u = parseAisMessage({
      MessageType: 'PositionReport',
      MetaData: { MMSI: 548123456, ShipName: 'MV OCEAN JET 8   ', Latitude: 10.3, Longitude: 124.0 },
      Message: {
        PositionReport: { UserID: 548123456, Valid: true, Latitude: 10.31, Longitude: 124.01, Sog: 12.4, Cog: 86.7, TrueHeading: 511 },
      },
    });
    expect(u).toEqual({
      mmsi: 548123456,
      name: 'MV OCEAN JET 8',
      lat: 10.31,
      lon: 124.01,
      sogKnots: 12.4,
      cogDeg: 86.7,
      headingDeg: undefined, // 511 means not available
    });
  });

  it('parses static data and strips AIS padding', () => {
    const u = parseAisMessage({
      MessageType: 'ShipStaticData',
      MetaData: { MMSI: 548123456 },
      Message: {
        ShipStaticData: { UserID: 548123456, Name: 'OCEAN JET 8@@@@', Type: 60, Destination: 'TAGBILARAN@@', CallSign: 'DUA1234', ImoNumber: 0 },
      },
    });
    expect(u).toMatchObject({ mmsi: 548123456, name: 'OCEAN JET 8', shipType: 60, destination: 'TAGBILARAN', imo: undefined });
  });

  it('drops invalid positions and unknown types', () => {
    expect(parseAisMessage({ MessageType: 'PositionReport', MetaData: { MMSI: 1 }, Message: { PositionReport: { Valid: false } } })).toBeNull();
    expect(parseAisMessage({ MessageType: 'BaseStationReport', MetaData: { MMSI: 1 }, Message: { BaseStationReport: {} } })).toBeNull();
    expect(parseAisMessage('nope')).toBeNull();
  });

  it('maps AIS type codes to categories', () => {
    expect(shipCategory(60)).toBe('Passenger ship');
    expect(shipCategory(71)).toBe('Cargo ship');
    expect(shipCategory(null)).toBe('Vessel');
  });
});

describe('subscription', () => {
  it('sends boxes as [lat, lon] corner pairs', () => {
    const s = subscription('key', [[10.24, 123.93, 10.34, 124.06]]);
    expect(s.BoundingBoxes).toEqual([[[10.34, 123.93], [10.24, 124.06]]]);
    expect(s.FilterMessageTypes).toContain('ShipStaticData');
  });
});
