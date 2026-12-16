// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Restores Yahoo byline time suffix from story header abbr when generic byline cleanup trims it.
///
/// SiteRule Metadata:
/// - Scope: Yahoo story byline timestamp
/// - Phase: `byline` normalization
/// - Trigger: `section#mediacontentstory cite.byline abbr`
/// - Evidence: `realworld/yahoo-3`
/// - Risk if misplaced: byline misses fixture-expected time component
enum YahooBylineTimeRule: BylineSiteRule {
  static let id = "yahoo-byline-time"
  static let hosts: [String]? = ["yahoo.com"]

  static func apply(byline: String?, sourceURL _: URL?, document: Document) throws -> String? {
    guard let byline,
          let date = byline.firstMatch(of: /[A-Za-z]+\s+\d{1,2},\s+\d{4}$/) else { return byline }
    for element in try document.select("cite.byline abbr") {
      let text = try element.text().trimmingCharacters(in: .whitespacesAndNewlines)
      guard text.hasPrefix(date.output),
            let time = text.dropFirst(date.output.count).wholeMatch(of: /\s+\d{1,2}:\d{2}\s*(?:am|pm)/.ignoresCase()) else { continue }
      return byline + time.output
    }
    return byline
  }
}
