-- PostGIS schema. Run once per database: psql "$DATABASE_URL" -f db/schema.sql
CREATE EXTENSION IF NOT EXISTS postgis;

-- Building footprints (from Overture, which merges OSM, Microsoft and Google footprints).
CREATE TABLE IF NOT EXISTS buildings (
  id          text PRIMARY KEY,
  name        text,
  name_source text,               -- 'footprint' | 'place' | null
  height_m    double precision,   -- from data, or estimated from levels
  levels      integer,
  source      text,               -- dataset the footprint came from
  geom        geometry(MultiPolygon, 4326) NOT NULL
);
CREATE INDEX IF NOT EXISTS buildings_geom_idx ON buildings USING gist (geom);
CREATE INDEX IF NOT EXISTS buildings_geog_idx ON buildings USING gist ((geom::geography));

-- Named points of interest (Overture places). Used to name unnamed footprints.
CREATE TABLE IF NOT EXISTS places (
  id         text PRIMARY KEY,
  name       text NOT NULL,
  category   text,
  confidence double precision,
  geom       geometry(Point, 4326) NOT NULL
);
CREATE INDEX IF NOT EXISTS places_geom_idx ON places USING gist (geom);

-- Latest known state of each vessel, fed by the AIS stream.
CREATE TABLE IF NOT EXISTS vessels (
  mmsi        bigint PRIMARY KEY,
  name        text,
  ship_type   integer,
  callsign    text,
  imo         bigint,
  destination text,
  sog_knots   double precision,
  cog_deg     double precision,
  heading_deg double precision,
  geom        geometry(Point, 4326),
  updated_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS vessels_geom_idx ON vessels USING gist (geom);
CREATE INDEX IF NOT EXISTS vessels_updated_idx ON vessels (updated_at);

-- Regions that have been imported, so imports can run on demand per area.
CREATE TABLE IF NOT EXISTS regions (
  name        text PRIMARY KEY,
  bbox        geometry(Polygon, 4326) NOT NULL,
  imported_at timestamptz NOT NULL DEFAULT now(),
  release     text
);
