# Run from the deck source directory with ctx_api_key set. Only save the
# per-chemical record counts needed for the slide, never the full response.
library(ComptoxR)

dbp_coverage <- function(ids, chemicals) {
  returned <- vapply(chemicals, function(x) x$requestChemical$rid, character(1))
  stopifnot(!anyDuplicated(returned), setequal(ids, returned))
  endpoints <- c("acuteMammalianOral", "chronicAquatic", "carcinogenicity")
  counts <- vapply(
    chemicals,
    function(x) {
      keys <- vapply(x$scores, function(s) s$hazardId, character(1))
      stopifnot(all(endpoints %in% keys))
      vapply(
        x$scores[match(endpoints, keys)],
        function(s) length(s$records),
        integer(1)
      )
    },
    integer(length(endpoints))
  )
  rownames(counts) <- endpoints
  data.frame(dtxsid = returned, t(counts))
}

refresh_dbp <- function() {
  dbp <- ct_chemical_list_search_by_name(
    "DBP",
    projection = "chemicallistwithdtxsids",
    extract_dtxsids = TRUE
  )
  invisible(chemi_server("https://cim-dev.sciencedataexperts.com/api"))
  on.exit(invisible(chemi_server(NULL)))
  hazard <- chemi_hazard_bulk(dbp$dtxsid, format = "raw")
  write.csv(
    dbp_coverage(dbp$dtxsid, hazard$hazardChemicals),
    "dbp-coverage.csv",
    row.names = FALSE
  )
}

if (sys.nframe() == 0) {
  refresh_dbp()
}
