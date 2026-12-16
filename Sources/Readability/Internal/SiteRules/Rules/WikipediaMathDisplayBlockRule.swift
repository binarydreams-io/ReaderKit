// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Keeps Wikipedia display-math blocks wrapped as `div > p > img`, matching Mozilla output shape.
///
/// SiteRule Metadata:
/// - Scope: Wikimedia math display paragraphs
/// - Phase: `serialization` cleanup
/// - Trigger: article has many `/wiki/` links and display-math image paragraphs
/// - Evidence: `realworld/wikipedia-3`
/// - Risk if misplaced: low; guarded by wiki-link density and math-render image src
enum WikipediaMathDisplayBlockRule: SerializationSiteRule {
  static let id = "wikipedia-math-display-block"
  static let hosts: [String]? = ["wikipedia.org"]

  static func apply(to articleContent: Element) throws {
    guard try articleContent.select("a[href*='/wiki/']").count >= 20 else { return }

    for paragraph in try articleContent.select("p") {
      guard DOMTraversal.hasSingleTagInsideElement(paragraph, tag: "img"),
            let image = paragraph.children().first,
            try image.attr("src").contains("/media/math/render/"),
            let parent = paragraph.parent() else { continue }
      if DOMHelpers.isAnonymousDiv(parent), DOMTraversal.hasSingleTagInsideElement(parent, tag: "p") {
        continue
      }
      let doc = paragraph.ownerDocument() ?? Document("")
      let wrapper = try doc.createElement("div")
      try paragraph.replaceWith(wrapper)
      try wrapper.appendChild(paragraph)
    }
  }
}
