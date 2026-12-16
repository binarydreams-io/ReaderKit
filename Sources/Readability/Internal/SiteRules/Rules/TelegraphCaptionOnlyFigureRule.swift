// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes Telegraph-style figure shells that only contain caption/copyright text.
///
/// SiteRule Metadata:
/// - Scope: Telegraph caption-only figure shell cleanup during serialization
/// - Phase: `serialization` cleanup
/// - Trigger: `figure` without media but with `figcaption > span[itemprop=caption|copyrightHolder]`
/// - Evidence: `realworld/telegraph`
/// - Risk if misplaced: empty caption shells and surrounding empty wrappers leak into final HTML
enum TelegraphCaptionOnlyFigureRule: SerializationSiteRule {
  static let id = "telegraph-caption-only-figure"
  static let hosts: [String]? = ["telegraph.co.uk"]

  static func apply(to articleContent: Element) throws {
    var removedCaption = false
    for figure in try articleContent.select("figure").reversed() {
      guard try !containsMedia(figure),
            try !figure.select("figcaption > span[itemprop=caption]").isEmpty(),
            try !figure.select("figcaption > span[itemprop=copyrightHolder]").isEmpty() else { continue }

      let siblings = try [figure.previousElementSibling(), figure.nextElementSibling()]
      let parent = figure.parent()
      try figure.remove()
      removedCaption = true
      for case let paragraph? in siblings where try isEmptyParagraph(paragraph) {
        try paragraph.remove()
      }
      if let parent, parent !== articleContent, parent.tagName().lowercased() == "div",
         !DOMHelpers.hasContainerIdentity(parent), DOMTraversal.isElementWithoutContent(parent)
      {
        try parent.remove()
      }
    }

    for wrapper in try articleContent.select("div.articleBodyImage").reversed() {
      if try !containsMedia(wrapper), try DOMHelpers.getInnerText(wrapper).isEmpty {
        try wrapper.remove()
      }
    }
    guard removedCaption else { return }
    for wrapper in try DOMHelpers.selectExcludingRoot("div", in: articleContent).reversed() {
      guard !DOMHelpers.hasContainerIdentity(wrapper), wrapper.ownText().isEmpty else { continue }
      let children = wrapper.children()
      if !children.isEmpty(), try children.allSatisfy(isEmptyParagraph) {
        try wrapper.remove()
      }
    }
  }

  private static func containsMedia(_ node: Element) throws -> Bool {
    try !node.select("img, picture, audio, video, iframe, object, embed, svg").isEmpty()
  }

  private static func isEmptyParagraph(_ element: Element) throws -> Bool {
    guard element.tagName().lowercased() == "p", try !containsMedia(element) else { return false }
    return try DOMHelpers.getInnerText(element).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}
