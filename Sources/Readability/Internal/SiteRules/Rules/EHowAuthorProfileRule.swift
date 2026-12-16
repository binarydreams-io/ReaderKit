// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Normalizes eHow author profile blocks so they survive generic compact-link cleanup.
///
/// SiteRule Metadata:
/// - Scope: eHow author profile module
/// - Phase: `unwanted` cleanup
/// - Trigger: `div[data-type=AuthorProfile]` containing avatar link and publish/update time
/// - Evidence: `realworld/ehow-2`
/// - Risk if misplaced: compact metadata rails may be dropped before final cleanup
enum EHowAuthorProfileRule: ArticleCleanerSiteRule {
  static let id = "ehow-author-profile"
  static let hosts: [String]? = ["ehow.com"]

  static func clean(_ articleContent: Element) throws {
    try articleContent.select("div#relatedContentUpper[data-module=rcp_top]").remove()
    for featured in try articleContent.select("section#FeaturedTombstone[data-module=rcp_tombstone]") {
      for child in featured.children() where child.tagName().lowercased() != "h2" {
        try child.remove()
      }
    }
    try EHowRuleHelpers.removeLegacyHeadlineSiblings(in: articleContent)

    for profile in try articleContent.select("div[data-type=AuthorProfile]") {
      guard let image = try profile.select("a#img-follow-tip, a:has(img)").first(),
            let time = try profile.select("time").first() else { continue }
      let doc = articleContent.ownerDocument() ?? Document("")
      if image.parent() === profile {
        let container = try doc.createElement("div")
        try image.before(container)
        try container.appendElement("p").appendChild(image)
      }
      if time.parent() === profile {
        let paragraph = try doc.createElement("p")
        try time.before(paragraph)
        try paragraph.appendChild(time)
      }
    }
  }
}
