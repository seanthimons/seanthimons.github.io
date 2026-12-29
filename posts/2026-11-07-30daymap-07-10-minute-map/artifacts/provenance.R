list(
  R = "R version 4.6.1 (2026-06-24)",
  sf = "1.1.3",
  external = c(
    GEOS = "3.13.1",
    GDAL = "3.10.3",
    proj.4 = "9.6.0",
    GDAL_with_GEOS = "true",
    USE_PROJ_H = "true",
    PROJ = "9.6.0"
  ),
  config = list(
    crs = 26916L,
    origin = c(lon = -84.5125001, lat = 39.1014843),
    bounds = c(-84.65, 38.99, -84.37, 39.21),
    modes = c("pedestrian", "bicycle", "auto"),
    colors = c(pedestrian = "#EBC06D", bicycle = "#73C0C6", auto = "#E78D73"),
    background = "#15232B",
    ink = "#EAE5D8",
    muted = "#A1ADB0",
    roads = "#45565E",
    water = "#253E4A"
  )
)
