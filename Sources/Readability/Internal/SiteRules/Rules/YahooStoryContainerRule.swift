// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Normalizes Yahoo story root wrapper shape to match Mozilla fixture output.
///
/// SiteRule Metadata:
/// - Scope: Yahoo `mediacontentstory` wrapper
/// - Phase: `postProcess` cleanup
/// - Trigger: `section#mediacontentstory`
/// - Evidence: `realworld/yahoo-3`
/// - Risk if misplaced: top-level article container descriptor drifts from expected `div#mediacontentstory`
enum YahooStoryContainerRule: ArticleCleanerSiteRule {
  static let id = "yahoo-story-container"
  static let hosts: [String]? = ["yahoo.com"]

  static func clean(_ articleContent: Element) throws {

    for section in try articleContent.select("section#mediacontentstory").array() {
      let converted = try DOMHelpers.setNodeTag(section, newTag: "div")
      if try converted.attr("itemscope").isEmpty {
        try converted.attr("itemscope", "")
      }
      if try converted.attr("itemtype").isEmpty {
        try converted.attr("itemtype", "https://schema.org/Article")
      }
    }

    for story in try articleContent.select("div#mediacontentstory, div[itemtype='https://schema.org/Article']").array() {
      try story.select("div.book > header").remove()
      try story.select("div.book > div.credit-bar").remove()
      try story.select("div.book > div.cover-wrap").remove()

      for wrapper in try story.select("div.book > div.body, div.book").reversed() {
        try wrapper.unwrap()
      }

      for child in story.children().array() where child.tagName() == "div" {
        if try isProviderCredit(child) {
          try child.remove()
        }
      }
    }
  }

  static func isProviderCredit(_ node: Element) throws -> Bool {
    let selector = "a[data-ylk*='ltxt:GoodMorningAmeri'], a[href*='abcnews.go.com/GMA/'], span.provider-name"
    guard let credit = try node.select(selector).first(),
          try node.select("meta[itemprop]").isEmpty(),
          !DOMHelpers.containsArticleMedia(node) else { return false }
    let label = try credit.text()
    return try !label.isEmpty && node.text() == label
  }
}
