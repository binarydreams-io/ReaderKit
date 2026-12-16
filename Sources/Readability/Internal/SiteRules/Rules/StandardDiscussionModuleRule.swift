// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes standard third-party comment/discussion platform root containers
/// before candidate scoring.
///
/// These containers embed external comment widgets and never contain article
/// content. Removing them pre-extraction prevents comment threads from
/// out-scoring short articles when `FLAG_STRIP_UNLIKELYS` and `FLAG_WEIGHT_CLASSES`
/// are disabled in multi-pass fallback (Pass 3).
///
/// SiteRule Metadata:
/// - Scope: Standard comment platform containers (Substack, Disqus)
/// - Phase: `preExtraction`
/// - Trigger:
///   Substack: `div#discussion` containing `div#substack-comments`, gated
///     by source URL host ending with `.substack.com`.
///   Disqus: `div#disqus_thread` (canonical Disqus embed target, no gate needed).
/// - Evidence: `CLI/.staging/garymarcus-3`
/// - Risk if misplaced: comment threads out-score short article bodies in Pass 3
enum StandardDiscussionModuleRule: PreExtractionDocumentRule {
  static let id = "standard-discussion-module"
  static let hosts: [String]? = nil

  static func apply(to document: Document, sourceURL: URL?) throws -> Bool {
    var changed = false
    if SiteRuleHostMatching.matches(["substack.com"], sourceURL?.host) {
      for discussion in try document.select("div#discussion").reversed() {
        guard try !discussion.select("div#substack-comments").isEmpty() else { continue }
        try discussion.remove()
        changed = true
      }
    }

    for thread in try document.select("div#disqus_thread").reversed() {
      let parent = thread.parent()
      try thread.remove()
      changed = true
      if let parent, parent.tagName().lowercased() == "div",
         parent.children().isEmpty(), DOMTraversal.isElementWithoutContent(parent),
         !DOMHelpers.hasContainerIdentity(parent)
      {
        try parent.remove()
      }
    }
    return changed
  }
}
