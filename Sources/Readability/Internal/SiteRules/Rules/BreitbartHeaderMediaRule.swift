// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Wraps Breitbart lead images and their credits in paragraphs, preserving the rest of the story.
///
/// SiteRule Metadata:
/// - Scope: Breitbart article header normalization
/// - Phase: `serialization` cleanup
/// - Trigger: `article#post-*` with `header figure` + `div.entry-content`
/// - Evidence: `realworld/breitbart`
/// - Risk if misplaced: rewraps generic article/header layouts incorrectly
enum BreitbartHeaderMediaRule: SerializationSiteRule {
  static let id = "breitbart-header-media"
  static let hosts: [String]? = ["breitbart.com"]

  static func apply(to articleContent: Element) throws {
    for article in try articleContent.select("article[id^=post-]") {
      guard try !article.select("> div.entry-content").isEmpty(),
            let container = try article.select("> header figure > div").first() else { continue }
      if let image = try container.select("> img").first() {
        let doc = articleContent.ownerDocument() ?? Document("")
        let paragraph = try doc.createElement("p")
        try image.before(paragraph)
        try paragraph.appendChild(image)
      }
      if let attribution = try container.select("> div.attribution").first() {
        _ = try DOMHelpers.setNodeTag(attribution, newTag: "p")
      }
    }
  }
}
