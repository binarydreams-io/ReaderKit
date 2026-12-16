// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import Foundation
import SwiftSoup

/// Converts article HTML into native content. Initialize with `init(html:baseURL:)`,
/// then call `blocks()` to read the paragraphs, media, and other blocks in order.
public struct RichText {
  private let root: Element
  let baseURL: URL?

  /// Parses the complete HTML body, including siblings of any article wrapper.
  ///
  /// - Parameters:
  ///   - html: The HTML to convert.
  ///   - baseURL: The URL that resolves relative image and link URLs.
  /// - Throws: `CancellationError` if the task was cancelled, or a SwiftSoup
  ///   parsing error if the HTML cannot be parsed.
  public init(html: String, baseURL: URL? = nil) throws {
    try Task.checkCancellation()
    let document = try SwiftSoup.parse(html, baseURL?.absoluteString ?? "")
    self.root = document.body() ?? document
    self.baseURL = baseURL
  }

  /// ReaderKit can hand the cleaned DOM directly to the renderer.
  package init(content: Element, baseURL: URL?) {
    self.root = content
    self.baseURL = baseURL
  }

  /// Returns the block-level content of the article.
  ///
  /// - Throws: `CancellationError` if the current task is cancelled,
  ///   or a SwiftSoup error if a DOM query fails.
  public func blocks() throws -> [ArticleBlock] {
    try Task.checkCancellation()
    return try parseBlocks(in: root)
  }

  func url(for attribute: String, in element: Element) throws -> URL? {
    guard element.hasAttr(attribute) else { return nil }
    let raw = try element.attr(attribute).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !raw.isEmpty else { return nil }
    return resolve(raw, in: element)
  }

  func resolve(_ source: String, in element: Element) -> URL? {
    let base = element.getBaseUri()
    let page = base.isEmpty ? baseURL : URL(string: base) ?? baseURL
    guard let url = URL(string: source, relativeTo: page)?.absoluteURL,
          let scheme = url.scheme, scheme.lowercased() != "javascript" else { return nil }
    return url
  }
}
