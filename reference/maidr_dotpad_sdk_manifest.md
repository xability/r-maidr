# The DotPad SDK maidr.js is pinned to

maidr.js loads the SDK from one commit of a repository on jsDelivr, and
this is that pin, with the size and digests of every file a copy
consists of. It is read from `inst/dotpad-sdk.json`, a copy of the
`dist/dotpad-sdk.json` the maidr npm package ships as the single source
of truth for its own pin. `.github/scripts/fetch-maidr-bundle.sh`
refreshes the file with the bundle, so the two cannot drift. The
maidr.js this package bundles (see `MAIDR_VERSION`) ships it, and loads
this pin when nothing on the page names a copy; a downloaded copy or a
configured URL replaces that load with the same files.

## Usage

``` r
maidr_dotpad_sdk_manifest()
```

## Value

A list: `version`, `repository`, `commit`, `base_url`, `module`,
`asset_dir`, and `files`, a data frame with one row per file (`path`,
`bytes`, `md5`, `sha256`).

## Details

The files are served from `xability/dotpad-sdk-guide`, a mirror of the
vendor's `dotincorp/dotpad-sdk-guide`. The vendor publishes the SDK only
as a zip archive, which jsDelivr cannot serve a file out of, so the
mirror carries the extracted files, byte-verified against the archive;
the manifest's `upstream` entry records the vendor commit, the archive
path and its SHA-256.

The pin matters beyond immutability. An earlier commit of the vendor's
repository carried a corrupt `liblouis.data`, from the SDK's old file
layout: its `.gitattributes` said `* text=auto` and the file had no NUL
byte in it, so git rewrote its line endings on commit. It was an
Emscripten package addressed by absolute byte offsets, so every table
after the first dropped byte was read from the wrong place and the
braille line silently fell back to grade 1. The pinned files carry the
intact bytes.

The manifest lists the liblouis and MorphoBR licence notices and the
engine's build information beside the engine and table files.

Read once per session: every render path asks for the manifest several
times over, and the answer cannot change while the package is loaded.
