// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Use the article's explicit byline when metadata has no author.
enum HeraldSunUppercaseBylineRule: BylineSiteRule {
  static let id = "herald-sun-uppercase-byline"
  static let hosts: [String]? = ["heraldsun.com.au"]

  static func apply(byline: String?, sourceURL _: URL?, document: Document) throws -> String? {
    if let byline, !byline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      return byline
    }
    guard let text = try document.select("article em.byline").first()?.text().trimmingCharacters(in: .whitespacesAndNewlines),
          !text.isEmpty else { return nil }
    return text
  }
}
