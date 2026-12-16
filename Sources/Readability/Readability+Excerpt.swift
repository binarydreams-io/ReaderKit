// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

extension Readability {

  // MARK: - Excerpt Extraction

  func extractExcerpt(from element: Element) throws -> String? {
    let paragraphs = try element.select("p")
    for p in paragraphs {
      let text = try p.text().trimmingCharacters(in: .whitespacesAndNewlines)
      if !text.isEmpty {
        let rawText = DOMHelpers.rawText(in: p)
          .trimmingCharacters(in: .whitespacesAndNewlines)
        // Prefer whitespace-preserving text when paragraph contains
        // semantic line breaks that should survive excerpt fallback.
        if rawText.contains("\n") {
          return rawText
        }
        // Match Mozilla fallback behavior: use first non-empty paragraph text.
        return text
      }
    }

    return nil
  }
}
