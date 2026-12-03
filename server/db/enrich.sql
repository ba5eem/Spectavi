-- Post-import enrichment. Safe to rerun.

-- 1. Estimate height from floor count where height is missing (about 3 m a floor).
UPDATE buildings SET height_m = levels * 3.0
WHERE height_m IS NULL AND levels IS NOT NULL;

-- 2. Name unnamed footprints from the most confident place point inside them.
--    Most footprints in places like Cebu come from ML datasets with no names,
--    so this step roughly triples the share of named larger buildings.
WITH best AS (
  SELECT DISTINCT ON (b.id) b.id, pl.name
  FROM buildings b
  JOIN places pl ON ST_Contains(b.geom, pl.geom)
  WHERE b.name IS NULL AND coalesce(pl.confidence, 0) >= 0.7
  ORDER BY b.id, pl.confidence DESC NULLS LAST
)
UPDATE buildings b
SET name = best.name, name_source = 'place'
FROM best
WHERE b.id = best.id;

UPDATE buildings SET name_source = 'footprint' WHERE name IS NOT NULL AND name_source IS NULL;

ANALYZE buildings;
