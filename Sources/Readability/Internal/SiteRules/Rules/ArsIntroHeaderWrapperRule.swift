// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Restores Ars Technica intro wrapper structure around header + article body.
///
/// SiteRule Metadata:
/// - Scope: Ars Technica intro shell
/// - Phase: `serialization` cleanup
/// - Trigger: intro paragraph containing `h2[itemprop=description]` near `div[itemprop=articleBody]`
/// - Evidence: `realworld/ars-1`
/// - Risk if misplaced: root-level heading/body wrapper shape diverges from Mozilla fixture
enum ArsIntroHeaderWrapperRule: SerializationSiteRule {
  static let id = "ars-intro-header-wrapper"
  static let hosts: [String]? = ["arstechnica.com"]

  static func apply(to articleContent: Element) throws {
    guard let body = try articleContent.select("div[itemprop=articleBody]").first(),
          let container = body.parent()
    else {
      return
    }

    for paragraph in container.children() where paragraph.tagName().lowercased() == "p" {
      guard let heading = try paragraph.select("h2[itemprop=description]").first() else { continue }
      let doc = articleContent.ownerDocument() ?? Document("")
      let wrapper = try doc.createElement("div")
      let header = try wrapper.appendElement("header")
      if let kicker = try paragraph.select("h4").first() {
        try header.appendChild(kicker)
      }
      try header.appendChild(heading)
      if DOMTraversal.isElementWithoutContent(paragraph) {
        try paragraph.remove()
      }
      try body.before(wrapper)
      try wrapper.appendChild(body)
      break
    }
  }
}
