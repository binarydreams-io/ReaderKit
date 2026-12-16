// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import OSLog
import SwiftSoup

/// Selects the best content candidate from a list of scored elements
/// Implements Mozilla Readability.js candidate selection logic
final class CandidateSelector {
  private let options: ReadabilityOptions
  private let scoringManager: NodeScoringManager
  private let inspectionContext: InspectionContext?
  private let rules: SiteRuleRegistry

  init(
    options: ReadabilityOptions,
    scoringManager: NodeScoringManager,
    rules: SiteRuleRegistry = SiteRuleRegistry(),
    inspectionContext: InspectionContext? = nil
  ) {
    self.options = options
    self.scoringManager = scoringManager
    self.rules = rules
    self.inspectionContext = inspectionContext
  }

  // MARK: - Top Candidate Selection

  /// Select the top candidate from a list of elements
  /// - Parameters:
  ///   - elements: Elements to score and select from
  ///   - doc: The document for creating fallback elements
  /// - Returns: The selected top candidate element
  /// - Throws: SwiftSoup errors
  func selectTopCandidate(from elements: [Element], in doc: Document) throws -> Element {
    let candidates = try collectTopCandidates(from: elements)
    if let inspectionContext {
      let snapshots = candidates.all.map { makeCandidateInfo($0.element) }
      inspectionContext.recordTopCandidates(snapshots)
    }
    if options.isDebugLoggingEnabled {
      let summaries = candidates.all.enumerated().map { "[\($0.offset)] \(describe($0.element.element))" }
      Logger.parser.debug("Top candidates: \(summaries.joined(separator: " | "), privacy: .private)")
    }

    let selected: Element
    if let best = candidates.all.first, best.element.tagName().lowercased() != "body" {
      let common = findBetterTopCandidate(from: best.element, topCandidates: candidates)
      scoringManager.initializeNode(common)
      let promoted = promoteSingleChildCandidate(findBetterParentCandidate(common))
      let schemaCandidate = promoteSchemaArticleParentIfNeeded(promoted)
      selected = try rules.semanticAncestor(of: schemaCandidate) ?? schemaCandidate
    } else {
      selected = try createFallbackCandidate(in: doc)
    }

    scoringManager.initializeNode(selected)
    if options.isDebugLoggingEnabled {
      let description = describe(selected)
      Logger.parser.debug("Chosen top candidate: \(description, privacy: .private)")
    }
    inspectionContext?.recordFinalCandidate(makeCandidateInfo(selected))
    return selected
  }

  // MARK: - Candidate Collection

  /// Collect and score elements into top candidates
  private func collectTopCandidates(from elements: [Element]) throws -> TopCandidates {
    let topCandidates = TopCandidates(maxCount: options.topCandidateCount)

    for element in elements {
      let score = try scoringManager.adjustedScore(for: element)
      if score > 0 {
        topCandidates.add(Candidate(element: element, score: score))
      }
    }

    return topCandidates
  }

  // MARK: - Alternative Ancestor Analysis

  /// Find a better top candidate if the current one contains multiple good candidates
  /// This implements the alternative ancestor analysis from Mozilla Readability.js
  func findBetterTopCandidate(from topCandidate: Element, topCandidates: TopCandidates) -> Element {
    // Preserve explicit site-specific candidates that should not be
    // promoted into outer layout wrappers.
    if rules.shouldKeepCandidate(topCandidate) {
      return topCandidate
    }

    guard let topScore = topCandidates.all.first?.score, topScore > 0 else { return topCandidate }
    let alternativeAncestors = topCandidates.all.dropFirst()
      .filter { $0.score / topScore >= Configuration.minScoreRatioForAlternative }
      .map { DOMTraversal.getNodeAncestors($0.element) }
    guard alternativeAncestors.count >= Configuration.minimumTopCandidates else { return topCandidate }

    // Find a common ancestor that appears in at least 3 alternative ancestor lists
    var parentOfTopCandidate: Element? = topCandidate.parent()

    while let parent = parentOfTopCandidate,
          parent.tagName().uppercased() != "BODY"
    {
      let sharedCount = alternativeAncestors.count { ancestors in
        ancestors.contains { $0 === parent }
      }
      if sharedCount >= Configuration.minimumTopCandidates {
        return parent
      }
      parentOfTopCandidate = parent.parent()
    }

    return topCandidate
  }

  // MARK: - Single Child Promotion

  /// If the top candidate is the only child, promote to parent
  /// This helps sibling joining logic find adjacent content
  func promoteSingleChildCandidate(_ candidate: Element) -> Element {
    var currentCandidate: Element = candidate
    var parentOfTopCandidate: Element? = candidate.parent()

    while let parent = parentOfTopCandidate,
          parent.tagName().uppercased() != "BODY",
          parent.children().count == 1
    {
      if rules.shouldKeepCandidate(currentCandidate) {
        break
      }
      currentCandidate = parent
      parentOfTopCandidate = parent.parent()
    }

    return currentCandidate
  }

  // MARK: - Parent Score Traversal

  /// Stop at the first increase in score, or below one third of the original score.
  func findBetterParentCandidate(_ candidate: Element) -> Element {
    var lastScore = scoringManager.getContentScore(for: candidate)
    let threshold = lastScore / 3
    inspectionContext?.recordPromotionStep(
      candidate, score: lastScore, action: "initial (threshold \u{2265} \(String(format: "%.3f", threshold)))"
    )

    var next = candidate.parent()
    while let parent = next, parent.tagName().lowercased() != "body" {
      next = parent.parent()
      guard scoringManager.isInitialized(parent) else { continue }
      let score = scoringManager.getContentScore(for: parent)
      if score < threshold {
        inspectionContext?.recordPromotionStep(parent, score: score, action: "below threshold, stopped")
        break
      }
      if score > lastScore {
        let keep = rules.shouldKeepCandidate(candidate)
        inspectionContext?.recordPromotionStep(parent, score: score, action: keep ? "guard kept original" : "rose \u{2192} PROMOTED")
        return keep ? candidate : parent
      }
      inspectionContext?.recordPromotionStep(parent, score: score, action: "fell, continue")
      lastScore = score
    }
    return candidate
  }

  private func promoteSchemaArticleParentIfNeeded(_ candidate: Element) -> Element {
    if let promoted = rules.promotedCandidate(from: candidate) {
      return promoted
    }

    if candidate.tagName().uppercased() == "SECTION" {
      let sectionItemprop = ((try? candidate.attr("itemprop")) ?? "").lowercased()
      if sectionItemprop.contains("articlebody"),
         let parent = candidate.parent(),
         parent.tagName().uppercased() == "ARTICLE"
      {
        let itemtype = ((try? parent.attr("itemtype")) ?? "").lowercased()
        if itemtype.contains("newsarticle") {
          return parent
        }
      }
    }

    return candidate
  }

  private func describe(_ element: Element) -> String {
    let tag = element.tagName().lowercased()
    let id = element.id()
    let cls = ((try? element.className()) ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let score = String(format: "%.3f", scoringManager.getContentScore(for: element))
    let children = element.children().count
    var desc = tag
    if !id.isEmpty {
      desc += "#\(id)"
    }
    if !cls.isEmpty {
      desc += ".(\(cls))"
    }
    desc += "{score=\(score),children=\(children)}"
    return desc
  }

  // MARK: - Inspection Helpers

  /// Build an `InspectionReport.Candidate` snapshot for the given element.
  private func makeCandidateInfo(_ element: Element) -> InspectionReport.Candidate {
    let score = scoringManager.initializeNode(element)
    return InspectionReport.Candidate(
      descriptor: InspectionDOMHelpers.conciseElementDescriptor(element),
      path: InspectionDOMHelpers.nodePath(element),
      depth: InspectionDOMHelpers.elementDepth(element),
      score: score.contentScore,
      baseScore: score.baseScore,
      classWeightTotal: score.classWeight,
      classWeightComponents: score.components,
      childrenScore: score.childrenScore,
      linkDensityAdjustment: score.contentScore - score.rawScore
    )
  }

  /// Keep text and comments as well as element children in the fallback.
  private func createFallbackCandidate(in doc: Document) throws -> Element {
    guard let body = doc.body() else { return doc }
    let wrapper = try doc.createElement("div")
    for child in body.getChildNodes() {
      try wrapper.appendChild(child)
    }
    try body.appendChild(wrapper)
    return wrapper
  }
}
