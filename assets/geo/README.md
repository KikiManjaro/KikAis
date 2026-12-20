# Offline basemap data

`world_land_50m.geojson` is the Natural Earth 1:50m land layer
(`ne_50m_land`), used by KikAis for the embedded offline basemap so the map
still has detailed coastlines and islands without any network connection.

- Source: https://github.com/nvkelso/natural-earth-vector (`geojson/ne_50m_land.geojson`)
- Natural Earth is in the **public domain** (no permission needed to use or
  redistribute the data).
- The file is kept as-is from upstream; no simplification was applied (~1.6 MB,
  ~60k vertices, ~1400 land features).
