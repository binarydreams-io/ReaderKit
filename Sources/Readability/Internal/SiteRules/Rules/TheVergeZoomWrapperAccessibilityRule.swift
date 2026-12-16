// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Restores The Verge zoom wrapper accessibility attributes dropped during cleanup.
///
/// SiteRule Metadata:
/// - Scope: The Verge hero/media zoom wrapper containers
/// - Phase: `postProcess` normalization
/// - Trigger: `div > figure` image wrapper with sibling `figcaption` block and missing attrs
/// - Evidence: `realworld/theverge`
/// - Risk if misplaced: unnecessary accessibility attrs on unrelated wrappers
enum TheVergeZoomWrapperAccessibilityRule: ArticleCleanerSiteRule {
  static let id = "theverge-zoom-wrapper-accessibility"
  static let hosts: [String]? = ["theverge.com"]

  static func clean(_ articleContent: Element) throws {
    let containers = try DOMHelpers.selectExcludingRoot("div", in: articleContent).reversed()
    for wrapper in containers {
      guard !wrapper.hasAttr("role"), wrapper.children().count == 1,
            let figure = wrapper.children().first, figure.tagName().lowercased() == "figure",
            try !figure.select("img[data-nimg]").isEmpty() else { continue }
      try wrapper.attr("role", "button")
      if !wrapper.hasAttr("aria-label") {
        try wrapper.attr("aria-label", "Zoom")
      }
      try wrapper.attr("tabindex", "0")
    }

    for parent in containers {
      try DOMHelpers.removeDuplicateChildren(of: parent, matching: isZoomWrapper)
      guard parent.parent() != nil, !DOMHelpers.hasContainerIdentity(parent),
            DOMTraversal.hasSingleTagInsideElement(parent, tag: "div"),
            let child = parent.children().first, try isZoomWrapper(child) else { continue }
      try parent.replaceWith(child)
    }
  }

  private static func isZoomWrapper(_ element: Element) throws -> Bool {
    try element.tagName().lowercased() == "div" &&
      element.attr("role").lowercased() == "button" &&
      element.attr("aria-label").lowercased() == "zoom" &&
      !element.select("img").isEmpty()
  }
}
