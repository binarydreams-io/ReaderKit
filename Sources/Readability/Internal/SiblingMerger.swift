// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Merges sibling content into the article content
/// Implements Mozilla Readability.js sibling merging logic
final class SiblingMerger {
  struct Evaluation {
    let shouldAppend: Bool
    let score: Double
    let bonus: Double
    let visible: Bool
    let reason: String
    let siteRuleDecisionID: String?
  }

  private let scoringManager: NodeScoringManager
  private let inspectionContext: InspectionContext?
  private let rules: SiteRuleRegistry

  init(
    scoringManager: NodeScoringManager,
    rules: SiteRuleRegistry = SiteRuleRegistry(),
    inspectionContext: InspectionContext? = nil
  ) {
    self.scoringManager = scoringManager
    self.rules = rules
    self.inspectionContext = inspectionContext
  }

  // MARK: - Main Sibling Merging

  /// Merge sibling content into article content
  /// - Parameters:
  ///   - topCandidate: The top candidate element
  ///   - doc: The document for creating elements
  /// - Returns: Article content element with merged siblings
  /// - Throws: SwiftSoup errors
  func mergeSiblings(topCandidate: Element, in doc: Document) throws -> Element {
    // Create article content container
    let articleContent = try doc.createElement("div")

    // Calculate sibling score threshold
    let siblingScoreThreshold = calculateSiblingScoreThreshold(for: topCandidate)

    // Get parent and siblings
    guard let parentOfTopCandidate = topCandidate.parent() else {
      // If no parent, clone the top candidate into document context
      let clone = try DOMHelpers.cloneElement(topCandidate, in: doc)
      let cloneTag = clone.tagName().uppercased()
      if cloneTag == "TD" || cloneTag == "TH" {
        let wrapper = try doc.createElement("div")
        try wrapper.appendChild(clone)
        try articleContent.appendChild(wrapper)
      } else {
        try articleContent.appendChild(clone)
      }
      return articleContent
    }

    let siblings = parentOfTopCandidate.children()

    // Get top candidate's class name for bonus calculation
    let topCandidateClassName = (try? topCandidate.className()) ?? ""

    var leading: [Element] = []
    var beforeTopCandidate = true
    for sibling in siblings {
      if sibling === topCandidate {
        beforeTopCandidate = false
      }
      let evaluation = try evaluateSiblingDecision(
        sibling, topCandidate: topCandidate, topCandidateClassName: topCandidateClassName,
        threshold: siblingScoreThreshold
      )
      // A ranked section keeps all its prose. Only extract media from
      // wrappers that would otherwise be skipped before the main article.
      if beforeTopCandidate, !evaluation.shouldAppend, evaluation.visible, evaluation.siteRuleDecisionID == nil,
         let extraction = try rules.siblingExtraction(sibling)
      {
        inspectionContext?.recordSiblingDecision(
          sibling, evaluation: evaluation, threshold: siblingScoreThreshold, extractionID: extraction.ruleID
        )
        leading.append(try DOMHelpers.cloneElement(extraction.element, in: doc))
        continue
      }
      inspectionContext?.recordSiblingDecision(sibling, evaluation: evaluation, threshold: siblingScoreThreshold)
      guard evaluation.shouldAppend else { continue }
      let content = try alterToDivIfNeeded(sibling, in: doc)
      if sibling === topCandidate {
        for element in leading.reversed() {
          try content.prependChild(element)
        }
      }
      try articleContent.appendChild(content)
    }

    let hasRTLDirectionInContext = hasRTLDirection(from: topCandidate)
    try unwrapRedundantSingleDivWrapper(
      in: articleContent,
      preserveWrapper: hasRTLDirectionInContext
    )
    return articleContent
  }

  // MARK: - Sibling Append Decision

  /// Determine if a sibling should be appended to article content
  private func evaluateSiblingDecision(
    _ sibling: Element,
    topCandidate: Element,
    topCandidateClassName: String,
    threshold: Double
  ) throws -> Evaluation {
    let score = scoringManager.getContentScore(for: sibling)
    let bonus = siblingClassBonus(
      for: sibling, topCandidate: topCandidate, topCandidateClassName: topCandidateClassName
    )
    let visible = sibling === topCandidate || DOMHelpers.isProbablyVisible(sibling)
    func decision(_ include: Bool, _ reason: String, ruleID: String? = nil) -> Evaluation {
      Evaluation(shouldAppend: include, score: score, bonus: bonus, visible: visible, reason: reason, siteRuleDecisionID: ruleID)
    }

    if sibling === topCandidate {
      return decision(true, "top-candidate")
    }
    guard visible else { return decision(false, "invisible") }
    let site = try rules.siblingInclusionDecision(sibling, topCandidate: topCandidate)
    if let site, !site.include {
      return decision(false, "site-rule-exclude", ruleID: site.ruleID)
    }
    if score + bonus >= threshold {
      return decision(true, "score-threshold")
    }

    let tag = sibling.tagName().lowercased()
    if tag == "p" {
      let reason = try paragraphDecisionReason(sibling)
      return decision(reason != nil, reason ?? "paragraph-rejected")
    }
    if tag == "br", try sibling.nextElementSibling() == nil {
      return decision(true, "trailing-br")
    }
    if let site {
      return decision(true, "site-rule-include", ruleID: site.ruleID)
    }
    return decision(false, "rejected")
  }

  // MARK: - Paragraph Special Handling

  /// Special handling for P tag siblings
  private func paragraphDecisionReason(_ p: Element) throws -> String? {
    let linkDensity = try DOMHelpers.getLinkDensity(p)
    let nodeContent = try p.text()
    let nodeLength = nodeContent.count

    // Long paragraph with low link density
    if nodeLength > Configuration.paragraphLengthLong,
       linkDensity < Configuration.linkDensityThresholdLong
    {
      return "paragraph-long-low-link-density"
    }

    // Short paragraph with no links and ends with period
    if nodeLength > 0,
       nodeLength < Configuration.paragraphLengthLong,
       linkDensity == 0,
       nodeContent.range(of: "\\.( |$)", options: .regularExpression) != nil
    {
      return "paragraph-short-terminal-period"
    }

    return nil
  }

  private func siblingClassBonus(
    for sibling: Element,
    topCandidate: Element,
    topCandidateClassName: String
  ) -> Double {
    let siblingClassName = (try? sibling.className()) ?? ""
    guard !topCandidateClassName.isEmpty, siblingClassName == topCandidateClassName else {
      return 0
    }
    let topScore = scoringManager.getContentScore(for: topCandidate)
    return topScore * Configuration.siblingClassNameBonusRatio
  }

  // MARK: - DIV Alteration

  /// Alter sibling to DIV if needed
  /// Elements in ALTER_TO_DIV_EXCEPTIONS are kept as-is
  /// Preserves the original order of child nodes (elements and text)
  private func alterToDivIfNeeded(_ element: Element, in doc: Document) throws -> Element {
    let tagName = element.tagName().uppercased()

    // Check if element is in exception list
    if Configuration.alterToDIVExceptions.contains(tagName) {
      // Clone into document context to ensure proper ownership
      return try DOMHelpers.cloneElement(element, in: doc)
    }

    // Create new DIV and move children using document context
    let div = try doc.createElement("div")
    try DOMHelpers.copyAttributes(from: element, to: div)
    try DOMHelpers.cloneChildNodes(from: element, to: div, in: doc)

    return div
  }

  /// Mozilla output often has direct children under article content.
  /// If we end up with a single anonymous DIV wrapper, unwrap it.
  private func unwrapRedundantSingleDivWrapper(
    in articleContent: Element,
    preserveWrapper: Bool
  ) throws {
    guard !preserveWrapper, articleContent.children().count == 1,
          let onlyChild = articleContent.children().first, DOMHelpers.isAnonymousDiv(onlyChild) else { return }

    // Keep wrappers that contain only paragraph children.
    let elementChildren = onlyChild.children()
    if !elementChildren.isEmpty,
       elementChildren.allSatisfy({ $0.tagName().uppercased() == "P" })
    {
      return
    }

    // Do not unwrap wrappers that only contain tabular structure.
    if try onlyChild.select("table").count > 0 && onlyChild.children().count == 1 {
      return
    }

    try onlyChild.unwrap()
  }

  /// Preserve wrapper when extraction context is in RTL direction.
  /// Mozilla keeps extra wrapper structure for several RTL fixtures.
  private func hasRTLDirection(from element: Element) -> Bool {
    func isRTL(_ candidate: Element) -> Bool {
      let dir = ((try? candidate.attr("dir")) ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .lowercased()
      return dir == "rtl"
    }

    if isRTL(element) {
      return true
    }

    if let nestedRTL = try? element.select("[dir=rtl]"),
       !nestedRTL.isEmpty()
    {
      return true
    }

    for ancestor in DOMTraversal.getNodeAncestors(element) where isRTL(ancestor) {
      return true
    }

    return false
  }

  // MARK: - Score Threshold Calculation

  /// Calculate the sibling score threshold for content merging
  /// - Parameter topCandidate: The top candidate element
  /// - Returns: Minimum score for siblings to be included
  func calculateSiblingScoreThreshold(for topCandidate: Element) -> Double {
    let topScore = scoringManager.getContentScore(for: topCandidate)
    return max(
      Configuration.siblingScoreThresholdMinimum,
      topScore * Configuration.siblingScoreThresholdRatio
    )
  }
}
