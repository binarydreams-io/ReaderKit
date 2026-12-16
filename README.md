# ReaderKit

[![CI](https://github.com/binarydreams-io/ReaderKit/actions/workflows/ci.yml/badge.svg)](https://github.com/binarydreams-io/ReaderKit/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/binarydreams-io/ReaderKit)](https://github.com/binarydreams-io/ReaderKit/releases)

<a href="https://binarydreams.io" target="_blank" rel="noopener noreferrer">
  <img src="Icon.svg" alt="ReaderKit icon" width="120" align="left">
</a>

ReaderKit is a Swift SDK for native reading apps on Apple platforms.
It downloads a web page, extracts the article, converts HTML into typed blocks, and renders those blocks with SwiftUI.
The complete pipeline uses no `WKWebView`, JavaScript runtime, CSS, or HTML-backed attributed string.

The extraction engine is an adapted, non-line-for-line Swift implementation
of [Mozilla Readability](https://github.com/mozilla/readability).
ReaderKit adds host-gated site rules, structured inspection reports, and a native `RichText` renderer.

Version `2.1.0` requires Swift 6.4 and Xcode 27 or later.
It supports iOS 17 or later and macOS 14 or later.

<br clear="left">
<br>

## Three Products

ReaderKit exposes three library products from one package:

| Product | Use it when you need |
| --- | --- |
| `ReaderKit` | A complete URL-to-SwiftUI reader through `ReaderView` |
| `Readability` | Article extraction, metadata, cleaned HTML, or inspection data |
| `RichText` | Typed article blocks or native rendering for HTML you already have |

Applications can use each product independently.
The umbrella `ReaderKit` product publicly imports the other two products.

## Installation

Add ReaderKit to your package:

```swift
.package(
  url: "https://github.com/binarydreams-io/ReaderKit",
  from: "2.1.0"
)
```

Version 2.1 preserves the public API of 2.0. If your app also depends on Nuke,
use a requirement that allows Nuke 14.
See the [2.1 release notes](CHANGELOG.md#210---2026-12-16) for changes to date parsing and Dynamic Type.
To upgrade from 1.x, use the [2.0 migration table](CHANGELOG.md#200---2026-09-23).

Add only the product that your target needs:

```swift
.product(name: "ReaderKit", package: "ReaderKit")
.product(name: "Readability", package: "ReaderKit")
.product(name: "RichText", package: "ReaderKit")
```

## Native Reader SDK

Use `ReaderView` for the complete pipeline:

```swift
import ReaderKit
import SwiftUI

struct ArticleScreen: View {
  let url: URL

  var body: some View {
    ScrollView {
      ReaderView(
        link: url,
        style: ReaderStyle(
          textColor: .primary,
          secondaryTextColor: .secondary,
          linkColor: .green,
          fontDesign: .serif,
          baseFontSize: 18,
          lineSpacing: 9
        )
      )
      .padding(24)
    }
  }
}
```

`ReaderView` fetches the URL with `URLSession.shared`.
It detects common legacy character encodings before extraction.
It then passes a cleaned DOM directly from Readability to RichText without an HTML serialization round trip.

The view sizes to its content.
Place it in your application's `ScrollView` and supply the surrounding navigation, title, and controls.
Changing `ReaderStyle` updates the SwiftUI view without another network request or extraction pass.

Read the [ReaderKit API guide](Documentation/ReaderKit.md) for integration details.

## Readability Implementation

Use `Readability` when your app controls networking or stores article HTML:

```swift
import Readability

let extractor = try Readability(
  html: html,
  baseURL: articleURL,
  options: .default
)
let article = try extractor.parse()

print(article.title)
print(article.byline ?? "Unknown author")
if let publishedDate = article.publishedDate {
  print(publishedDate)
}
print(article.content)
```

The parser combines the following features.

- Main-content scoring and sibling merging.
- Metadata from JSON-LD, Open Graph, Twitter Cards, Dublin Core, and document titles.
- Relative URL resolution for links, images, source sets, and posters.
- Cleanup for navigation, social controls, ads, related content, and malformed article markup.
- Host-gated rules for sites that need behavior beyond the generic algorithm.
- Up to four attempts with progressively relaxed cleanup. The longest usable short result can win.
- A structured `InspectionReport` for candidate scores, rule decisions, retries, and cleanup stages.
- A `~Copyable` single-use parser that keeps the mutable DOM inside the extraction boundary.

Pass the final page URL as `baseURL` to select site rules.
An HTML `<base>` can change the resolution of relative links and media.
Use `parseWithInspection()` to see `selectedPassNumber` and `selectionReason`.

Read the complete [Readability API guide](Documentation/Readability.md).

## Native RichText

Use `RichText` when your app already has HTML and only needs a native article model or view:

```swift
import RichText
import SwiftUI

let blocks = try RichText(
  html: cleanedHTML,
  baseURL: articleURL
).blocks()

RichTextView(
  blocks: blocks,
  style: ReaderStyle(fontDesign: .serif)
)
```

RichText converts common HTML elements into `[ArticleBlock]` values.

- Headings and paragraphs with native `AttributedString` runs.
- Images with alternative text, captions, and link destinations.
- Block quotes and nested ordered or unordered lists.
- Code blocks with optional language hints.
- Tables with header detection and nested blocks in each cell.
- Video and link embeds.
- Thematic breaks.

The block model is `Sendable` and independent of presentation settings.
`RichTextView` renders a lazy SwiftUI view tree and scales the typography with Dynamic Type.
NukeUI loads and caches remote images.

Read the complete [RichText API guide](Documentation/RichText.md).

## Architecture

```text
URL or HTML
    |
    v
Readability
    |  ReadabilityResult: metadata, text, cleaned HTML
    |  package-internal DOM handoff
    v
RichText
    |  [ArticleBlock]
    v
RichTextView / ReaderView
    |  native SwiftUI
    v
iOS or macOS reading surface
```

The package exposes three library products.

- `Readability` has one external dependency, SwiftSoup.
- `Readability` and `RichText` share a package-internal, Foundation-only `ReaderKitMedia` target for responsive images and video hosts. Neither product depends on the other.
- `RichText` depends on SwiftSoup and NukeUI.
- `ReaderKit` composes the two layers and owns URL loading and localized states.

## ReaderKit Demo

The complete SwiftUI demo is in `Examples/ReaderKitDemo`.

1. Open `ReaderKitDemo.xcodeproj`.
2. Select the shared `ReaderKitDemo` scheme.
3. Run the iOS or macOS destination.
4. Enter an HTTPS article URL and select **Read**.

The iOS app presents the reader with `fullScreenCover`.
The macOS app opens each article in a new window.
The demo includes Nuwleef-style themes, font selection, text sizing, Liquid Glass controls, and the Binary Dreams green tint.

The demo requires iOS 26 or macOS 26 because Liquid Glass is part of the example design.
This requirement does not increase the package deployment targets.

## Networking

The host app owns its network permissions and App Transport Security policy.
The macOS demo includes the outgoing-network sandbox entitlement.

`ReaderView` expects a nonempty response and an HTTP status in the 2xx range for web requests.
It resolves relative URLs against the final URL after redirects, subject to the HTML base.
Applications should validate schemes, credentials, redirects, and private-network access for their threat model.
See [Limitations](LIMITATIONS.md) for the current network and rendering boundaries.

## Verification

The package builds and tests with warnings treated as errors.

```bash
swift build -Xswiftc -warnings-as-errors
swift test -Xswiftc -warnings-as-errors
```

The full check also runs formatting, lint, license, consumer and Xcode builds.
See [Contributing](CONTRIBUTING.md) for the tools and the separate minimum-dependency check.

```bash
./scripts/quality-gate.sh
```

## License And Attribution

Licenses apply by file path. The repository is not dual-licensed as a whole.

The [Apache License 2.0](LICENSE) applies to:

- `Sources/Readability/**`
- `Tests/ReadabilityTests/**`, except embedded third-party page content
- `Documentation/Readability.md`
- Other first-party files not assigned to the MIT License below

The [MIT License](LICENSE-MIT) applies to:

- `Sources/ReaderKit/**`
- `Sources/ReaderKitMedia/**`
- `Sources/RichText/**`
- `Tests/ReaderKitTests/**`
- `Tests/RichTextTests/**`
- `Documentation/ReaderKit.md`
- `Documentation/RichText.md`
- `Examples/**`
- `CompileFixtures/**`

The `ReaderKit` product depends on the Apache-licensed `Readability` target.
A distribution of that product contains Apache-2.0 and MIT components.

The path assignments apply to ReaderKit-authored code, adaptations, and fixture changes.
Embedded third-party page content remains under its original terms.
ReaderKit is not an official Mozilla product.
Binary distributions must include both project licenses and all applicable third-party notices.
Run `./scripts/copy-license-notices.sh <archive-root>` to prepare that notice bundle.

See [Notices](NOTICE.md), [Credits](CREDITS.md), and [Provenance](PROVENANCE.md) for upstream attribution.
See [Changelog](CHANGELOG.md), [Contributing](CONTRIBUTING.md), [Support](SUPPORT.md), and [Code of Conduct](CODE_OF_CONDUCT.md) for project policies.
