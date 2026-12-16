// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes residual "View Graphic" promo blocks left by gallery embed extraction.
///
/// SiteRule Metadata:
/// - Scope: Washington Post residual "View Graphic" promo cards
/// - Phase: `unwanted` cleanup
/// - Trigger: `_graphic.html` link + image + only the "view graphic" label
/// - Evidence: `realworld/wapo-1`, `realworld/wapo-2`
/// - Risk if misplaced: promo cards remain in article body
enum WashingtonPostViewGraphicPromoRule: ArticleCleanerSiteRule {
  static let id = "washingtonpost-view-graphic-promo"
  static let hosts: [String]? = ["washingtonpost.com"]

  static func clean(_ articleContent: Element) throws {
    for candidate in try articleContent.select("div").reversed() where candidate !== articleContent {
      guard try candidate.select("a[href*=_graphic.html] img").count == 1,
            try candidate.select("img, video, audio, iframe, object, embed").count == 1,
            try candidate.text().lowercased() == "view graphic" else { continue }
      try candidate.remove()
    }
  }
}
