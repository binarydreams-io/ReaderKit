# Limitations

- ReaderKit supports iOS 17 or later and macOS 14 or later.
- ReaderKit does not support Linux, Windows, watchOS, tvOS, or visionOS.
- `ReaderView` loads public URLs through `URLSession.shared`.
- `ReaderView` does not expose custom headers, cookies, sessions, or offline HTML.
- The host app controls App Transport Security and network entitlements.
- Extraction quality depends on the source HTML and can change when a site changes its markup.
- JavaScript-only content might not exist in the downloaded HTML.
- `ReaderView` buffers the entire response and accepts mislabelled HTML without a MIME allowlist.
- `maxElementsToParse` defaults to unlimited and is first checked after SwiftSoup constructs the DOM.
- Responsive images use a single resolvable source. There is no browser-style viewport or density selection.
- Native tables preserve cell blocks and row order. They do not reproduce the layout of merged cells.
- Video embeds open as native links. ReaderKit does not include a video player.
- RichText supports common article blocks. It does not implement arbitrary CSS layout.
