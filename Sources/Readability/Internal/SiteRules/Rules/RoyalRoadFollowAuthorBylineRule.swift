// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// “Follow Author” is a button label on Royal Road chapter pages.
enum RoyalRoadFollowAuthorBylineRule: BylineSiteRule {
  static let id = "royalroad-follow-author-byline"
  static let hosts: [String]? = ["royalroad.com"]

  static func apply(byline: String?, sourceURL _: URL?, document: Document) throws -> String? {
    if let value = authorName(byline) {
      return value
    }
    guard let link = try document.select("a[rel=author]").first() else { return nil }
    return try authorName(link.text())
  }

  private static func authorName(_ text: String?) -> String? {
    guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines),
          !text.isEmpty, text.lowercased() != "follow author" else { return nil }
    return text
  }
}
