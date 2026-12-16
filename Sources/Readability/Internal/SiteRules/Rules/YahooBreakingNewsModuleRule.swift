// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Normalizes Yahoo breaking-news module by dropping promo link rows.
///
/// SiteRule Metadata:
/// - Scope: Yahoo `mediacontentbreakingnews` module
/// - Phase: `unwanted` cleanup
/// - Trigger: `section#mediacontentbreakingnews > .bd`
/// - Evidence: `realworld/yahoo-3`
/// - Risk if misplaced: unrelated promo link block precedes article body
enum YahooBreakingNewsModuleRule: ArticleCleanerSiteRule {
  static let id = "yahoo-breaking-news-module"
  static let hosts: [String]? = ["yahoo.com"]

  static func clean(_ articleContent: Element) throws {
    try articleContent.select("section#mediacontentbreakingnews > div.bd").remove()
    try articleContent.select("ul#topics").remove()

    for node in try articleContent.select("div").array() where node !== articleContent {
      if DOMTraversal.hasSingleTagInsideElement(node, tag: "p"), try YahooStoryContainerRule.isProviderCredit(node) {
        try node.remove()
      }
    }
  }
}
