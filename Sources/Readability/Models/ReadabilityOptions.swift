// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Configuration options for Readability parsing.
public struct ReadabilityOptions: Sendable {
  /// Maximum DOM element count after HTML parsing and again before scoring.
  /// Includes hidden elements and scripts in the original document. Nonpositive
  /// values disable the limit. This does not bound download size or HTML parsing.
  public var maxElementsToParse: Int

  /// Number of ranked candidates to consider. Zero and negative counts
  /// use the fallback selection without keeping ranked candidates.
  public var topCandidateCount: Int

  /// Character threshold for ending retries. A shorter nonempty article
  /// can still be returned when no attempt meets the threshold.
  public var minimumCharacterCount: Int

  /// Whether the output HTML keeps its CSS classes.
  public var preservesClasses: Bool

  /// Parse JSON-LD metadata when present.
  public var parsesJSONLD: Bool

  /// Classes to preserve in the output (in addition to defaults).
  public var classesToPreserve: [String]

  /// A regular expression that matches the URLs of allowed video embeds.
  ///
  /// An empty string selects the built-in list of video hosts. Custom
  /// patterns are matched case-insensitively against the source URL.
  /// An invalid pattern permits no embeds.
  public var allowedVideoURLPattern: String

  /// Value added to link density thresholds in conditional cleanup.
  /// A positive value tolerates a higher proportion of linked text.
  public var linkDensityModifier: Double

  /// Enable debug logging.
  public var isDebugLoggingEnabled: Bool

  /// Creates options with the given values. Each omitted value uses its default.
  public init(
    maxElementsToParse: Int = 0,
    topCandidateCount: Int = 5,
    minimumCharacterCount: Int = 500,
    preservesClasses: Bool = false,
    parsesJSONLD: Bool = true,
    classesToPreserve: [String] = [],
    allowedVideoURLPattern: String = "",
    linkDensityModifier: Double = 0.0,
    isDebugLoggingEnabled: Bool = false
  ) {
    self.maxElementsToParse = maxElementsToParse
    self.topCandidateCount = topCandidateCount
    self.minimumCharacterCount = minimumCharacterCount
    self.preservesClasses = preservesClasses
    self.parsesJSONLD = parsesJSONLD
    self.classesToPreserve = classesToPreserve
    self.allowedVideoURLPattern = allowedVideoURLPattern
    self.linkDensityModifier = linkDensityModifier
    self.isDebugLoggingEnabled = isDebugLoggingEnabled
  }

  /// The options with all default values.
  public static let `default` = ReadabilityOptions()
}

extension ReadabilityOptions {
  func validateElementCount(in document: Document) throws {
    guard maxElementsToParse > 0 else { return }
    let count = try document.getAllElements().count
    guard count <= maxElementsToParse else {
      throw ReadabilityError.tooManyElements(count: count, limit: maxElementsToParse)
    }
  }
}
