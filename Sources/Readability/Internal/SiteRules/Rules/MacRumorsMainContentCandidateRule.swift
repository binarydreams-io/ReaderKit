// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Preserves MacRumors `main#maincontent` as the selected candidate so the
/// algorithm does not promote into the outer site chrome wrapper.
///
/// SiteRule Metadata:
/// - Scope: MacRumors article main container
/// - Phase: candidate protection during top-candidate promotion
/// - Trigger: `main#maincontent` containing `article > [data-io-article-url]`
/// - Evidence: `CLI/.staging/macrumors`
/// - Risk if misplaced: outer brand header leaks into extracted article content
enum MacRumorsMainContentCandidateRule: CandidateProtectionSiteRule {
  static let id = "macrumors-maincontent-candidate"
  static let hosts: [String]? = ["macrumors.com"]

  static func shouldKeepCandidate(_ current: Element) -> Bool {
    guard current.tagName().lowercased() == "main" else { return false }
    let currentID = current.id().trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard currentID == "maincontent" else {
      return false
    }

    return (try? current.select("> article [data-io-article-url]").isEmpty()) == false
  }
}
