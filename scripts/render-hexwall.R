# Run from the project root when the PNG stickers change. The homepage
# uses the SVG sticker directly and positions the individual links in CSS.
library(magick)
library(magrittr)

logos <- "assets/logos"
output <- file.path(logos, "wall")
dir.create(output, showWarnings = FALSE)

# Trim the transparent margins and match the point-up hexagon proportions.
for (logo in list.files(logos, pattern = "\\.png$", full.names = TRUE)) {
  name <- tools::file_path_sans_ext(basename(logo))
  image_read(logo) %>%
    image_trim() %>%
    image_resize("336x388!") %>%
    image_strip() %>%
    image_write(
      file.path(output, paste0(name, ".webp")),
      format = "webp",
      quality = 90
    )
}
