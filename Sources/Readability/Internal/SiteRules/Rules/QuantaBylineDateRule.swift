// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes Quanta trailing publication date from byline when fixture expects author-only byline.
///
/// SiteRule Metadata:
/// - Scope: Quanta byline normalization
/// - Phase: `byline` normalization
/// - Trigger: byline starts with `By ` and ends with date token on Quanta pages
/// - Evidence: `realworld/quanta-1`
/// - Risk if misplaced: byline drifts from fixture metadata by appending date
enum QuantaBylineDateRule: BylineSiteRule {
  static let id = "quanta-byline-date"
  static let hosts: [String]? = ["quantamagazine.org"]

  static func apply(byline: String?, sourceURL _: URL?, document _: Document) throws -> String? {
    guard var byline else { return nil }

    byline = byline.trimmingCharacters(in: .whitespacesAndNewlines)
    let dateSuffixPattern = #"\s+[A-Za-z]+\s+\d{1,2},\s+\d{4}$"#
    byline = byline.replacingOccurrences(of: dateSuffixPattern, with: "", options: .regularExpression)

    byline = byline.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
      .trimmingCharacters(in: .whitespacesAndNewlines)

    return byline.isEmpty ? nil : byline
  }
}
