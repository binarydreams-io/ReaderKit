// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import Foundation

/// An image in an article.
public struct ArticleImage: Sendable, Equatable {
  /// The absolute URL of the image file.
  public let url: URL
  /// The alternative text of the image, from the HTML `alt` attribute.
  public let altText: String?
  /// Plain text from a trailing `<figcaption>` in a single-image figure.
  public let caption: String?
  /// The destination of a link wrapping the image, if present.
  public let linkURL: URL?

  /// Creates an image with an optional alternative text and caption.
  public init(url: URL, altText: String? = nil, caption: String? = nil) {
    self.init(url: url, altText: altText, caption: caption, linkURL: nil)
  }

  /// Creates an image with a separate link destination.
  public init(url: URL, altText: String? = nil, caption: String? = nil, linkURL: URL?) {
    self.url = url
    self.altText = altText
    self.caption = caption
    self.linkURL = linkURL
  }
}
