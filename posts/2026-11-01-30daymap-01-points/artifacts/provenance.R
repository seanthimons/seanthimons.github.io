list(
  urls = c(
    earthquakes = "https://earthquake.usgs.gov/fdsnws/event/1/query?format=csv&starttime=2021-01-01&endtime=2025-12-31T23:59:59.999&minlatitude=-28&maxlatitude=-14&minlongitude=-76&maxlongitude=-62&minmagnitude=4&mindepth=0&maxdepth=700&eventtype=earthquake&orderby=time-asc",
    coastline = "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/ca96624a56bd078437bca8184e78163e5039ad19/geojson/ne_110m_coastline.geojson",
    land = "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/ca96624a56bd078437bca8184e78163e5039ad19/geojson/ne_110m_land.geojson"
  ),
  retrieved_utc = c(
    "2026-11-04 16:15:42 UTC",
    "2026-11-04 16:15:42 UTC",
    "2026-11-04 16:29:41 UTC"
  ),
  sha256 = c(
    earthquakes = "c40781ff646364f39af7dff42c46a7d1c32069352816a78caaa36d019c6965e3",
    coastline = "851f581ff5ffb844deed8ae1a9ce22e3c4bb3d74fa342cadb5d8e39b41ae7c3c",
    land = "9e0729ee253ca7d7a5c4ae9395fb1902264c5377c52e224d13dd85010e2835d9"
  ),
  config = list(
    bounds = c(west = -76, east = -62, south = -28, north = -14),
    band = c(-24, -20),
    parallel = -21,
    radius_km = 6371.0088,
    background = "#101D29",
    land = "#2C3B44",
    ink = "#E6E0D4",
    muted = "#9DAEB9",
    colors = c("#F5CD78", "#EC8C69", "#CE638B", "#897AC1", "#68B8CD")
  ),
  count = 3478L,
  section_count = 1612L,
  depth_range_km = c(2.139, 619.384),
  R = "R version 4.6.1 (2026-06-24)",
  packages = c(jsonlite = "2.0.0", digest = "0.6.39")
)
