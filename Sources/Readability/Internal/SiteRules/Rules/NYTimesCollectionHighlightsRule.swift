// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Normalizes NYTimes collection highlights wrapper structure to match Mozilla output.
///
/// SiteRule Metadata:
/// - Scope: NYTimes `collection-highlights-container` wrapper/layout normalization
/// - Phase: `postProcess` cleanup
/// - Trigger: `section#collection-highlights-container` and `div#collection-highlights-container`
/// - Evidence: `realworld/nytimes-4`, `realworld/nytimes-5`
/// - Risk if misplaced: nested wrapper/layout artifacts diverge from expected output
enum NYTimesCollectionHighlightsRule: ArticleCleanerSiteRule {
  static let id = "nytimes-collection-highlights"
  static let hosts: [String]? = ["nytimes.com"]

  static func clean(_ articleContent: Element) throws {

    for section in try articleContent.select("section#collection-highlights-container") {
      _ = try DOMHelpers.setNodeTag(section, newTag: "div")
    }

    for container in try articleContent.select("div#collection-highlights-container") {
      guard let firstChild = container.children().first,
            firstChild.tagName().lowercased() == "div" else { continue }
      let children = firstChild.children()
      guard children.count >= 2,
            children[0].tagName().lowercased() == "h2",
            children[1].tagName().lowercased() == "ol" else { continue }
      for node in firstChild.getChildNodes() {
        try firstChild.before(node)
      }
      try firstChild.remove()
      try DOMHelpers.removeDuplicateChildren(of: container) {
        DOMTraversal.hasSingleTagInsideElement($0, tag: "ol")
      }
    }
  }
}
