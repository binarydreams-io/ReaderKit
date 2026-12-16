// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes Substack's inline Share button inside a newsletter or body markup.
/// Both the label and the action must match. See `realworld/garymarcus-3`.
enum SubstackInlineButtonCTARule: ArticleCleanerSiteRule {
  static let id = "substack-inline-button-cta"
  static let hosts: [String]? = ["substack.com"]

  private struct ButtonPayload: Decodable {
    let text: String?
    let url: String?
    let action: String?
  }

  static func clean(_ articleContent: Element) throws {
    for paragraph in try articleContent.select("p[data-component-name=ButtonCreateButton]") {
      guard try paragraph.text() == "Share", !DOMHelpers.containsArticleMedia(paragraph),
            paragraph.parents().contains(where: isPostContainer) else { continue }
      let link = try paragraph.select("a[href]").first()?.attr("href")
      if isShareLink(link) || hasSharePayload(paragraph) {
        try paragraph.remove()
      }
    }
  }

  private static func isPostContainer(_ node: Element) -> Bool {
    (node.tagName() == "article" && node.hasClass("newsletter-post") && node.hasClass("post")) ||
      (node.hasClass("body") && node.hasClass("markup"))
  }

  private static func hasSharePayload(_ element: Element) -> Bool {
    guard let raw = try? element.attr("data-attrs"),
          let payload = try? JSONDecoder().decode(ButtonPayload.self, from: Data(raw.utf8)),
          payload.text == "Share" else { return false }
    return payload.action == "share" || isShareLink(payload.url)
  }

  private static func isShareLink(_ url: String?) -> Bool {
    guard let url, let items = URLComponents(string: url)?.queryItems else { return false }
    return items.contains { ($0.name == "action" || $0.name == "utm_content") && $0.value == "share" }
  }
}
