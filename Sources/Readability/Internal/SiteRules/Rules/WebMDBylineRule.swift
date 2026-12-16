// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Restores WebMD multiline byline from `author_fmt` block.
///
/// SiteRule Metadata:
/// - Scope: WebMD article author byline formatting
/// - Phase: `byline` normalization
/// - Trigger: `div.author_fmt` containing `a[rel=author]` and `WebMD Health News`
/// - Evidence: `realworld/webmd-1`, `realworld/webmd-2`
/// - Risk if misplaced: byline collapses to author-name-only metadata value
enum WebMDBylineRule: BylineSiteRule {
  static let id = "webmd-byline"
  static let hosts: [String]? = ["webmd.com"]

  static func apply(byline: String?, sourceURL _: URL?, document: Document) throws -> String? {

    guard let authorLink = try document.select("div.author_fmt a[rel=author]").first(),
          let separator = try authorLink.nextElementSibling(), separator.tagName() == "br",
          let text = separator.nextSibling() as? TextNode else { return byline }

    let author = try authorLink.text().trimmingCharacters(in: .whitespacesAndNewlines)
    let publication = text.getWholeText().trimmingCharacters(in: .whitespacesAndNewlines)
    guard !author.isEmpty, publication.localizedCaseInsensitiveContains("WebMD Health News") else { return byline }
    return "By \(author)\n\(publication)"
  }
}
