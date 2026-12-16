// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

extension Readability {
  func extractCore(inspectionContext: InspectionContext?) throws -> ReadableContent {
    try Task.checkCancellation()
    try options.validateElementCount(in: doc)
    let rules = SiteRuleRegistry(document: doc, inspectionContext: inspectionContext)

    try unwrapNoscriptImages()
    try promoteReadableNoscriptFallbacks()
    try Task.checkCancellation()
    let metadata = try extractMetadata(rules: rules)
    try prepDocument()
    try rules.applyPreExtractionDocumentRules(to: doc)

    try Task.checkCancellation()
    let title = try metadata.title ?? extractTitle()
    let metadataAuthor = metadata.byline.flatMap { isLowQualityMetadataByline($0) ? nil : $0 }
    let article = try ContentExtractor(
      doc: doc, options: options, articleTitle: title, metadataByline: metadataAuthor, rules: rules, inspectionContext: inspectionContext
    ).extract()

    try Task.checkCancellation()
    let page = try wrapPage(in: article.content)
    try cleanForOutput(article.content, rules: rules)
    inspectionContext?.recordCleanupSnapshot(stage: "after-cleanForOutput", articleContent: page)
    try Task.checkCancellation()
    let excerpt = try metadata.excerpt ?? rules.applyExcerptRules(
      extractExcerpt(from: article.content), articleContent: article.content
    )
    return try ReadableContent(
      title: title, byline: article.byline, dir: article.dir, lang: article.lang,
      siteName: metadata.siteName, publishedTime: metadata.publishedTime,
      content: article.content, textContent: article.content.text(), excerpt: excerpt
    )
  }

  private func wrapPage(in content: Element) throws -> Element {
    let page = try doc.createElement("div")
    try page.attr("id", "readability-page-1")
    try page.attr("class", "page")
    for child in content.getChildNodes() {
      try page.appendChild(child)
    }
    try content.appendChild(page)
    return page
  }

  func executeParse(inspectionContext: InspectionContext?) throws -> ReadabilityResult {
    let article = try extractCore(inspectionContext: inspectionContext)
    return try ReadabilityResult(
      title: article.title,
      byline: article.byline,
      dir: article.dir,
      lang: article.lang,
      content: serializeCleaned(article.content),
      textContent: article.textContent,
      excerpt: article.excerpt,
      siteName: article.siteName,
      publishedTime: article.publishedTime
    )
  }
}
