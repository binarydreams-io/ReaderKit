// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

extension Readability {

  // MARK: - Title Extraction

  func extractTitle() throws -> String {
    let title = try doc.title().trimmingCharacters(in: .whitespaces)
    guard !title.isEmpty else { return try doc.select("h1").first()?.text().trimmingCharacters(in: .whitespaces) ?? "" }

    let separators = title.matches(of: /\s[|\-–—\/>»]\s/)
    let candidate: String
    if let first = separators.first, let last = separators.last {
      let prefix = String(title[..<last.range.lowerBound])
      candidate = wordCount(prefix) >= 3 ? prefix : String(title[first.range.upperBound...])
    } else if title.contains(": ") {
      candidate = try titleAfterColon(title)
    } else if !(15 ... 150).contains(title.count) {
      let headings = try doc.select("h1")
      candidate = try headings.count == 1 ? headings.first()?.text() ?? title : title
    } else {
      candidate = title
    }

    let normalized = candidate.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    let words = wordCount(normalized)
    if words > 4 {
      return normalized
    }
    // A short breadcrumb title can lose just one surrounding site name.
    let hierarchical = title.firstMatch(of: /\s[\/>»]\s/) != nil
    guard hierarchical, words > 0, words == wordCount(title) - separators.count - 1 else { return title }
    return normalized
  }

  private func titleAfterColon(_ title: String) throws -> String {
    let headings = try doc.select("h1, h2")
    if try headings.contains(where: { try $0.text().trimmingCharacters(in: .whitespaces) == title }) {
      return title
    }
    guard let first = title.firstIndex(of: ":"), let last = title.lastIndex(of: ":") else { return title }
    let suffix = String(title[title.index(after: last)...])
    if wordCount(suffix) < 3 {
      return String(title[title.index(after: first)...])
    }
    return wordCount(String(title[..<first])) > 5 ? title : suffix
  }

  private func wordCount(_ value: String) -> Int {
    value.split(whereSeparator: \.isWhitespace).count
  }
}
