// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Rejoin the publisher's print-edition note once, after wrapper cleanup.
/// Ordinary short paragraphs (verse, lists and dialogue) stay separate.
enum NYTimesSplitPrintInfoRule: SerializationSiteRule {
  static let id = "nytimes-split-print-info"
  static let hosts: [String]? = ["nytimes.com"]

  static func apply(to articleContent: Element) throws {
    let marker = "a version of this article appears in print on"
    for container in try articleContent.select("div > div").reversed() {
      let children = container.children().array()
      guard let first = children.first, children.allSatisfy({ $0.tagName() == "p" }),
            container.textNodes().allSatisfy({ $0.getWholeText().allSatisfy(\.isWhitespace) }),
            try first.text().lowercased().hasPrefix(marker) else { continue }
      if children.count == 1 {
        try container.replaceWith(first)
        continue
      }
      guard children.count >= 3, try children.dropFirst().allSatisfy({ try $0.text().count <= 80 }),
            try container.select("img, video, iframe, picture").isEmpty() else { continue }

      // Unwrap in place so inline formatting, punctuation, and spaces between
      // fragments survive. Only the known boundary after "on" needs a space.
      let lastText = first.getChildNodes().last as? TextNode
      if try first.text().lowercased() == marker, lastText?.getWholeText().last?.isWhitespace != true,
         first.nextSibling() is Element
      {
        try first.appendText(" ")
      }
      for paragraph in children {
        try paragraph.unwrap()
      }
      _ = try DOMHelpers.setTagName(container, newTag: "p")
    }
  }
}
