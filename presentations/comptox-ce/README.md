# CompTox CE slides

The site publishes the standalone HTML and PowerPoint files in this directory.
The source uses Quarto 1.9.38 or later and the R dependencies in the repository
lockfile. The Pages build uses Quarto 1.6.42, so it skips the source directory.

To rebuild from the repository root with the project R library available, run

```sh
work=$(mktemp -d)
cp -R presentations/comptox-ce/_source/. "$work/"
(cd "$work" && quarto render comptox-ce.qmd --to all) &&
  cp "$work"/comptox-ce.{html,pptx} presentations/comptox-ce/
```

The cached API results keep the examples consistent. To refresh them, set
`ctx_api_key` locally and remove the cache in the temporary copy before rendering.
Review the results and update the cached data along with the published files.
