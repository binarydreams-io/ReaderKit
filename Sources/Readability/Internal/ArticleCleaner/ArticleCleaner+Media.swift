// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import ReaderKitMedia
import SwiftSoup

extension ArticleCleaner {

  // MARK: - Lazy Image Fixing

  func fixLazyImages(_ element: Element) throws {
    for image in try element.select("img, picture, figure") {
      let source = try image.attr("src")
      let srcset = try image.attr("srcset")
      let hasSourceSet = !srcset.isEmpty && srcset != "null"
      let placeholder = isTinyPlaceholder(source)
      if !placeholder, !source.isEmpty || hasSourceSet,
         try !image.className().lowercased().contains("lazy")
      {
        continue
      }

      let pending = DOMHelpers.lazyImageSources(in: image)
      if placeholder, hasSourceSet || pending.src != nil || pending.srcset != nil {
        try image.removeAttr("src")
      }
      guard pending.src != nil || pending.srcset != nil else { continue }
      let target: Element
      if image.tagName().lowercased() == "img" {
        target = image
      } else {
        guard try DOMHelpers.selectExcludingRoot("img, picture", in: image).isEmpty else { continue }
        target = try image.appendElement("img")
      }
      if let src = pending.src {
        try target.attr("src", src)
      }
      if let srcset = pending.srcset {
        try target.attr("srcset", srcset)
      }
    }
  }

  private func isTinyPlaceholder(_ source: String) -> Bool {
    guard source.prefix(5).lowercased() == "data:",
          let match = source.prefixMatch(of: /data:([^;,]+);base64,/.ignoresCase()),
          match.1.lowercased() != "image/svg+xml" else { return false }
    return source[match.range.upperBound...].prefix(133).count < 133
  }

  /// Keep the approved source available to both the HTML and native renderers.
  func removeDisallowedEmbeds(_ element: Element) throws {
    for embed in try element.select("iframe, object, embed").reversed() {
      guard let url = allowedVideoSource(in: embed) else {
        try embed.remove()
        continue
      }
      if embed.tagName() == "object" {
        try embed.attr("data", url)
      }
    }
  }

  private func allowedVideoSource(in element: Element) -> String? {
    let tag = element.tagName().lowercased()
    if let source = try? element.attr(VideoSource.attribute(for: tag)), allowsVideoURL(source) {
      return source
    }
    guard tag == "object", let children = try? element.select(VideoSource.objectFallbacks) else {
      return nil
    }
    for child in children {
      if let source = try? child.attr(VideoSource.attribute(for: child.tagName())), allowsVideoURL(source) {
        return source
      }
    }
    return nil
  }

  private func allowsVideoURL(_ source: String) -> Bool {
    let source = source.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !source.isEmpty else { return false }
    if !options.allowedVideoURLPattern.isEmpty {
      return videoPattern?.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)) != nil
    }
    guard let url = URL(string: source.hasPrefix("//") ? "https:" + source : source) else { return false }
    return VideoProvider(url: url) != nil
  }
}
