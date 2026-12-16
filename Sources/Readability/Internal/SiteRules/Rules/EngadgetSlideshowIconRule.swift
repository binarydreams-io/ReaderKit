// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes Engadget slideshow icon chrome that appears as non-content SVG blocks.
///
/// SiteRule Metadata:
/// - Scope: Engadget slideshow icon wrappers
/// - Phase: `unwanted` cleanup
/// - Trigger: SVG `<use>` with `#icon-slideshow` reference
/// - Evidence: `realworld/engadget`
/// - Risk if misplaced: icon-only container drifts ahead of expected prose/rating block
enum EngadgetSlideshowIconRule: ArticleCleanerSiteRule {
  static let id = "engadget-slideshow-icon"
  static let hosts: [String]? = ["engadget.com"]

  static func clean(_ articleContent: Element) throws {
    try articleContent.select("[data-engadget-slideshow-id] ul").remove()
    for badge in try articleContent.select("div:has(svg use)").reversed() {
      guard try badge.select("svg use").contains(where: isSlideshowIcon),
            !DOMHelpers.containsArticleMedia(badge),
            try DOMHelpers.getInnerText(badge).wholeMatch(of: /[0-9]{1,3}/) != nil else { continue }
      try badge.remove()
    }
    for icon in try articleContent.select("svg use").reversed() where try isSlideshowIcon(icon) {
      try icon.parent()?.remove()
    }
    for div in try DOMHelpers.selectExcludingRoot("div", in: articleContent).reversed() {
      guard DOMTraversal.hasSingleTagInsideElement(div, tag: "p"), let paragraph = div.children().first else { continue }
      let text = try DOMHelpers.getInnerText(paragraph).lowercased()
      if text.contains("from"), text.contains("$") {
        try div.replaceWith(paragraph)
      }
    }
  }

  private static func isSlideshowIcon(_ element: Element) throws -> Bool {
    try element.attr("xlink:href").lowercased() == "#icon-slideshow"
  }
}
