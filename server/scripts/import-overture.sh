#!/usr/bin/env bash
# Import Overture buildings and places for one bounding box into PostGIS.
#
#   scripts/import-overture.sh <name> <west> <south> <east> <north> [release]
#   scripts/import-overture.sh lapu-lapu 123.93 10.24 124.06 10.34
#
# Needs: duckdb CLI (with network access to fetch its httpfs/spatial
# extensions), psql, and DATABASE_URL. Overture data is ODbL / CDLA.
set -euo pipefail

name=$1 west=$2 south=$3 east=$4 north=$5
release=${6:-$(curl -fsSL https://stac.overturemaps.org/catalog.json | sed -n 's/.*"latest": *"\([^"]*\)".*/\1/p')}
: "${release:?could not find latest Overture release; pass it as the 6th argument}"
: "${DATABASE_URL:?set DATABASE_URL}"

base="s3://overturemaps-us-west-2/release/${release}"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
bbox="bbox.xmin >= ${west} AND bbox.xmax <= ${east} AND bbox.ymin >= ${south} AND bbox.ymax <= ${north}"

echo "Overture ${release}: fetching ${name} (${west},${south} to ${east},${north})"
duckdb <<SQL
INSTALL httpfs; LOAD httpfs; INSTALL spatial; LOAD spatial;
SET s3_region='us-west-2';
COPY (
  SELECT id, names.primary AS name, height, num_floors AS levels,
         sources[1].dataset AS source, ST_AsText(geometry) AS wkt
  FROM read_parquet('${base}/theme=buildings/type=building/*', hive_partitioning=1)
  WHERE ${bbox}
) TO '${tmp}/buildings.csv' (HEADER, DELIMITER ',');
COPY (
  SELECT id, names.primary AS name, basic_category AS category, confidence, ST_AsText(geometry) AS wkt
  FROM read_parquet('${base}/theme=places/type=place/*', hive_partitioning=1)
  WHERE ${bbox} AND names.primary IS NOT NULL
) TO '${tmp}/places.csv' (HEADER, DELIMITER ',');
SQL

psql "$DATABASE_URL" -v ON_ERROR_STOP=1 <<SQL
CREATE TEMP TABLE b_in (id text, name text, height float8, levels int, source text, wkt text);
\copy b_in FROM '${tmp}/buildings.csv' CSV HEADER
INSERT INTO buildings (id, name, height_m, levels, source, geom)
SELECT id, name, height, levels, source, ST_Multi(ST_MakeValid(ST_GeomFromText(wkt, 4326)))
FROM b_in
WHERE GeometryType(ST_Multi(ST_MakeValid(ST_GeomFromText(wkt, 4326)))) = 'MULTIPOLYGON'
ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name, height_m = EXCLUDED.height_m,
  levels = EXCLUDED.levels, source = EXCLUDED.source, geom = EXCLUDED.geom, name_source = NULL;

CREATE TEMP TABLE p_in (id text, name text, category text, confidence float8, wkt text);
\copy p_in FROM '${tmp}/places.csv' CSV HEADER
INSERT INTO places (id, name, category, confidence, geom)
SELECT id, name, category, confidence, ST_GeomFromText(wkt, 4326) FROM p_in
ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name, category = EXCLUDED.category,
  confidence = EXCLUDED.confidence, geom = EXCLUDED.geom;

INSERT INTO regions (name, bbox, release)
VALUES ('${name}', ST_MakeEnvelope(${west}, ${south}, ${east}, ${north}, 4326), '${release}')
ON CONFLICT (name) DO UPDATE SET bbox = EXCLUDED.bbox, release = EXCLUDED.release, imported_at = now();
SQL

psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f "$(dirname "$0")/../db/enrich.sql"
psql "$DATABASE_URL" -c "SELECT count(*) AS buildings, count(name) AS named, count(height_m) AS with_height FROM buildings WHERE geom && ST_MakeEnvelope(${west}, ${south}, ${east}, ${north}, 4326)"
