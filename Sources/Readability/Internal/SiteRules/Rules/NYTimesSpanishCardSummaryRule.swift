// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// A translated section can repeat a card summary. Section names and the
/// position of an item are not evidence that its summary is redundant.
enum NYTimesSpanishCardSummaryRule: ArticleCleanerSiteRule {
  static let id = "nytimes-spanish-card-summary"
  static let hosts: [String]? = ["nytimes.com"]

  static func clean(_ articleContent: Element) throws {
    for article in try articleContent.select("section > ol > li > article") {
      guard try !article.select("> figure").isEmpty() else { continue }
      try DOMHelpers.removeDuplicateChildren(of: article) { summary in
        try summary.tagName().lowercased() == "div" &&
          !summary.select("h2 > a").isEmpty() && !summary.select("p").isEmpty()
      }
    }
  }
}
