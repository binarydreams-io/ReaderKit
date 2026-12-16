// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes MacRumors site chrome that can survive candidate selection and leak
/// into extracted article content.
///
/// SiteRule Metadata:
/// - Scope: MacRumors brand header utility block and newsletter signup form
/// - Phase: `unwanted` cleanup
/// - Trigger: MacRumors documents with site logo header or `form#mc-embedded-subscribe-form`
/// - Evidence: `CLI/.staging/macrumors`
/// - Risk if misplaced: header promo and newsletter form remain in article output
enum MacRumorsArticleChromeRule: ArticleCleanerSiteRule {
  static let id = "macrumors-article-chrome"
  static let hosts: [String]? = ["macrumors.com"]

  static func clean(_ articleContent: Element) throws {
    for header in try articleContent.select("header").reversed() {
      let hasMacRumorsLogo = (try? header.select("a#logo[aria-label=\"MacRumors Home Page\"]").isEmpty()) == false
      let hasTipLink = (try? header.select("a[aria-label=\"Let us know - submit a tip\"]").isEmpty()) == false
      guard hasMacRumorsLogo || hasTipLink else { continue }
      try header.remove()
    }

    for container in try articleContent.select("div").reversed() {
      let hasTipLink = (try? container.select("a[aria-label=\"Let us know - submit a tip\"]").isEmpty()) == false
      guard hasTipLink else { continue }

      let text = normalizedText(container)
      if text.contains("got a tip for us?") || text.contains("let us know") {
        try container.remove()
      }
    }

    for form in try articleContent.select("form#mc-embedded-subscribe-form").reversed() {
      if let parent = form.parent(), parent !== articleContent,
         parent.children().count == 1, parent.ownText().isEmpty
      {
        let parentText = normalizedText(parent)
        if parentText.contains("get weekly top macrumors stories in your inbox") ||
          parentText.contains("leave this field empty")
        {
          try parent.remove()
          continue
        }
      }
      try form.remove()
    }
  }

  private static func normalizedText(_ element: Element) -> String {
    ((try? DOMHelpers.getInnerText(element)) ?? "")
      .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()
  }
}
