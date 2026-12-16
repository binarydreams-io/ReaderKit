// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes Folha inline gallery teaser blocks embedded inside article paragraphs.
///
/// SiteRule Metadata:
/// - Scope: Folha gallery teaser module
/// - Phase: `unwanted` cleanup
/// - Trigger: `figure.gallery-widget-pre` under article content
/// - Evidence: `realworld/folha`
/// - Risk if misplaced: gallery promo block interrupts paragraph flow
enum FolhaGalleryWidgetRule: ArticleCleanerSiteRule {
  static let id = "folha-gallery-widget"
  static let hosts: [String]? = ["folha.uol.com.br"]

  static func clean(_ articleContent: Element) throws {
    for widget in try articleContent.select(".js-gallery-widget:has(figure.gallery-widget-pre)") where widget !== articleContent {
      try widget.remove()
    }
    try articleContent.select("figure.gallery-widget-pre").remove()
  }
}
