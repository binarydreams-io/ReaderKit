// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Restores Firefox Nightly byline from the header author link when metadata is absent.
enum FirefoxNightlyBylineRule: MetadataBylineSiteRule {
  static let id = "firefox-nightly-byline"
  static let hosts: [String]? = ["nightly.mozilla.org"]

  static func apply(currentByline: String?, document: Document) throws -> String? {
    if let currentByline, !currentByline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      return currentByline
    }

    guard let author = try document.select("main#content a[rel=author]").first() else { return currentByline }
    let text = try author.text().trimmingCharacters(in: .whitespacesAndNewlines)
    return text.isEmpty ? currentByline : text
  }
}
