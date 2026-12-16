// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// React segment IDs are local to a page. An ID alone carries no information
/// about the text, media or links worth keeping in that segment.
enum QuantaTopReactIDRule: SerializationSiteRule {
  static let id = "quanta-top-reactid"
  static let hosts: [String]? = ["quantamagazine.org"]

  static func apply(to articleContent: Element) throws {
    let pages = try articleContent.select("#readability-page-1")
    for page in pages {
      for segment in page.children() where segment.hasAttr("data-reactid") {
        guard segment.tagName().lowercased() == "div",
              DOMTraversal.isElementWithoutContent(segment),
              !DOMHelpers.hasContainerIdentity(segment) else { continue }
        try segment.remove()
      }
    }
  }
}
