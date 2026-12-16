// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Trims Wikia/Fandom byline trailing relative-time suffix (e.g. "• 8h").
///
/// SiteRule Metadata:
/// - Scope: Wikia/Fandom byline text cleanup
/// - Phase: byline normalization
/// - Trigger: byline contains bullet-separated relative-time suffix
/// - Evidence: `realworld/wikia`
/// - Risk if misplaced: preserves noisy timestamp in author field
enum WikiaBylineTimeSuffixRule: BylineSiteRule {
  static let id = "wikia-byline-time-suffix"
  static let hosts: [String]? = ["wikia.com", "fandom.com"]

  static func apply(byline: String?, sourceURL _: URL?, document: Document) throws -> String? {
    guard let byline else { return byline }

    let siteName = ((try? document.select("meta[property='og:site_name']").first()?.attr("content")) ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()
    guard siteName.contains("wikia") || siteName.contains("fandom") else {
      return byline
    }

    let compact = byline
      .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard let suffix = compact.firstMatch(of: /\s*•\s*[0-9]+\s*(?:mo|[smhdwy])(?: ago)?$/) else { return compact }
    let author = compact[..<suffix.range.lowerBound]
    return author.isEmpty ? compact : String(author)
  }
}
