// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes NYTimes collection rank wrappers that only contain "continue reading" jumps.
///
/// SiteRule Metadata:
/// - Scope: NYTimes mid-rank wrapper jump modules
/// - Phase: `unwanted` cleanup
/// - Trigger: `div[id$=-wrapper]` matching `mid\\d+-wrapper` plus `#after-mid` anchors/text
/// - Evidence: NYTimes real-world fixtures (`nytimes-2`/`nytimes-3`/`nytimes-4`/`nytimes-5`)
/// - Risk if misplaced: rank-navigation blocks leak into article content
enum NYTimesContinueReadingWrapperRule: ArticleCleanerSiteRule {
  static let id = "nytimes-continue-reading-wrapper"
  static let hosts: [String]? = ["nytimes.com"]

  static func clean(_ articleContent: Element) throws {
    for wrapper in try articleContent.select("div[id$=-wrapper]") {
      guard wrapper.id().lowercased().wholeMatch(of: /mid\d+-wrapper/) != nil,
            let link = try wrapper.select("a[href^=#after-mid]").first(),
            !DOMHelpers.containsArticleMedia(wrapper) else { continue }
      let text = try wrapper.text().lowercased()
      guard try text == link.text().lowercased() else { continue }
      if try wrapper.attr("type").lowercased() == "rank" || text == "continue reading the main story" {
        try wrapper.remove()
      }
    }
  }
}
