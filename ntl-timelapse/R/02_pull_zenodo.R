# ==============================================================================
# 02_pull_zenodo.R
# Downloads bloomtopcode_fix.zip (~834 MB) from Zenodo record 20558766
# ("Harmonized Nighttime Lights, 1992–2025"), checks its MD5 against the
# checksum the Zenodo API publishes for the record, then unzips.
# Writes: data/raw/bloomtopcode_fix.zip, data/raw/zenodo_record_20558766.json,
#         data/raw/bloomtopcode_fix/ (unzipped rasters). All gitignored.
# Cache: neither the record JSON nor the zip is re-downloaded if present.
# Run from the piece root:  Rscript R/02_pull_zenodo.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")

rec_out <- file.path(RAW_DIR, sprintf("zenodo_record_%s.json", ZEN_RECORD))
if (file.exists(rec_out)) cat("raw already present, skipping download:", rec_out, "\n") else {
  curl_download(ZEN_API, rec_out); Sys.sleep(POLITE_SLEEP)
}
rec  <- fromJSON(rec_out)
meta <- rec$files[rec$files$key == ZEN_FILE, ]
stopifnot(nrow(meta) == 1)
md5_pub  <- sub("^md5:", "", meta$checksum)
size_pub <- meta$size
cat("Zenodo published: size", size_pub, "bytes, md5", md5_pub, "\n")

if (file.exists(ZIP_OUT)) cat("raw already present, skipping download:", ZIP_OUT, "\n") else {
  tmp <- paste0(ZIP_OUT, ".part")
  curl_download(ZEN_URL, tmp, quiet = TRUE)
  file.rename(tmp, ZIP_OUT)
}

size_got <- file.size(ZIP_OUT)
md5_got  <- unname(tools::md5sum(ZIP_OUT))
cat("Downloaded:       size", size_got, "bytes, md5", md5_got, "\n")
stopifnot(size_got == size_pub)
stopifnot(identical(md5_got, md5_pub))
cat("MD5 MATCH\n")

if (dir.exists(UNZ_DIR) && length(list.files(UNZ_DIR, recursive = TRUE)) > 0) {
  cat("already unzipped:", UNZ_DIR, "\n")
} else {
  unzip(ZIP_OUT, exdir = UNZ_DIR)
}
z <- unzip(ZIP_OUT, list = TRUE)
cat("\n--- verify: zip contents ---\nentries:", nrow(z), "\n")
print(head(z, 40)); if (nrow(z) > 40) print(tail(z, 5))
