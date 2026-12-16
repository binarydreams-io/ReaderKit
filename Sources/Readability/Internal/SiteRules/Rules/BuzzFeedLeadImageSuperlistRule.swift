// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Some superlists repeat the same photo card in their print and screen markup.
/// Keep a complete card, including the image and its attribution.
enum BuzzFeedLeadImageSuperlistRule: SerializationSiteRule {
  static let id = "buzzfeed-lead-image-superlist"
  static let hosts: [String]? = ["buzzfeed.com"]

  static func apply(to articleContent: Element) throws {
    for item in try articleContent.select("div[id^=superlist_]") {
      try DOMHelpers.removeDuplicateChildren(of: item) { card in
        guard card.tagName().lowercased() == "div", try !card.select("img, picture").isEmpty() else { return false }
        if card.hasClass("buzz_superlist_item_image") {
          return true
        }
        return try card.select("img").contains { $0.hasAttr("rel:bf_image_src") }
      }
    }
  }
}
