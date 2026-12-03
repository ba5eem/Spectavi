// Parse messages in the AISStream wire format. Open Waters' /v0/stream
// endpoint speaks the same format, so one parser serves both providers.
//
// Position reports carry position, speed and course; ShipStaticData carries
// name, type and destination. Field names follow aisstream's published
// models; MetaData casing has varied, so both spellings are accepted.

export interface VesselUpdate {
  mmsi: number;
  name?: string;
  shipType?: number;
  callsign?: string;
  imo?: number;
  destination?: string;
  lat?: number;
  lon?: number;
  sogKnots?: number;
  cogDeg?: number;
  headingDeg?: number;
}

const POSITION_TYPES = ['PositionReport', 'StandardClassBPositionReport', 'ExtendedClassBPositionReport'];

const clean = (s: unknown) => {
  if (typeof s !== 'string') return undefined;
  const t = s.replace(/@+$/g, '').trim(); // AIS pads text fields with '@'
  return t.length ? t : undefined;
};

const num = (v: unknown) => (typeof v === 'number' && Number.isFinite(v) ? v : undefined);

/** AIS uses sentinel values for "not available". */
const validLat = (v?: number) => (v !== undefined && Math.abs(v) <= 90 ? v : undefined);
const validLon = (v?: number) => (v !== undefined && Math.abs(v) <= 180 ? v : undefined);
const validSog = (v?: number) => (v !== undefined && v < 102.3 ? v : undefined);
const validCog = (v?: number) => (v !== undefined && v < 360 ? v : undefined);
const validHeading = (v?: number) => (v !== undefined && v < 360 ? v : undefined); // 511 = n/a

export function parseAisMessage(raw: unknown): VesselUpdate | null {
  if (!raw || typeof raw !== 'object') return null;
  const m = raw as Record<string, any>;
  const type: string = m.MessageType;
  const meta = m.MetaData ?? {};
  const body = m.Message?.[type];
  const mmsi = num(meta.MMSI) ?? num(body?.UserID);
  if (!mmsi || !body) return null;

  const update: VesselUpdate = { mmsi, name: clean(meta.ShipName) };

  if (POSITION_TYPES.includes(type)) {
    if (body.Valid === false) return null;
    update.lat = validLat(num(body.Latitude) ?? num(meta.Latitude) ?? num(meta.latitude));
    update.lon = validLon(num(body.Longitude) ?? num(meta.Longitude) ?? num(meta.longitude));
    update.sogKnots = validSog(num(body.Sog));
    update.cogDeg = validCog(num(body.Cog));
    update.headingDeg = validHeading(num(body.TrueHeading));
    if (type === 'ExtendedClassBPositionReport') {
      update.name = clean(body.Name) ?? update.name;
      update.shipType = num(body.Type);
    }
    return update;
  }

  if (type === 'ShipStaticData') {
    update.name = clean(body.Name) ?? update.name;
    update.shipType = num(body.Type);
    update.callsign = clean(body.CallSign);
    update.imo = num(body.ImoNumber) || undefined;
    update.destination = clean(body.Destination);
    return update;
  }

  return null;
}

/** Coarse ship category from the AIS type code, for display. */
export function shipCategory(type?: number | null): string {
  if (type == null) return 'Vessel';
  if (type >= 70 && type <= 79) return 'Cargo ship';
  if (type >= 80 && type <= 89) return 'Tanker';
  if (type >= 60 && type <= 69) return 'Passenger ship';
  if (type === 30) return 'Fishing vessel';
  if (type === 31 || type === 32 || type === 52) return 'Tug';
  if (type === 36) return 'Sailing vessel';
  if (type === 37) return 'Pleasure craft';
  if (type >= 40 && type <= 49) return 'High-speed craft';
  if (type === 50) return 'Pilot vessel';
  if (type === 51) return 'Search and rescue';
  if (type === 55) return 'Law enforcement';
  if (type === 35) return 'Military';
  return 'Vessel';
}
