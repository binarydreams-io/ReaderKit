// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Cleans and prepares article content after extraction
/// Implements Mozilla Readability.js _prepArticle and related methods
final class ArticleCleaner {
  let options: ReadabilityOptions
  let videoPattern: NSRegularExpression?
  private let allowConditionalCleaning: Bool
  let allowWeightClasses: Bool
  private let debugSnapshot: ((String, Element) -> Void)?
  let rules: SiteRuleRegistry
  var dataTableNodeIDs: Set<ObjectIdentifier> = []

  init(
    options: ReadabilityOptions,
    allowConditionalCleaning: Bool = true,
    allowWeightClasses: Bool = true,
    rules: SiteRuleRegistry = SiteRuleRegistry(),
    debugSnapshot: ((String, Element) -> Void)? = nil
  ) {
    self.options = options
    self.videoPattern = options.allowedVideoURLPattern.isEmpty ? nil :
      try? NSRegularExpression(pattern: options.allowedVideoURLPattern, options: .caseInsensitive)
    self.allowConditionalCleaning = allowConditionalCleaning
    self.allowWeightClasses = allowWeightClasses
    self.rules = rules
    self.debugSnapshot = debugSnapshot
  }

  // MARK: - Main Article Preparation

  /// Prepare article content for output
  /// This is the main entry point for article cleaning
  func prepArticle(_ articleContent: Element) throws {
    dataTableNodeIDs.removeAll(keepingCapacity: true)

    // Remove unwanted elements FIRST (before cleanStyles removes class attributes)
    try removeUnwantedElements(articleContent)
    debugSnapshot?("prep.removeUnwantedElements", articleContent)

    // Preserve floated inline images as standalone blocks before styles are stripped.
    try promoteFloatedInlineImagesToFigures(articleContent)
    debugSnapshot?("prep.promoteFloatedInlineImages", articleContent)

    // Clean styles
    try cleanStyles(articleContent)
    debugSnapshot?("prep.cleanStyles", articleContent)

    // Match Mozilla _prepArticle data-table protection before conditional cleanup.
    try markDataTables(articleContent)
    debugSnapshot?("prep.markDataTables", articleContent)

    // Fix lazy images
    try fixLazyImages(articleContent)
    debugSnapshot?("prep.fixLazyImages", articleContent)

    // Match Mozilla _prepArticle conditional cleanup only when
    // FLAG_CLEAN_CONDITIONALLY is still active for the accepted pass.
    if allowConditionalCleaning {
      try cleanConditionally(articleContent, tag: "form")
      try cleanConditionally(articleContent, tag: "fieldset")
    }
    debugSnapshot?("prep.cleanConditionally.formFieldset", articleContent)

    // Match Mozilla prep for form controls.
    try cleanElementsByTag(articleContent, tags: ["input", "textarea", "select", "button"])
    debugSnapshot?("prep.cleanFormControls", articleContent)
    try removeLinkHeavyChromeDivs(articleContent)
    debugSnapshot?("prep.removeLinkHeavyChromeDivs", articleContent)
    try rules.applyArticleCleanerRules(phase: .preConversion, to: articleContent)
    debugSnapshot?("prep.preConversionSiteRules", articleContent)
    try removeSingleItemPromoLists(articleContent)
    debugSnapshot?("prep.removeSingleItemPromoLists", articleContent)
    try removeEmptyContainerDivs(articleContent)
    debugSnapshot?("prep.removeEmptyContainerDivs", articleContent)
    try rules.applyArticleCleanerRules(phase: .beforeConditionalCleanup, to: articleContent)
    debugSnapshot?("prep.removeShortRoleNoteCallouts", articleContent)
    if allowConditionalCleaning {
      try cleanConditionally(articleContent, tag: "table")
      try cleanConditionally(articleContent, tag: "ul")
      try cleanConditionally(articleContent, tag: "div")
    }
    debugSnapshot?("prep.cleanConditionally.tableUlDiv", articleContent)

    // Convert DIVs to Ps where appropriate
    try convertDivsToParagraphs(articleContent)
    debugSnapshot?("prep.convertDivsToParagraphs", articleContent)
    try collapseSingleDivWrappers(articleContent)
    debugSnapshot?("prep.collapseSingleDivWrappers", articleContent)
  }

  func hasAncestorTag(
    _ element: Element,
    tag: String,
    predicate: ((Element) -> Bool)? = nil
  ) -> Bool {
    DOMTraversal.hasAncestorTag(element, tagName: tag, maxDepth: 0, filter: predicate)
  }

  /// Post-process article content (equivalent to Mozilla's _prepArticle)
  /// This should be called after the main content extraction is complete
  func postProcessArticle(_ articleContent: Element) throws {
    // Remove BR tags that should not remain in final output.
    try removeExtraBRs(articleContent)

    // Remove empty paragraphs
    try removeEmptyParagraphs(articleContent)
    // Remove ad placeholders that survived extraction.
    try removeAdvertisementPlaceholders(articleContent)

    // Replace H1 with H2 (H1 should only be the article title)
    try replaceH1WithH2(articleContent)

    // Keep parity with Mozilla on known NYTimes wrapper tag normalization.
    try rules.applyArticleCleanerRules(phase: .postProcess, to: articleContent)

    // Flatten single-cell tables
    try handleSingleCellTables(articleContent)
  }

  func removeTitleMatchedHeaders(from element: Element, title: String) throws {
    func normalize(_ input: String) -> String {
      input
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        .lowercased()
    }

    let normalizedTitle = normalize(title)

    guard !normalizedTitle.isEmpty else { return }

    let headers = try element.select("h1, h2")
    for header in headers {
      let text = (try? header.text()) ?? ""
      let normalizedHeader = normalize(text)

      if normalizedHeader == normalizedTitle {
        try header.remove()
        continue
      }

      // Some pages split the visual title into stacked headings like:
      // "Topic:" + "Actual headline". Mozilla drops the prefix heading
      // when the concatenation still matches the extracted title.
      let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard trimmedText.hasSuffix(":"),
            let next = try? header.nextElementSibling(),
            ["H1", "H2", "H3", "H4", "H5", "H6"].contains(next.tagName().uppercased())
      else {
        continue
      }

      let nextText = (try? next.text()) ?? ""
      let combined = normalize("\(trimmedText) \(nextText)")
      if !combined.isEmpty,
         combined == normalizedTitle || normalizedTitle.hasSuffix(combined)
      {
        try header.remove()
      }
    }
  }
}
