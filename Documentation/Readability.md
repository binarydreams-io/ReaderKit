# Readability API

The `Readability` product extracts an article and its metadata from an HTML document.
It is an adapted, non-line-for-line Swift implementation of Mozilla Readability.
The target uses SwiftSoup and the internal `ReaderKitMedia` target. It has no SwiftUI or Nuke dependency.

## Parse An Article

```swift
import Readability

let extractor = try Readability(
  html: html,
  baseURL: sourceURL,
  options: .default
)
let result = try extractor.parse()
```

`Readability` is `~Copyable` and each instance is single-use.
The consuming parse methods enforce this ownership because extraction mutates the internal DOM.

```swift
public struct Readability: ~Copyable {
  public init(
    html: String,
    baseURL: URL? = nil,
    options: ReadabilityOptions = .default
  ) throws

  public consuming func parse() throws -> ReadabilityResult

  public consuming func parseWithInspection() throws -> (
    result: ReadabilityResult,
    report: InspectionReport
  )
}
```

Pass the final page URL as `baseURL`. Its host selects the site rules for the document
and all retry passes. An HTML `<base>` affects relative links and media only.
When the caller supplies no host, the parser can use an absolute HTTP or HTTPS
canonical URL or `og:url` to identify the site.

## ReadabilityResult

`ReadabilityResult` is a `Sendable` value.
Its public initializer accepts the stored fields listed below.
The initializer calculates `textLength` from `textContent`.

| Property | Type | Meaning |
| --- | --- | --- |
| `title` | `String` | Extracted article title |
| `byline` | `String?` | Author or byline text |
| `dir` | `String?` | Document text direction |
| `lang` | `String?` | Document language |
| `content` | `String` | Cleaned article HTML |
| `textContent` | `String` | Plain article text |
| `excerpt` | `String?` | Extracted summary |
| `textLength` | `Int` | Character count of `textContent` |
| `siteName` | `String?` | Extracted publication name |
| `publishedTime` | `String?` | Publication time from metadata, retained even if the date cannot be parsed |

`publishedDate` parses `publishedTime` on each access. A calendar date such as
`2026-03-15` means midnight UTC. A date-time must include seconds and a time zone,
as in `2026-03-15T10:15:30.250+03:00`. Fractions are optional. Invalid calendar
dates, incomplete times, missing zones, and trailing text return `nil`.

## ReadabilityOptions

Use `ReadabilityOptions.default` for standard behavior.
The public initializer also accepts each option below.

| Property | Default | Meaning |
| --- | --- | --- |
| `maxElementsToParse` | `0` | Element limit on the parsed document and again before scoring. Nonpositive values disable it. |
| `topCandidateCount` | `5` | Number of ranked candidates to retain. Nonpositive values select the fallback. |
| `minimumCharacterCount` | `500` | Text length that ends retries early. A shorter article can still be returned. |
| `preservesClasses` | `false` | Preserves CSS class attributes in output. |
| `parsesJSONLD` | `true` | Enables JSON-LD metadata extraction. |
| `classesToPreserve` | `[]` | Preserves selected classes when other classes are removed. |
| `allowedVideoURLPattern` | `""` | Empty selects recognized video hosts. A custom case-insensitive regular expression matches the source URL. An invalid expression rejects embeds. |
| `linkDensityModifier` | `0.0` | Added to link-density thresholds. A positive value tolerates more linked text. |
| `isDebugLoggingEnabled` | `false` | Enables parser diagnostics in OSLog. |

A finite `maxElementsToParse` counts scripts and hidden elements before removal.
The first check runs after SwiftSoup builds the DOM. Limit the response size
separately in your networking layer when needed.

```swift
let options = ReadabilityOptions(
  maxElementsToParse: 40_000,
  minimumCharacterCount: 300,
  classesToPreserve: ["caption"]
)
```

## InspectionReport

`parseWithInspection()` returns the normal result and an `InspectionReport`.
Use the report to debug extraction without changing the parser.

`selectedPassNumber` identifies the attempt that supplied the result.
`selectionReason` explains the choice.

| Reason | Meaning |
| --- | --- |
| `.thresholdMet` | The prepared text reached the threshold. |
| `.longestAttempt` | The longest usable short attempt won. Ties favor the earlier attempt. |
| `.postCleanupRetry` | Final cleanup emptied a preferred attempt. A later selection supplied the result. |
| `.siteFallback` | A site rule supplied the result outside the normal attempts. The pass number is `nil`. |

Each entry in `passes` records candidate scores, promotions, sibling decisions,
site rules, a merged-content snapshot, and `preparationSnapshots`.
`isAccepted` records whether the prepared text reached the threshold. It can be
`false` for the selected short attempt, or `true` for an attempt that became
empty during final cleanup.

`documentSiteRuleDecisions` covers changes outside individual passes.
`cleanupSnapshots` follows the chosen article through final cleanup.
`finalContentSnapshot` describes the cleaned page before HTML serialization.
The report and its nested values are read-only and `Sendable`.

## Errors

`ReadabilityError` conforms to `Error`, `CustomStringConvertible`, and `Sendable`.

| Case | Meaning |
| --- | --- |
| `.noContent` | The parser did not find readable content. |
| `.contentTooShort(length:minimumLength:)` | The attempts and site-specific recovery produced no usable article. |
| `.parsingFailed(underlying:)` | An underlying parser operation failed. |
| `.invalidHTML` | The input could not be interpreted as HTML. |
| `.elementNotFound(selector:)` | A required DOM element was absent. |
| `.tooManyElements(count:limit:)` | The document exceeded `maxElementsToParse`. |

## HTML String Helpers

Import `Readability` to use these methods on `String`.

```swift
let plainText = try html.htmlText()
let imageURLs = try html.htmlImageURLs()
```

`htmlText()` returns the normalized text of the body, including text in hidden elements.
`htmlImageURLs()` reads resolvable `img[src]` URLs in document order. Relative URLs
require a base in the HTML. The helper does not select `srcset` candidates.

## Concurrency

The result, options, errors, and inspection values are `Sendable`.
The parser itself is not `Sendable` because it owns a mutable SwiftSoup DOM.

Parsing is synchronous and can process a large document.
Call it away from the main actor when document size can affect interaction latency.
Initialization and the major extraction steps check cancellation. They can throw
`CancellationError`. SwiftSoup can also propagate an HTML parsing or DOM error.

## License

Source files in `Sources/Readability` use the Apache License 2.0.
The implementation includes material adapted from Mozilla Readability and
Neo Lee's `swift-readability`. The repository preserves both upstream notices.
