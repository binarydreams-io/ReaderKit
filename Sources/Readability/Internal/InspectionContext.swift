// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Internal mutable accumulator for per-pass extraction diagnostics.
/// Accumulates the public `InspectionReport` value types directly as
/// extraction proceeds; only the in-progress pass needs a mutable builder.
final class InspectionContext {
  /// Mutable staging area for the pass currently being recorded; frozen into
  /// an immutable `InspectionReport.PassAttempt` by `endPass`.
  private struct PassBuilder {
    let pass: ExtractionPass
    var preparationSnapshots: [InspectionReport.CleanupSnapshot] = []
    var topCandidates: [InspectionReport.Candidate] = []
    var promotionTrace: [InspectionReport.PromotionStep] = []
    var finalCandidate: InspectionReport.Candidate?
    var candidateContext: InspectionReport.CandidateContext?
    var siblingDecisions: [InspectionReport.SiblingDecision] = []
    var siteRuleDecisions: [InspectionReport.SiteRuleDecision] = []
    var contentSnapshot: InspectionReport.ContentSnapshot?
  }

  // MARK: - State

  private let charThreshold: Int
  private var passes: [InspectionReport.PassAttempt] = []
  private var currentPass: PassBuilder?
  private var cleanupSnapshots: [InspectionReport.CleanupSnapshot] = []
  private var documentDecisions: [InspectionReport.SiteRuleDecision] = []
  private var selectedPass: ExtractionPass?
  private var selectionReason: InspectionReport.SelectionReason = .siteFallback

  init(charThreshold: Int) {
    self.charThreshold = charThreshold
  }

  func beginPass(_ pass: ExtractionPass) {
    currentPass = PassBuilder(pass: pass)
  }

  func beginFinalCleanup(for pass: ExtractionPass?, reason: InspectionReport.SelectionReason) {
    selectedPass = pass
    selectionReason = reason
    cleanupSnapshots = passes.first { $0.passNumber == pass?.rawValue }?.preparationSnapshots ?? []
  }

  func recordTopCandidates(_ candidates: [InspectionReport.Candidate]) {
    currentPass?.topCandidates = candidates
  }

  func recordPromotionStep(_ element: Element, score: Double, action: String) {
    currentPass?.promotionTrace.append(
      InspectionReport.PromotionStep(
        descriptor: InspectionDOMHelpers.conciseElementDescriptor(element),
        path: InspectionDOMHelpers.nodePath(element), score: score, action: action
      )
    )
  }

  func recordFinalCandidate(_ info: InspectionReport.Candidate?) {
    currentPass?.finalCandidate = info
  }

  func recordCandidateContext(candidate: Element) {
    let parent = candidate.parent()
    currentPass?.candidateContext = InspectionReport.CandidateContext(
      candidateDescriptor: InspectionDOMHelpers.conciseElementDescriptor(candidate),
      candidatePath: InspectionDOMHelpers.nodePath(candidate),
      parentDescriptor: parent.map(InspectionDOMHelpers.conciseElementDescriptor),
      parentPath: parent.map(InspectionDOMHelpers.nodePath),
      ancestorChain: DOMTraversal.getNodeAncestors(candidate).map(InspectionDOMHelpers.location),
      siblingDescriptors: parent?.children().map(InspectionDOMHelpers.location) ?? []
    )
  }

  func recordSiblingDecision(
    _ sibling: Element, evaluation: SiblingMerger.Evaluation, threshold: Double, extractionID: String? = nil
  ) {
    currentPass?.siblingDecisions.append(
      InspectionReport.SiblingDecision(
        descriptor: InspectionDOMHelpers.conciseElementDescriptor(sibling),
        path: InspectionDOMHelpers.nodePath(sibling),
        tagName: sibling.tagName().lowercased(),
        className: (try? sibling.className()) ?? "",
        score: evaluation.score,
        bonus: evaluation.bonus,
        threshold: threshold,
        isVisible: evaluation.visible,
        decision: extractionID == nil ? (evaluation.shouldAppend ? "append" : "skip") : "extract",
        reason: extractionID == nil ? evaluation.reason : "site-rule-extract",
        siteRuleDecisionID: extractionID ?? evaluation.siteRuleDecisionID
      )
    )
  }

  func recordSiteRuleDecision(
    phase: String,
    ruleID: String,
    target: Element,
    action: String,
    result: Element? = nil,
    reason: String
  ) {
    let decision = InspectionReport.SiteRuleDecision(
      phase: phase,
      ruleID: ruleID,
      targetDescriptor: InspectionDOMHelpers.conciseElementDescriptor(target),
      targetPath: InspectionDOMHelpers.nodePath(target),
      action: action,
      resultDescriptor: result.map(InspectionDOMHelpers.conciseElementDescriptor),
      resultPath: result.flatMap { $0.parent() != nil ? InspectionDOMHelpers.nodePath($0) : nil },
      reason: reason
    )
    if currentPass != nil {
      currentPass?.siteRuleDecisions.append(decision)
    } else {
      documentDecisions.append(decision)
    }
  }

  func recordContentSnapshot(articleContent: Element, selectedCandidate: Element, contentLength: Int) {
    let children = articleContent.children()
    let wrapper = children.count == 1 && children.first?.tagName().lowercased() == "div" ? children.first : nil
    currentPass?.contentSnapshot = InspectionReport.ContentSnapshot(
      selectedCandidateDescriptor: InspectionDOMHelpers.conciseElementDescriptor(selectedCandidate),
      selectedCandidatePath: InspectionDOMHelpers.nodePath(selectedCandidate),
      articleChildCount: children.count,
      articleChildDescriptors: children.map(InspectionDOMHelpers.conciseElementDescriptor),
      usesSingleWrapper: wrapper != nil,
      wrapperDescriptor: wrapper.map(InspectionDOMHelpers.conciseElementDescriptor),
      wrapperPath: wrapper.map(InspectionDOMHelpers.nodePath),
      leadingBlocks: leadingBlocks(in: wrapper ?? articleContent),
      contentLength: contentLength
    )
  }

  private func leadingBlocks(in element: Element) -> [InspectionReport.BlockSummary] {
    element.children().prefix(8).map {
      InspectionReport.BlockSummary(
        descriptor: InspectionDOMHelpers.conciseElementDescriptor($0),
        path: InspectionDOMHelpers.nodePath($0),
        childCount: $0.children().count,
        textPreview: previewText(for: $0, limit: 80)
      )
    }
  }

  private func previewText(for element: Element, limit: Int) -> String {
    guard let raw = try? element.text() else { return "" }
    // A single wrapper can span the whole article. Stop after the preview.
    var preview = ""
    var space = false
    for character in raw {
      if character.isWhitespace {
        space = !preview.isEmpty
        continue
      }
      if space {
        preview.append(" ")
      }
      preview.append(character)
      if preview.count > limit {
        return String(preview.prefix(limit)) + "..."
      }
      space = false
    }
    return preview
  }

  func endPass(contentLength: Int) {
    guard let pass = currentPass else { return }
    passes.append(
      InspectionReport.PassAttempt(
        passNumber: pass.pass.rawValue,
        activeFlags: pass.pass.activeFlags,
        topCandidates: pass.topCandidates,
        initialWinner: pass.topCandidates.first,
        promotionTrace: pass.promotionTrace,
        finalCandidate: pass.finalCandidate,
        candidateContext: pass.candidateContext,
        siblingDecisions: pass.siblingDecisions,
        siteRuleDecisions: pass.siteRuleDecisions,
        contentSnapshot: pass.contentSnapshot,
        contentLength: contentLength,
        minimumCharacterCount: charThreshold,
        preparationSnapshots: pass.preparationSnapshots,
        isAccepted: contentLength >= charThreshold
      )
    )
    currentPass = nil
  }

  func recordCleanupSnapshot(stage: String, articleContent: Element) {
    let children = articleContent.children()
    let snapshot = InspectionReport.CleanupSnapshot(
      stage: stage,
      contentLength: ((try? articleContent.text()) ?? "").count,
      articleChildCount: children.count,
      articleChildDescriptors: children.map(InspectionDOMHelpers.conciseElementDescriptor),
      leadingBlocks: leadingBlocks(in: articleContent)
    )
    if currentPass != nil {
      currentPass?.preparationSnapshots.append(snapshot)
    } else {
      cleanupSnapshots.append(snapshot)
    }
  }

  func buildReport() -> InspectionReport {
    InspectionReport(
      selectedPassNumber: selectedPass?.rawValue,
      selectionReason: selectionReason,
      documentSiteRuleDecisions: documentDecisions,
      passes: passes,
      finalContentSnapshot: cleanupSnapshots.last.map {
        InspectionReport.FinalContentSnapshot(
          contentLength: $0.contentLength,
          articleChildCount: $0.articleChildCount,
          articleChildDescriptors: $0.articleChildDescriptors,
          leadingBlocks: $0.leadingBlocks
        )
      },
      cleanupSnapshots: cleanupSnapshots
    )
  }
}
