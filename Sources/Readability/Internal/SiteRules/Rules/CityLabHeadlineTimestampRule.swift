// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Normalizes CityLab headline/timestamp block to Mozilla-compatible structure.
///
/// SiteRule Metadata:
/// - Scope: CityLab article header metadata block
/// - Phase: `postProcess` normalization
/// - Trigger: `p > h2[itemprop=headline]` with `meta[itemprop=datePublished]`
/// - Evidence: `realworld/citylab-1`
/// - Risk if misplaced: unnecessary wrapper insertion around generic headings
enum CityLabHeadlineTimestampRule: SerializationSiteRule {
  static let id = "citylab-headline-timestamp"
  static let hosts: [String]? = ["citylab.com"]

  static func apply(to articleContent: Element) throws {
    guard let datePublished = try articleContent.select("meta[itemprop=datePublished]").first() else { return }
    let timestamp = try datePublished.attr("content")

    for wrapper in try articleContent.select("p").reversed() {
      guard DOMTraversal.hasSingleTagInsideElement(wrapper, tag: "h2"),
            let headline = wrapper.children().first,
            try headline.attr("itemprop").lowercased() == "headline" else { continue }
      let container = try DOMHelpers.setNodeTag(wrapper, newTag: "div")
      if let formattedTime = formatCityLabTime(timestamp) {
        try container.appendElement("div").appendElement("p").appendElement("span")
          .appendElement("time").attr("datetime", timestamp).text(formattedTime)
      }
    }

    for list in try articleContent.select("ul").reversed() {
      let items = list.children()
      guard !items.isEmpty(), !DOMHelpers.containsArticleMedia(list),
            list.textNodes().allSatisfy(DOMTraversal.isWhitespace),
            try items.allSatisfy(isAuthorFeed) else { continue }
      try list.remove()
    }
  }

  private static func isAuthorFeed(_ item: Element) throws -> Bool {
    guard item.tagName() == "li", DOMTraversal.hasSingleTagInsideElement(item, tag: "a"),
          let link = item.children().first else { return false }
    return try link.attr("href").lowercased().contains("/feeds/author/")
  }

  private static func formatCityLabTime(_ timestamp: String) -> String? {
    guard ReadabilityResult.parsePublishedTime(timestamp) != nil,
          let match = timestamp.firstMatch(of: /T(\d{2}):(\d{2}):\d{2}(?:\.\d+)?(Z|[+-]\d{2}:?\d{2})$/),
          let hour = Int(match.1) else { return nil }

    let zone = match.3 == "Z" ? "UTC" : String(match.3)
    let displayHour = hour % 12 == 0 ? 12 : hour % 12
    return "\(displayHour):\(match.2) \(hour >= 12 ? "PM" : "AM") \(zone)"
  }
}

/// Keeps CityLab's compact headline+timestamp header from being removed as a
/// duplicate of the article title — CityLab's `h2[itemprop=headline]` template
/// uses the `l-article__hed` class.
///
/// SiteRule Metadata:
/// - Scope: CityLab article header
/// - Phase: candidate collection (headline duplicate-title stripping)
/// - Trigger: `.l-article__hed` class or `itemprop=headline`
/// - Evidence: `realworld/citylab-1`
enum CityLabHeadlineTimestampRetentionRule: HeadlineTimestampRetentionSiteRule {
  static let id = "citylab-headline-timestamp-retention"
  static let hosts: [String]? = ["citylab.com"]

  static func shouldPreserveHeadlineTimestampBlock(_ header: Element) -> Bool {
    let className = ((try? header.className()) ?? "").lowercased()
    if className.contains("l-article__hed") {
      return true
    }
    return (try? header.attr("itemprop").lowercased()) == "headline"
  }
}
