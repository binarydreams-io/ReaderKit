# RichText API

The `RichText` product converts article HTML into typed, native content.
You can use the block model without `ReaderView` or the Readability extraction engine.

## Parse HTML Into Blocks

```swift
import RichText

let blocks = try RichText(
  html: articleHTML,
  baseURL: sourceURL
).blocks()
```

```swift
public struct RichText {
  public init(html: String, baseURL: URL? = nil) throws
  public func blocks() throws -> [ArticleBlock]
}
```

Pass `baseURL` to resolve relative image, link, poster, and embed URLs.
Standalone parsing reads the entire body, including content beside an article wrapper.
Nested text runs keep their attributes. A block or media element ends the current
text run, and the next paragraph continues in document order.
Both initialization and block conversion can throw `CancellationError` or a SwiftSoup error.

## ArticleBlock

`ArticleBlock` is a `Sendable` and `Equatable` enum.

```swift
public enum ArticleBlock: Sendable, Equatable {
  case heading(level: Int, AttributedString)
  case paragraph(AttributedString)
  case image(ArticleImage)
  case blockquote([ArticleBlock])
  case list(ordered: Bool, items: [[ArticleBlock]])
  case codeBlock(code: String, language: String?)
  case table(ArticleTable)
  case embed(ArticleEmbed)
  case thematicBreak
}
```

Inline text uses Swift `AttributedString` values.
RichText maps emphasis, strong text, inline code, deletion, and links to native attributes.

## Payload Types

### ArticleImage

```swift
public struct ArticleImage: Sendable, Equatable {
  public let url: URL
  public let altText: String?
  public let caption: String?
  public let linkURL: URL?

  public init(url: URL, altText: String? = nil, caption: String? = nil)
  public init(url: URL, altText: String? = nil, caption: String? = nil, linkURL: URL?)
}
```

`url` is the image source. `linkURL` is the destination of an enclosing link.
A plain trailing caption can be part of a single image. Galleries, leading
captions and formatted credits keep their original sequence of blocks.
When `src` is absent, the renderer uses the first resolvable source-set candidate
on the image or an enclosing picture's sources.

### ArticleEmbed

```swift
public struct ArticleEmbed: Sendable, Equatable {
  public enum Kind: Sendable, Equatable {
    case video(posterURL: URL?)
    case link
  }

  public let url: URL
  public let kind: Kind
  public let title: String?

  public init(url: URL, kind: Kind, title: String? = nil)
}
```

### ArticleTable

```swift
public struct ArticleTable: Sendable, Equatable {
  public let rows: [[AttributedString]]
  public let cellBlocks: [[[ArticleBlock]]]
  public let hasHeaderRow: Bool

  public init(rows: [[AttributedString]], hasHeaderRow: Bool)
  public init(cellBlocks: [[[ArticleBlock]]], hasHeaderRow: Bool)
}
```

`cellBlocks[row][column]` preserves images, lists, and nested tables.
`rows` provides a text representation with line breaks between blocks.
The parser treats the first row with cells as a header when every cell is a `th`.
Nested rows belong to their own table. A table caption appears as separate
blocks in reading order, retaining emphasis, links and media.

## ReaderStyle

`ReaderStyle` contains values that affect native rendering.
It does not affect parsing or the block model.

```swift
public struct ReaderStyle: Sendable, Equatable {
  public var textColor: Color
  public var secondaryTextColor: Color
  public var linkColor: Color
  public var fontDesign: Font.Design
  public var baseFontSize: CGFloat
  public var lineSpacing: CGFloat

  public init(
    textColor: Color = .primary,
    secondaryTextColor: Color = .secondary,
    linkColor: Color = .accentColor,
    fontDesign: Font.Design = .serif,
    baseFontSize: CGFloat = 18,
    lineSpacing: CGFloat = 9
  )
}
```

`baseFontSize` and `lineSpacing` describe the default text size.
`RichTextView` scales both values with Dynamic Type, including custom values.
The host view supplies the page background.
This separation lets a reading app change themes without rebuilding `[ArticleBlock]`.

## RichTextView

```swift
public struct RichTextView: View {
  public init(blocks: [ArticleBlock], style: ReaderStyle = ReaderStyle())
}
```

`RichTextView` renders blocks in a leading-aligned `LazyVStack`.
It sizes to its content and does not create a root scroll view.

```swift
ScrollView {
  RichTextView(blocks: blocks, style: style)
    .padding(.horizontal, 24)
}
```

NukeUI loads article images. If loading fails, the reader shows the
alternative text when it differs from the caption. A linked image without
alternative text uses its caption as the link label.

Links and video cards use SwiftUI’s `openURL` environment action. A video
uses its own title for accessibility when available. RichText supplies
the default “Open video” label in English and Russian. As with other
localized packages, the app must support the requested language or allow
mixed localizations.

## Supported HTML

The following elements produce native article blocks.

- `h1` through `h6`.
- Paragraphs and compatible wrapper elements.
- `figure`, `picture`, `img`, and `figcaption`.
- `blockquote`.
- Ordered and unordered lists, including nested blocks. Loose content outside
  list items keeps its position and does not receive a marker.
- `pre` and `code` with preserved whitespace and an optional `language-…` class.
- Tables and header rows.
- `video`, `iframe`, `object`, and `embed` as video or link blocks.
- Horizontal rules.

RichText renders the article without applying site CSS or running scripts.

## License

Source files in `Sources/RichText` use the MIT License.
Distributions must also preserve the notices for linked package dependencies.
