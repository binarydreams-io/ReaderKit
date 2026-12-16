# Changelog

ReaderKit follows [Semantic Versioning](https://semver.org/).

## 2.1.0 - 2026-12-16

ReaderKit 2.1 preserves the public API of 2.0 and still runs on iOS 17 and
macOS 14. Building it requires Swift 6.4 and Xcode 27 or later.

### Added

- `InspectionReport` identifies the selected attempt, the reason for selection,
  and document-level decisions. Attempts include their preparation snapshots.
- `ArticleImage.linkURL` preserves the destination of linked images.
- `ArticleTable.cellBlocks` and its initializer support media and nested blocks.

### Changed

- Update SwiftSoup to 2.15.0 and Nuke to 14.0.0. SwiftPM can select later
  minor and patch versions within each major release. Apps with their own
  Nuke dependency must allow version 14.
- `ReaderStyle.baseFontSize` and `lineSpacing` now scale with Dynamic Type.
  Supply values for the default text size.
- `publishedDate` accepts calendar dates at midnight UTC and requires a time
  zone for timestamps. `publishedTime` retains the original metadata string.

### Fixed

- Preserve paragraph boundaries, captions, media, code whitespace, and inline styling.
- Keep host-specific extraction tied to the page URL and scope cleanup to the intended elements.
- Apply candidate weights consistently, handle nonpositive counts and validate document limits.
- Keep article text consistent with the final HTML and preserve the order of inline media.
- Honor HTTP status, redirects, and cancellation when loading or switching articles.
- Localize the default video accessibility label and avoid reading duplicate image captions.

### Development

- Update SwiftFormat to 0.64.8 in CI.
- Fix the actionlint download for Intel Mac runners.
- Exercise the bundled fixtures and provide a separate minimum-dependency test.
- Run the release checks without exact tool-version or citation-version comparisons.

## 2.0.0 - 2026-09-23

ReaderKit 2.0 renames public API to follow the Swift API Design Guidelines.
The old names are removed. Use the migration table below to update your code.

### Added

- `ReadabilityResult.publishedDate` parses `publishedTime` as an ISO 8601 date or date-time.
- Doc comments for the public RichText model types, `ReaderStyle`, `ReadabilityResult`, and `InspectionReport`.

### Changed

- **Breaking:** Renamed public API. Replace each 1.x name with its 2.0 name:

  | 1.x | 2.0 |
  | --- | --- |
  | `ReadabilityResult.length` | `ReadabilityResult.textLength` |
  | `ReadabilityOptions.charThreshold` | `ReadabilityOptions.minimumCharacterCount` |
  | `ReadabilityOptions.keepClasses` | `ReadabilityOptions.preservesClasses` |
  | `ReadabilityOptions.allowedVideoRegex` | `ReadabilityOptions.allowedVideoURLPattern` |
  | `ReadabilityError.contentTooShort(actualLength:threshold:)` | `ReadabilityError.contentTooShort(length:minimumLength:)` |
  | `ReadabilityError.elementNotFound(_:)` | `ReadabilityError.elementNotFound(selector:)` |
  | `ReadabilityError.tooManyElements(actual:limit:)` | `ReadabilityError.tooManyElements(count:limit:)` |
  | `ArticleImage.alt`, `ArticleImage.init(url:alt:caption:)` | `ArticleImage.altText`, `ArticleImage.init(url:altText:caption:)` |
  | `InspectionReport.CandidateInfo` | `InspectionReport.Candidate` |
  | `InspectionReport.ContentSnapshotSummary` | `InspectionReport.ContentSnapshot` |
  | `InspectionReport.FinalContentSnapshotSummary` | `InspectionReport.FinalContentSnapshot` |
  | `InspectionReport.CleanupSnapshotSummary` | `InspectionReport.CleanupSnapshot` |
  | `ContentSnapshotSummary.BlockSummary`, `FinalContentSnapshotSummary.BlockSummary` | `InspectionReport.BlockSummary` |
  | `InspectionReport.SiblingDecision.visible` | `InspectionReport.SiblingDecision.isVisible` |
  | `InspectionReport.PassAttempt.accepted` | `InspectionReport.PassAttempt.isAccepted` |
  | `InspectionReport.PassAttempt.charThreshold` | `InspectionReport.PassAttempt.minimumCharacterCount` |

  Patterns that match `ReadabilityError` cases without argument labels continue to work.

- `RichTextView.init(blocks:style:)` uses the default `ReaderStyle` when you omit `style`.
- `ImageBlockView` and `EmbedBlockView` use `scaledToFit()` for images. The layout does not change.
- Resolved SwiftSoup 2.13.9 in the package's own `Package.resolved`. The minimum version stays 2.11.2.
- The release toolchain is now Swift 6.4 with SwiftFormat 0.63.0 and SwiftLint 0.65.1. CI runs on the `xcode-27` GitHub runner. The package still requires Swift tools 6.2.
- The package-notice check no longer pins dependency versions in `Licenses/Package-Notices.tsv`. It verifies that every resolved package has a notice and that each notice matches the license shipped in the resolved checkout, so a dependency bump passes the quality gate without a manifest edit and a license change still fails it.

## 1.1.1 - 2026-08-26

### Changed

- Resolved Nuke 13.2.0 in the package's own `Package.resolved`; the minimum version stays 13.0.4.

## 1.1.0 - 2026-08-26

### Added

- Telegram posts read in `ReaderView`: a `t.me/<channel>/<id>` link now fetches the server-rendered `?embed=1` page, and a `t.me` site rule rebuilds the post from it — text as paragraphs, photos and videos as media, the "Forwarded from" line, and the channel name as the byline. The public post page carries no message text, so the reader used to show only the widget's "Copy" link.

### Changed

- Defined Apache-2.0 and MIT license scopes by component and added distribution notices.

## 1.0.0 - 2026-08-15

### Added

- Published `ReaderKit`, `Readability`, and `RichText` as separate library products.
- Added the native SwiftUI `ReaderView` SDK surface.
- Added the Readability extraction engine and inspection reports.
- Added the RichText block model, HTML parser, and native SwiftUI renderer.
- Added a cross-platform ReaderKit demo for iOS and macOS.
- Added DocC and repository documentation for all three products.
