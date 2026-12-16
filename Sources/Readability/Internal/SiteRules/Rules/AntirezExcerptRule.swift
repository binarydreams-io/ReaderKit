// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Restores antirez excerpt from the leading article `<pre>` block when generic paragraph fallback has no result.
///
/// SiteRule Metadata:
/// - Scope: antirez excerpt fallback for preformatted article bodies
/// - Phase: `excerpt` fallback
/// - Trigger: antirez document, no existing excerpt, and article content contains a non-empty `<pre>` body
/// - Evidence: `ex-pages/antirez-*`
/// - Risk if misplaced: preformatted non-article blocks could be used as excerpts on unrelated pages
enum AntirezExcerptRule: ExcerptSiteRule {
  static let id = "antirez-excerpt"
  static let hosts: [String]? = ["antirez.com"]

  static func apply(
    currentExcerpt: String?,
    articleContent: Element
  ) throws -> String? {
    if let currentExcerpt,
       !currentExcerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    {
      return currentExcerpt
    }

    let preformattedBlocks = try articleContent.select("pre")
    for pre in preformattedBlocks {
      let rawText = DOMHelpers.rawText(in: pre).trimmingCharacters(in: .whitespacesAndNewlines)
      guard !rawText.isEmpty else { continue }

      let segments = rawText
        .components(separatedBy: CharacterSet.newlines)
        .split { line in
          line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        .map { segment in
          segment.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        .filter { !$0.isEmpty }

      if let firstSegment = segments.first {
        return firstSegment
      }
      return rawText
    }

    return currentExcerpt
  }
}
