// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Retries article extraction with progressively less restrictive cleanup, as in Mozilla Readability.
final class ContentExtractor {
  private static let headingTags = Set(["H1", "H2", "H3", "H4", "H5", "H6"])

  private let doc: Document
  private let options: ReadabilityOptions
  private let articleTitle: String
  private let metadataByline: String?
  private let rules: SiteRuleRegistry
  private let inspectionContext: InspectionContext?

  struct Article {
    let content: Element
    let byline: String?
    let dir: String?
    let lang: String?
  }

  /// Merging produces a detached subtree. Prepare it in place once and keep
  /// only that tree, its cleanup policy and the metadata needed for selection.
  private struct Attempt {
    let pass: ExtractionPass?
    let content: Element
    let cleaner: ArticleCleaner
    let textLength: Int
    let byline: String?
    let dir: String?
  }

  init(
    doc: Document,
    options: ReadabilityOptions,
    articleTitle: String = "",
    metadataByline: String? = nil,
    rules: SiteRuleRegistry? = nil,
    inspectionContext: InspectionContext? = nil
  ) {
    self.doc = doc
    self.options = options
    self.articleTitle = articleTitle
    self.metadataByline = metadataByline
    self.rules = rules ?? SiteRuleRegistry(document: doc, inspectionContext: inspectionContext)
    self.inspectionContext = inspectionContext
  }

  func extract() throws -> Article {
    try Task.checkCancellation()
    try options.validateElementCount(in: doc)
    guard let body = doc.body() else { throw ReadabilityError.elementNotFound(selector: "body") }

    doc.outputSettings().prettyPrint(pretty: false)
    let originalHTML = try body.html()
    var shortAttempts: [Attempt] = []
    var retryingCleanup = false

    for pass in ExtractionPass.allCases {
      try Task.checkCancellation()
      if pass != .strict {
        try body.html(originalHTML)
      }
      inspectionContext?.beginPass(pass)
      let attempt = try performExtraction(from: body, pass: pass)
      inspectionContext?.endPass(contentLength: attempt.textLength)

      if attempt.textLength >= options.minimumCharacterCount {
        let reason: InspectionReport.SelectionReason = retryingCleanup ? .postCleanupRetry : .thresholdMet
        if let result = try finalize(attempt, reason: reason) {
          return result
        }
        retryingCleanup = true
      } else if attempt.textLength > 0 {
        shortAttempts.append(attempt)
      }
    }

    // Stable sort preserves the earliest pass on a tie.
    for attempt in shortAttempts.sorted(by: { $0.textLength > $1.textLength }) {
      let reason: InspectionReport.SelectionReason = retryingCleanup ? .postCleanupRetry : .longestAttempt
      if let result = try finalize(attempt, reason: reason) {
        return result
      }
      retryingCleanup = true
    }

    if let recovered = try recoverArticle() {
      return recovered
    }
    throw ReadabilityError.contentTooShort(length: 0, minimumLength: options.minimumCharacterCount)
  }

  private func recoverArticle() throws -> Article? {
    guard let fallback = try rules.shortContentFallbackArticle(in: doc) else { return nil }

    inspectionContext?.beginFinalCleanup(for: nil, reason: .siteFallback)
    // Site rules may return a live node. Keep cleanup inside the article boundary.
    let content = try fallback.parent() == nil ? fallback : DOMHelpers.cloneElement(fallback, in: doc)
    let attempt = try prepare(content, pass: nil, byline: metadataByline, dir: nil)
    return try finalize(attempt, reason: .siteFallback)
  }

  private func performExtraction(from body: Element, pass: ExtractionPass) throws -> Attempt {
    let scoringManager = NodeScoringManager(
      weightClasses: pass.weightClasses,
      recordComponents: inspectionContext != nil
    )
    let cleaner = NodeCleaner(articleTitle: articleTitle, rules: rules)
    let selector = CandidateSelector(options: options, scoringManager: scoringManager, rules: rules, inspectionContext: inspectionContext)

    try cleaner.removeUnlikelyCandidates(from: body, stripUnlikelyCandidates: pass.stripUnlikely)
    try VisibilityRules.removeHiddenElements(from: body)
    let byline = try extractByline(from: body, cleaner: cleaner)

    // Phase 2: Collect and score elements
    let elementsToScore = try collectElementsToScore(from: body, cleaner: cleaner)

    for element in elementsToScore {
      try scoringManager.scoreAncestors(of: element)
    }

    // Phase 3: Select top candidate from all scored elements
    // Get all elements that have been initialized (have scores)
    let scoredElements = collectInitializedElementsForCandidateSelection(
      from: body,
      scoringManager: scoringManager
    )

    let topCandidate = try selector.selectTopCandidate(from: scoredElements, in: doc)
    inspectionContext?.recordCandidateContext(candidate: topCandidate)

    // Phase 4: Merge siblings
    let merger = SiblingMerger(
      scoringManager: scoringManager,
      rules: rules,
      inspectionContext: inspectionContext
    )
    let articleContent = try merger.mergeSiblings(
      topCandidate: topCandidate,
      in: doc
    )

    let attempt = try prepare(
      articleContent, pass: pass, byline: byline, dir: extractArticleDirection(topCandidate: topCandidate)
    )
    inspectionContext?.recordContentSnapshot(
      articleContent: articleContent, selectedCandidate: topCandidate, contentLength: attempt.textLength
    )
    return attempt
  }

  private func prepare(_ content: Element, pass: ExtractionPass?, byline: String?, dir: String?) throws -> Attempt {
    let policy = pass ?? .strict
    let cleaner = ArticleCleaner(
      options: options,
      allowConditionalCleaning: policy.cleanConditionally,
      allowWeightClasses: policy.weightClasses,
      rules: rules,
      debugSnapshot: inspectionContext?.recordCleanupSnapshot
    )
    try cleaner.prepArticle(content)
    inspectionContext?.recordCleanupSnapshot(stage: "after-prepArticle", articleContent: content)
    return try Attempt(
      pass: pass, content: content, cleaner: cleaner, textLength: content.text().count, byline: byline, dir: dir
    )
  }

  private func finalize(_ attempt: Attempt, reason: InspectionReport.SelectionReason) throws -> Article? {
    try Task.checkCancellation()
    if let pass = attempt.pass {
      inspectionContext?.beginFinalCleanup(for: pass, reason: reason)
    }
    let content = attempt.content
    try attempt.cleaner.postProcessArticle(content)
    inspectionContext?.recordCleanupSnapshot(stage: "after-postProcessArticle", articleContent: content)
    try attempt.cleaner.removeTitleMatchedHeaders(from: content, title: articleTitle)
    inspectionContext?.recordCleanupSnapshot(stage: "after-removeTitleMatchedHeaders", articleContent: content)
    try attempt.cleaner.trimBoundaryNonContent(content)
    inspectionContext?.recordCleanupSnapshot(stage: "after-trimBoundaryNonContent", articleContent: content)
    if !content.hasText() {
      guard try canKeepTextlessContent(content) else { return nil }
    }
    return Article(content: content, byline: attempt.byline, dir: attempt.dir, lang: extractDocumentLanguage())
  }

  private func canKeepTextlessContent(_ content: Element) throws -> Bool {
    if options.minimumCharacterCount <= 0,
       try !content.select("img[src], img[srcset], picture source[srcset], video[src], video source[src], iframe[src], object[data], embed[src]").isEmpty()
    {
      return true
    }
    return try rules.shouldKeepTextlessArticleContent(content)
  }

  private func extractDocumentLanguage() -> String? {
    guard let htmlElement = try? doc.select("html").first(),
          let lang = try? htmlElement.attr("lang").trimmingCharacters(in: .whitespacesAndNewlines),
          !lang.isEmpty
    else {
      return nil
    }
    return lang
  }

  private func extractArticleDirection(topCandidate: Element) -> String? {
    var nodesToCheck: [Element] = []

    if let parent = topCandidate.parent() {
      nodesToCheck.append(parent)

      var ancestor: Element? = parent.parent()
      while let currentAncestor = ancestor {
        nodesToCheck.append(currentAncestor)
        ancestor = currentAncestor.parent()
      }
    }

    nodesToCheck.insert(topCandidate, at: min(1, nodesToCheck.count))

    for node in nodesToCheck {
      guard let dir = try? node.attr("dir").trimmingCharacters(in: .whitespacesAndNewlines),
            !dir.isEmpty
      else {
        continue
      }
      return dir
    }
    return nil
  }

  // MARK: - Byline Extraction

  /// Resolve the byline before detaching its container. Site rules can use
  /// author links or timestamps that disappear during cleanup.
  private func extractByline(from body: Element, cleaner: NodeCleaner) throws -> String? {
    var node: Element? = body

    while let current = node {
      if let match = try cleaner.bylineMatch(in: current) {
        let author = try rules.applyBylineRules(metadataByline ?? match.text, document: doc)
        if match.removeContainer {
          try current.remove()
        }
        return author
      }

      node = DOMTraversal.getNextNode(current)
    }

    return try rules.applyBylineRules(metadataByline, document: doc)
  }

  // MARK: - Element Collection

  private func collectElementsToScore(from body: Element, cleaner: NodeCleaner) throws -> [Element] {
    var elements: [Element] = []
    let defaultTags = Set(Configuration.defaultTagsToScore.map { $0.uppercased() })
    var node: Element? = body
    while let current = node {
      let tag = current.tagName().uppercased()

      if tag == "H1" || tag == "H2",
         cleaner.headerDuplicatesTitle(current),
         !shouldPreserveHeadlineTimestampBlock(current)
      {
        node = DOMTraversal.removeAndGetNext(current)
        continue
      }

      if Self.headingTags.contains(tag),
         DOMTraversal.isElementWithoutContent(current)
      {
        node = DOMTraversal.removeAndGetNext(current)
        continue
      }

      if defaultTags.contains(tag) {
        elements.append(current)
      }

      if tag == "DIV" {
        try DOMTraversal.wrapPhrasingContent(in: current)
        let shouldPreserveFigureWrapper = shouldPreserveFigureImageWrapper(current)

        if DOMTraversal.hasSingleTagInsideElement(current, tag: "P"),
           try DOMHelpers.getLinkDensity(current) < 0.25,
           !shouldPreserveSingleParagraphWrapper(current),
           !shouldPreserveFigureWrapper
        {
          if let newNode = current.children().first {
            try current.replaceWith(newNode)
            elements.append(newNode)
            node = DOMTraversal.getNextNode(newNode)
            continue
          }
        } else if !DOMTraversal.hasChildBlockElement(current) {
          if shouldPreserveFigureWrapper {
            node = DOMTraversal.getNextNode(current)
            continue
          }
          let newNode = try DOMHelpers.setNodeTag(current, newTag: "p")
          elements.append(newNode)
          node = DOMTraversal.getNextNode(newNode)
          continue
        }
      }

      node = DOMTraversal.getNextNode(current)
    }

    return elements
  }

  private func collectInitializedElementsForCandidateSelection(
    from root: Element,
    scoringManager: NodeScoringManager
  ) -> [Element] {
    var initialized: [Element] = []
    var node: Element? = root
    while let current = node {
      if scoringManager.isInitialized(current) {
        initialized.append(current)
      }
      node = DOMTraversal.getNextNode(current)
    }
    return initialized
  }

  private func shouldPreserveSingleParagraphWrapper(_ element: Element) -> Bool {
    guard DOMHelpers.hasContainerIdentity(element) else { return false }
    // Keep explicit container identity for embedded media blocks only.
    return (try? element.select("iframe, embed, object, video").isEmpty()) == false
  }

  private func shouldPreserveFigureImageWrapper(_ element: Element) -> Bool {
    DOMHelpers.shouldPreserveFigureImageWrapper(
      element,
      hasFigureAncestor: DOMTraversal.hasAncestorTag(element, tagName: "figure", maxDepth: 0)
    )
  }

  /// Keep headline blocks that carry explicit schema headline semantics and a
  /// nearby timestamp. Some real-world article headers use this compact
  /// structure and Mozilla keeps it in extracted content.
  private func shouldPreserveHeadlineTimestampBlock(_ header: Element) -> Bool {
    let itemprop = ((try? header.attr("itemprop")) ?? "").lowercased()
    guard itemprop.contains("headline") else { return false }

    if rules.shouldPreserveHeadlineTimestampBlock(header) {
      return true
    }

    if (try? header.select("time").isEmpty()) == false {
      return true
    }
    if let parent = header.parent(),
       (try? parent.select("time").isEmpty()) == false
    {
      return true
    }
    return false
  }
}
