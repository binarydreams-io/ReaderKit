// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes the leading site chrome from fabiensanglard.net article bodies.
///
/// fabiensanglard.net pages have a flat HTML structure with no semantic
/// container. The site banner (`<center>`), publication date, article title
/// (`<div class="heading">`), and a separator `<hr>` appear as direct children
/// before the actual article content. Standard extraction includes them
/// because they are structurally indistinguishable from body paragraphs.
///
/// This rule runs in `.unwantedElements` phase (before `cleanStyles`).
/// `ownerDocument()` is not available (the extracted article is detached),
/// so site fingerprinting relies entirely on structural signals within the
/// article content itself.
///
/// Strategy:
/// 1. Site fingerprint: leading `<center>` containing an `<a href="/">` whose
///    text matches "FABIEN SANGLARD".
/// 2. Remove leading `<br>` nodes and the `<center>` banner.
/// 3. Find the first `<hr>` — it separates the heading chrome from content.
///    Remove the `<hr>` and all preceding siblings (the date and title `<p>`
///    elements that prepDocument normalized from `<div>`).
///
/// SiteRule Metadata:
/// - Scope: fabiensanglard.net leading page chrome
/// - Phase: `unwantedElements` cleanup
/// - Trigger: "FABIEN SANGLARD" banner + separator `<hr>`
/// - Evidence: `CLI/.staging/fabiensanglard`
/// - Risk if misplaced: date and title remain in extracted body
enum FabienSanglardLeadingChromeRule: ArticleCleanerSiteRule {
  static let id = "fabiensanglard-leading-chrome"
  static let hosts: [String]? = ["fabiensanglard.net"]

  static func clean(_ articleContent: Element) throws {
    // Site fingerprint: leading <center> with "FABIEN SANGLARD" banner link.
    let first = articleContent.getChildNodes().first { node in
      node.nodeName().lowercased() != "br" && !(node is Comment) && !DOMTraversal.isWhitespace(node)
    }
    guard let center = first as? Element, center.tagName().lowercased() == "center" else { return }
    let bannerLink = try center.select("a[href='/']").first()
    let bannerText = (try? bannerLink?.text()) ?? ""
    guard bannerText.range(of: "FABIEN SANGLARD", options: .caseInsensitive) != nil else {
      return
    }

    try center.remove()
    while let first = articleContent.children().first, first.tagName().lowercased() == "br" {
      try first.remove()
    }

    // Find the first <hr> — it separates the heading chrome from content.
    // Remove it and everything before it (date <p>, title <p>, any empty
    // <p> artifacts from prepDocument).
    guard let firstHR = try articleContent.select("> hr").first() else { return }

    // Remove all preceding siblings of the <hr>
    while let firstChild = articleContent.children().first() {
      if firstChild === firstHR {
        break
      }
      try firstChild.remove()
    }

    // Remove the <hr> itself
    try firstHR.remove()
  }
}
