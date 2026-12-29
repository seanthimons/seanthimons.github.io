list(
  R = "R version 4.5.0 (2025-04-11)",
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
    modes = c("pedestrian", "auto"),
    minutes = c(5, 10),
    drive_buffer_m = 25000,
    walk_buffer_m = 2000,
    max_snap_m = 500,
    background = "#14232B",
    ink = "#EAE5D8",
    muted = "#A8B6B9",
    rural = "#20323C",
    urban = "#394B54",
    colors = c(pedestrian = "#EBC06D", auto = "#75C3CB"),
    historical = "#DE8D93"
  )
)
