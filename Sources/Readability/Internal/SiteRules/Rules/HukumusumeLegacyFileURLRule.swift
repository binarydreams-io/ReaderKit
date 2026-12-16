// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Normalizes legacy Windows file URLs from `C|` and double-encoded `%25` forms.
///
/// SiteRule Metadata:
/// - Scope: Hukumusume legacy file URL normalization
/// - Phase: `serialization` cleanup
/// - Trigger: `src` with `file:///C|/` or `file:///C%7C/` patterns
/// - Evidence: `realworld/hukumusume`
/// - Risk if misplaced: percent-encoding and drive separator drift from fixture snapshots
enum HukumusumeLegacyFileURLRule: SerializationSiteRule {
  static let id = "hukumusume-legacy-file-url"
  static let hosts: [String]? = ["hukumusume.com"]

  static func apply(to articleContent: Element) throws {
    for element in try articleContent.select("[src]") {
      let src = try element.attr("src")
      guard src.hasPrefix("file:///C|/") || src.hasPrefix("file:///C%7C/") || src.hasPrefix("file:///C:/Documents%2520and%2520Settings") else {
        continue
      }

      let normalized = src
        .replacingOccurrences(of: "file:///C|/", with: "file:///C:/")
        .replacingOccurrences(of: "file:///C%7C/", with: "file:///C:/")
        .replacingOccurrences(of: "%2520", with: "%20")
      try element.attr("src", normalized)
    }
  }
}
