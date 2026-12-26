# RMMarks

Where a mark falls on a page, and what stands under it.

A vocabulary and one rule: a box in fractions of a page, a word with a place, a
marker's band, the strip that band is cut into, and the rule for saying which
words a band covers. No engine, no drawing, no files.

RMMarks is a Swift binding to
[rmmarks-lib v1.1.4](https://github.com/altessa-s/rmmarks-lib/tree/v1.1.4): the
value types are Swift, and the rule runs in the vendored C23 library, so Swift
and every other rmmarks-lib consumer answer with the same passages, readings
and blocks. Consumers build the sources through SwiftPM or link the
`RMMarks.xcframework` a release attaches.

Part of **[Slate Drive](https://slatedrive.app)** ([repository](https://github.com/altessa-s/slatedrive)), the macOS app that shows a reMarkable library in Finder.

## Why it exists

A renderer finds a band on a drawn page: only it can say where the coloured
pixels are. An OCR engine reads words and gives each one a box. Answering "what
did the user mark?" needs both vocabularies at once, and neither the renderer
nor the engine may depend on the other.

This package sits below both, so the renderer, the OCR engines, the
transformers and the index share one vocabulary with no layer beneath them. It
is not a layer itself: there is nothing to configure, nothing to inject and
nothing that can fail.

## Dependencies

No package and not Foundation. SwiftPM compiles the pinned rmmarks-lib sources
in `Sources/CRMMarks` with the package's `.c2x` setting; the `RMMarks` target
imports that module internally, so it is not part of the public interface.

To refresh the vendored library, run
`Scripts/update-clib.sh ../rmmarks-lib v1.1.4` with the tag to vendor. The
script replaces the whole target and records the upstream revision in
`VERSION` and `COMMIT`. The upstream MIT licence and copyright notice ship with
the sources.

Nothing here throws. A box that means nothing overlaps nothing, and a band over
blank paper answers with no passage. rmmarks-lib refuses a call outright when
any box in it has an edge, a width, a height or a middle that is not finite,
and `MarkedText` then answers with nothing.

## What is in it

| Type | What it is |
|---|---|
| `PageBox` | A rectangle as fractions of the page: `x0 y0 x1 y1`. `within` and `inside` carry a box between a page and a picture cut out of it — a cut-out is a page to whoever reads it, and bringing the two to one page is a multiplication. |
| `PlacedText` | A run of text and the box it stands in. |
| `RecognizedLine` | A line as an engine read it: the text and its box. |
| `MarkBand` | A marker's band on the sheet, in fractions of it, with the colour the tablet used. |
| `MarkStrip` | A band as a cut-out: where it sits on the sheet, and where that lands on the page. Both, because a word read inside the strip has to come back to the page. |
| `MarkedHighlight` | A highlight over the text of an imported PDF — ready-made rectangles, not a stroke. |
| `MarkedPage` | One page and everything it says it marked: the bands, and the highlights the tablet spelled out of a PDF's own text. |
| `MarkedPassage` | What stands under a band: the text, which band, where, the second reading where two disagree, and any further bands that came down on the same words. |
| `MarkedText` | The rule. Given bands and recognised lines, it says which words each band covers — whole lines, single words, and the cases in between. `blocks` gathers what was marked line after line back into one box. |

`MarkedText` is the one thing that needs both vocabularies; its rule lives in
rmmarks-lib.

## Using this package

**As a source dependency:**

```swift
dependencies: [
    .package(url: "https://github.com/altessa-s/rmmarks-swift.git", from: "1.0.2"),
],
targets: [
    .target(
        name: "YourTarget",
        dependencies: [.product(name: "RMMarks", package: "rmmarks-swift")]
    ),
]
```

**As a binary.** The `RMMarks.xcframework` a release attaches is dynamic and
universal; building it and cutting a release are below.

## Building the framework

```sh
Scripts/build-xcframework.sh                        # -> build/RMMarks.xcframework
```

`Package.swift` is the real project; `project.yml` beside it declares the same
Swift and C sources as a framework target, because archiving a SwiftPM library product
leaves a bare `.o`. The script
generates that project with XcodeGen, archives it for macOS (arm64 and
x86_64), iOS (arm64) and the iOS Simulator (arm64 and x86_64), checks that each
is a dynamic framework with every slice it should have, and wraps them.

## Releasing

Push a tag. `1.2.0` and `v1.2.0` both work, and a hyphen makes it a pre-release (`1.2.0-beta.2`).

```sh
git tag 1.2.0
git push origin 1.2.0
```

The tag runs the tests, builds the framework, zips it with `ditto` (a plain `zip` mangles the symlinks in an `.xcframework`), and publishes it with the lines a consumer pastes:

```swift
.binaryTarget(
    name: "RMMarks",
    url: "https://github.com/altessa-s/rmmarks-swift/releases/download/1.2.0/RMMarks.xcframework.zip",
    checksum: "…"
)
```

The checksum is computed in the same step from the bytes that are uploaded: a remote binary target resolves by `url` and `checksum`, so a checksum worked out locally would not match the upload.

The tag is also the version the framework declares. `project.yml` carries 0.0.0, meaning "not a release", and the release overrides it. To reproduce a release build locally:

```sh
RMMARKS_VERSION=1.2.0 Scripts/build-xcframework.sh
```

## Tests

```sh
swift test
```

`MarkedTextTests` pins the rule to concrete pages: a page of handwritten notes
marked in three places, a page that tries one word against one line, and a
two-column bilingual page marked down one column. The bands are the coloured
pixels of a rendered page and the words are the boxes a text recogniser
returns for it, both as fractions of the page, so a threshold nudged by a
tenth fails a test rather than passing quietly.

## See also

- **[rmmarks-lib](https://github.com/altessa-s/rmmarks-lib)** — the portable C23 library this package binds.
- **[rmlines-swift](https://github.com/altessa-s/rmlines-swift)** — the reMarkable `.rm` v6 page format in Swift; its highlights and highlighter strokes are what this package places.
- **[rmlines-lib](https://github.com/altessa-s/rmlines-lib)** and **[rmlines-go](https://github.com/altessa-s/rmlines-go)** — the same page format for C23 and Go.
- **[rmdoc-swift](https://github.com/altessa-s/rmdoc-swift)** — the `.rmdoc` container a document and its pages travel in.
- **[Slate Drive](https://slatedrive.app)** ([repository](https://github.com/altessa-s/slatedrive)) — the app these packages are part of.

## Acknowledgements

reMarkable does not publish its file formats. This package is built on openly available information and on the research of third-party developers
who documented them.

## License

MIT — see [LICENSE](LICENSE).

reMarkable is a trademark of reMarkable AS. This project is not affiliated with, endorsed by or sponsored by reMarkable AS.
