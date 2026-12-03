# Spectavi server

Point your phone at a building or a ship, tap it, and find out what it is.

This is the backend: a Node.js + TypeScript API on Postgres/PostGIS. It turns a
tap (position, compass heading, camera pitch) into a ranked list of the
buildings and ships the user is most likely looking at, using free, open data.
An iPhone client (Swift + ARKit) and a React web demo will call it.

It descends from AISHUD, a 2022 patent-pending AR heads-up display for AIS ship
data. Ships are still here, now from a free online AIS feed instead of a radio.

## How a tap is identified

1. The client sends `lat`, `lon`, `headingDeg`, `pitchDeg`, its heading
   uncertainty, and eye height (a 13th-floor balcony is about 40 m).
2. The server casts a fan of 9 rays across +/- 2 sigma of the heading and asks
   PostGIS for every footprint each ray crosses, with the distance at which it
   enters. The building the user is standing in is ignored.
3. Along each ray, the first building tall enough to block the sight line wins
   (earth curvature and refraction included), so a balcony view looks over low
   roofs to the tower behind them. Rays vote with Gaussian weights.
4. Ships within the horizon are ranked by angular offset from the heading.
5. The response gives the top 3 of each, with a confidence and the original
   AISHUD colour band (red < 1 mile, yellow 1-2, green 2-3).

Phone compasses drift, so `POST /calibrate` lets the user tap a building they
know; it returns the offset to apply to later taps. This works anywhere and
needs no Apple or Google visual positioning coverage.

## API

| Method | Path | What it does |
| --- | --- | --- |
| `POST` | `/identify` | `{ lat, lon, headingDeg, pitchDeg?, headingSigmaDeg?, eyeHeightM?, maxDistanceM?, include? }` → `{ buildings[], ships[] }` |
| `GET` | `/nearby?lat&lon&radiusM?&shipRadiusM?&limit?` | Named buildings (largest first) and recent ships around the user, with bearing, distance and colour band, for drawing markers |
| `POST` | `/calibrate` | `{ lat, lon, buildingId, measuredHeadingDeg }` → `{ trueBearingDeg, offsetDeg }` |
| `GET` | `/buildings/:id` | Footprint as GeoJSON with name and height |
| `GET` | `/health` | Database check |

## Data

| Source | Used for | License |
| --- | --- | --- |
| [Overture Maps](https://docs.overturemaps.org/) buildings | Footprints, heights, floors (OSM + Microsoft + Google ML footprints) | ODbL |
| Overture Maps places | Names for unnamed footprints (point in polygon) | CDLA Permissive 2.0 / Apache 2.0 |
| [Open Waters AIS](https://openwaters.io/ais/) | Live ship positions (AISStream-compatible stream) | Per source; free for personal use |

Measured on Lapu-Lapu / Mactan Island (Overture 2026-11-18): 147,040
footprints, 641 named in the footprint data. Matching place points brings that
to 1,640, and 300 of the 947 buildings over 1,000 m² (32%).

The AIS client speaks the AISStream wire format. aisstream.io announced it
will shut down on 2026-12-31, so the default is Open Waters' compatible
endpoint; switch with `AIS_STREAM_URL`. A local receiver (RTL-SDR or dAISy)
can be added later as another source feeding the same table.

## Run it

```bash
cp .env.example .env            # then fill in AIS_API_KEY if you want ships
docker compose up -d db
npm install
export $(grep -v '^#' .env | xargs)
npm run db:schema
scripts/import-overture.sh lapu-lapu 123.93 10.24 124.06 10.34   # needs the duckdb CLI
npm run dev
```

```bash
curl -s localhost:3000/identify -H 'content-type: application/json' \
  -d '{"lat":10.3052,"lon":124.0101,"headingDeg":60,"eyeHeightM":30}'
```

## Tests

```bash
npm test                                  # unit tests
TEST_DATABASE_URL=postgresql://... npm test   # plus PostGIS integration tests (wipes that database)
```

CI runs both against a PostGIS service container.

## Status

First version of the backend. Next: on-demand region import triggered by the
first tap in a new area, Google Open Buildings heights for regions with sparse
height data, the React web demo, and the iPhone client.
