// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes NYTimes in-article related-link card inserts.
///
/// SiteRule Metadata:
/// - Scope: NYTimes related-link card/list inserts inside article flow
/// - Phase: `preConversion` cleanup
/// - Trigger: link hrefs containing `module=RelatedLinks` and `pgtype=Article`
/// - Evidence: NYTimes real-world fixtures (`nytimes-2`/`nytimes-3`/`nytimes-4`/`nytimes-5`)
/// - Risk if misplaced: related-link cards pollute article text continuity
enum NYTimesRelatedLinkCardsRule: ArticleCleanerSiteRule {
  static let id = "nytimes-related-link-cards"
  static let hosts: [String]? = ["nytimes.com"]

  static func clean(_ articleContent: Element) throws {
    let links = try articleContent.select("a[href*=module=RelatedLinks][href*=pgtype=Article]")
    var cards: [Element] = []
    var sections: [Element] = []
    var seen = Set<ObjectIdentifier>()
    for link in links {
      guard let container = relatedContainer(of: link), seen.insert(ObjectIdentifier(container)).inserted else { continue }
      if container.parent()?.tagName().lowercased() == "section" {
        sections.append(container)
      } else {
        cards.append(container)
      }
    }

    for card in cards.reversed() where try containsOnlyRelatedLinks(card, textLimit: 260) {
      try card.remove()
    }
    for section in sections.reversed() {
      guard try containsOnlyRelatedLinks(section, textLimit: 420),
            try section.select("h1, h2, h3, h4, h5, h6").isEmpty(),
            try DOMHelpers.getLinkDensity(section) >= 0.15 else { continue }
      try section.remove()
    }
  }

  private static func relatedContainer(of link: Element) -> Element? {
    var current = link.parent()
    while let node = current, node.tagName().lowercased() != "article" {
      let parent = node.parent()
      if node.tagName().lowercased() == "div",
         let tag = parent?.tagName().lowercased(), tag == "div" || tag == "section"
      {
        return node
      }
      current = parent
    }
    return nil
  }

  private static func containsOnlyRelatedLinks(_ container: Element, textLimit: Int) throws -> Bool {
    guard container.parent() != nil, !DOMHelpers.containsArticleMedia(container),
          try DOMHelpers.getInnerText(container).count <= textLimit else { return false }
    let links = try container.select("a")
    guard !links.isEmpty() else { return false }
    return try links.allSatisfy { link in
      let href = try link.attr("href").lowercased()
      return href.contains("module=relatedlinks") && href.contains("pgtype=article")
    }
  }
}
