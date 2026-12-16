// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes CNET playlist overlay widgets that are not part of article prose.
///
/// SiteRule Metadata:
/// - Scope: CNET `.playlist.overlay` chrome blocks
/// - Phase: `unwanted` cleanup
/// - Trigger: `div.playlist.overlay` and short `li.playlist` label entries
/// - Evidence: `realworld/cnet`
/// - Risk if misplaced: playlist UI remains and inflates DOM node count
enum CNETPlaylistOverlayRule: ArticleCleanerSiteRule {
  static let id = "cnet-playlist-overlay"
  static let hosts: [String]? = ["cnet.com"]

  static func clean(_ articleContent: Element) throws {
    try articleContent.select("div.playlist.overlay").remove()
    try articleContent.select("div[data-load-playlist] .playlist, div[data-load-playlist] .playlist-more, div[data-load-playlist] ul").remove()
    try articleContent.select("div[data-item-id][data-item-syndicated], [id*=taboola], [class*=taboola]").remove()

    for item in try articleContent.select("li.playlist").reversed() {
      let text = ((try? DOMHelpers.getInnerText(item)) ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .lowercased()
      if text == "playlist" {
        try item.remove()
      }
    }
  }
}
