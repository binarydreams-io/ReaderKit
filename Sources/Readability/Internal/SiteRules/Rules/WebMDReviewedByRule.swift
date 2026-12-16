// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes WebMD reviewer attribution blocks that Mozilla fixtures exclude from article body.
///
/// SiteRule Metadata:
/// - Scope: WebMD reviewed-by module in article header
/// - Phase: `unwanted` cleanup
/// - Trigger: `.reviewedBy_fmt` and compact `div > p` blocks starting with "Reviewed by"
/// - Evidence: `realworld/webmd-1`, `realworld/webmd-2`
/// - Risk if misplaced: reviewer credit leaks ahead of first article paragraph
enum WebMDReviewedByRule: ArticleCleanerSiteRule {
  static let id = "webmd-reviewed-by"
  static let hosts: [String]? = ["webmd.com"]

  static func clean(_ articleContent: Element) throws {
    try articleContent.select("div.author_fmt, [class*=author_fmt]").remove()
    try articleContent.select("div.reviewedBy_fmt, [class*=reviewedBy_fmt]").remove()
    try articleContent.select("div.slideshow_links_rdr, div.contextual_links_fmt").remove()

    for container in try DOMHelpers.selectExcludingRoot("div", in: articleContent).reversed() {
      guard !DOMTraversal.hasChildBlockElement(container), !DOMHelpers.containsArticleMedia(container),
            let link = try container.select("a[href*='webmd.com']").first() else { continue }
      let text = try container.text().lowercased()
      if try text == "reviewed by " + link.text().lowercased() {
        try container.remove()
      }
    }
  }
}
