// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// One score per node, scoped to a single extraction attempt.
struct NodeScore {
  let baseScore: Double
  private(set) var classWeight = 0.0
  private(set) var components: [InspectionReport.ClassWeightComponent] = []
  var childrenScore = 0.0
  var linkDensity = 0.0

  var rawScore: Double {
    baseScore + classWeight + childrenScore
  }

  var contentScore: Double {
    rawScore * (1 - linkDensity)
  }

  init(_ element: Element, weightClasses: Bool, recordComponents: Bool) {
    self.baseScore = switch element.tagName().lowercased() {
    case "div": 5
    case "pre", "td", "blockquote": 3
    case "address", "ol", "ul", "dl", "dd", "dt", "li", "form": -3
    case "h1", "h2", "h3", "h4", "h5", "h6", "th": -5
    default: 0
    }

    guard weightClasses else { return }
    applyWeight(to: "class", value: (try? element.className()) ?? "", record: recordComponents)
    applyWeight(to: "id", value: element.id(), record: recordComponents)
  }

  private mutating func applyWeight(to attribute: String, value: String, record: Bool) {
    guard !value.isEmpty else { return }
    let lower = value.lowercased()
    func add(_ points: Double, side: String, matches: [String]) {
      guard !matches.isEmpty else { return }
      classWeight += points
      if record {
        components.append(.init(attribute: attribute, side: side, matchedPatterns: matches, points: points))
      }
    }

    add(Configuration.classWeightNegative, side: "negative", matches: Configuration.matchedNegativePatterns(in: lower))
    let classes = lower.split(whereSeparator: \.isWhitespace)
    let hasCTA = lower.split { $0.isWhitespace || $0 == "-" || $0 == "_" }.contains("cta")
    let tokens = hasCTA ? ["cta"] : []
    let phrases = classes.contains("call-to-action") ? ["call-to-action"] : []
    // A token and an exact phrase together contribute only one penalty.
    let side = switch (tokens.isEmpty, phrases.isEmpty) {
    case (false, false): "negative-token-phrase"
    case (false, true): "negative-token"
    default: "negative-phrase"
    }
    add(Configuration.classWeightNegative, side: side, matches: tokens + phrases)
    add(Configuration.classWeightPositive, side: "positive", matches: Configuration.positivePatterns.filter { lower.contains($0) })
  }
}

/// Nodes discovered during promotion use the same policy as paragraph ancestors.
final class NodeScoringManager {
  private let weightClasses: Bool
  private let recordComponents: Bool
  private var scores: [ObjectIdentifier: NodeScore] = [:]

  init(weightClasses: Bool = true, recordComponents: Bool = false) {
    self.weightClasses = weightClasses
    self.recordComponents = recordComponents
  }

  func getContentScore(for element: Element) -> Double {
    scores[ObjectIdentifier(element)]?.contentScore ?? 0
  }

  func isInitialized(_ element: Element) -> Bool {
    scores[ObjectIdentifier(element)] != nil
  }

  @discardableResult
  func initializeNode(_ element: Element) -> NodeScore {
    let key = ObjectIdentifier(element)
    if let score = scores[key] {
      return score
    }
    let score = NodeScore(element, weightClasses: weightClasses, recordComponents: recordComponents)
    scores[key] = score
    return score
  }

  func addToScore(_ value: Double, for element: Element) {
    let key = ObjectIdentifier(element)
    scores[key, default: NodeScore(element, weightClasses: weightClasses, recordComponents: recordComponents)].childrenScore += value
  }

  /// A paragraph contributes to at most five ancestors. It never scores itself.
  func scoreAncestors(of element: Element) throws {
    guard DOMHelpers.isProbablyVisible(element) else { return }
    let text = try element.text()
    let length = text.count
    guard length >= 25 else { return }
    let segments = text.split { $0 == "," || $0 == "\u{FF0C}" }.count
    let points = Double(1 + segments + min(length / 100, 3))
    var current = element.parent()
    for divisor in [1.0, 2, 6, 9, 12] {
      guard let ancestor = current, let parent = ancestor.parent() else { break }
      addToScore(points / divisor, for: ancestor)
      current = parent
    }
  }

  /// Write the density once without folding it into the child contribution.
  func adjustedScore(for element: Element) throws -> Double {
    let key = ObjectIdentifier(element)
    guard var score = scores[key] else { return 0 }
    score.linkDensity = try DOMHelpers.getLinkDensity(element)
    scores[key] = score
    return score.contentScore
  }
}

// MARK: - Candidate Structure

/// A candidate element with its associated score
struct Candidate {
  let element: Element
  let score: Double
}

// MARK: - Top Candidates Collection

/// Manages the top N candidates sorted by score
final class TopCandidates {
  private(set) var all: [Candidate] = []
  private let maxCount: Int

  init(maxCount: Int) {
    self.maxCount = max(0, maxCount)
  }

  /// Insert after equal scores to preserve document order.
  func add(_ candidate: Candidate) {
    let index = all.firstIndex { candidate.score > $0.score } ?? all.endIndex
    guard index < maxCount else { return }
    all.insert(candidate, at: index)
    if all.count > maxCount {
      all.removeLast()
    }
  }
}
