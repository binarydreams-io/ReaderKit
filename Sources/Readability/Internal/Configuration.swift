// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation

/// Configuration constants for Readability algorithm
/// Based on Mozilla Readability.js implementation
enum Configuration {

  // MARK: - Default Values

  /// A noscript fallback must contain at least this much text.
  static let defaultCharThreshold = 500

  /// Minimum number of top candidates for alternative ancestor selection
  static let minimumTopCandidates = 3

  /// Threshold ratio for alternative ancestor selection
  static let minScoreRatioForAlternative = 0.75

  // MARK: - Scoring Weights

  static let classWeightPositive: Double = 25
  static let classWeightNegative: Double = -25

  // MARK: - Sibling Merging Thresholds

  /// Minimum sibling score threshold (absolute minimum)
  static let siblingScoreThresholdMinimum: Double = 10

  /// Sibling score threshold as ratio of top candidate score
  static let siblingScoreThresholdRatio: Double = 0.2

  /// Content bonus for siblings with same class name as top candidate
  static let siblingClassNameBonusRatio: Double = 0.2

  // MARK: - Link Density Thresholds

  /// Link density threshold for P tag inclusion (long paragraphs)
  static let linkDensityThresholdLong: Double = 0.25

  /// Min length for "long" paragraph
  static let paragraphLengthLong: Int = 80

  // MARK: - Positive Patterns (content indicators)

  static let positivePatterns = [
    "article", "body", "content", "entry", "hentry", "h-entry",
    "main", "page", "pagination", "post", "text", "blog", "story"
  ]

  // MARK: - Negative Patterns (noise indicators)

  private static let negativeFragments = [
    "-ad-", "hidden",
    "banner", "combx", "comment", "com-", "contact",
    "foot", "footer", "footnote", "gdpr", "links-bar", "masthead",
    "media", "meta", "outbrain", "promo", "related", "scroll",
    "share", "shoutbox", "sidebar", "skyscraper", "sponsor",
    "shopping", "tags", "tool", "widget"
  ]

  /// All negative fragments match substrings except `hid`, which must be
  /// a complete token. Use the same matches to compute and explain the score.
  static func matchedNegativePatterns(in value: String) -> [String] {
    guard !value.isEmpty else { return [] }
    let lower = value.lowercased()
    var matches = negativeFragments.filter { lower.contains($0) }
    if lower.split(whereSeparator: \.isWhitespace).contains("hid") {
      matches.append("hid")
    }
    return matches
  }

  // MARK: - Unlikely Candidates (elements to remove)

  /// Elements that are unlikely to be content
  static let unlikelyCandidates = [
    "-ad-", "ai2html", "banner", "breadcrumbs", "combx", "comment",
    "community", "cover-wrap", "disqus", "extra", "footer", "gdpr",
    "header", "legends", "menu", "related", "remark", "replies",
    "rss", "shoutbox", "sidebar", "skyscraper", "social",
    "sponsor", "supplemental", "ad-break", "agegate", "pagination",
    "pager", "popup", "yom-remote", "form-contents"
  ]

  /// Elements that might be content despite matching unlikely patterns
  static let okMaybeItsACandidate = [
    "and", "article", "body", "column", "content", "main",
    "mathjax", "shadow"
  ]

  /// ARIA roles that indicate non-content elements
  static let unlikelyRoles = [
    "menu", "menubar", "complementary", "navigation",
    "alert", "alertdialog", "dialog"
  ]

  // MARK: - Byline Detection

  static let bylinePatterns = [
    "byline", "author", "dateline", "writtenby", "p-author"
  ]

  // MARK: - Element Sets for DOM Manipulation

  /// Elements that should be converted to DIV when altering siblings
  static let alterToDIVExceptions = [
    "DIV", "ARTICLE", "SECTION", "P", "OL", "UL", "FIGURE"
  ]

  /// Elements that indicate block content inside a DIV
  /// Match Mozilla `DIV_TO_P_ELEMS` exactly for output parity.
  static let divToPElements = [
    "BLOCKQUOTE", "DL", "DIV", "IMG", "OL", "P", "PRE", "TABLE", "UL"
  ]

  /// Phrasing content elements (inline elements)
  static let phrasingElements = [
    "ABBR", "AUDIO", "B", "BDO", "BR", "BUTTON", "CITE",
    "CODE", "DATA", "DATALIST", "DFN", "EM", "EMBED", "I",
    "IMG", "INPUT", "KBD", "LABEL", "MARK", "MATH", "METER",
    "NOSCRIPT", "OBJECT", "OUTPUT", "PROGRESS", "Q", "RUBY",
    "SAMP", "SCRIPT", "SELECT", "SMALL", "SPAN", "STRONG",
    "SUB", "SUP", "TEXTAREA", "TIME", "VAR", "WBR"
  ]

  // MARK: - Tags to Score

  /// Default element tags to score during grabArticle
  static let defaultTagsToScore = [
    "H2", "H3", "H4", "H5", "H6", "P", "TD", "PRE"
  ]

  // MARK: - Presentational Attributes (to remove)

  static let presentationalAttributes = [
    "align", "background", "bgcolor", "border", "cellpadding",
    "cellspacing", "frame", "hspace", "rules", "style",
    "valign", "vspace"
  ]

  /// Elements that may have deprecated size attributes
  static let deprecatedSizeAttributeElems = [
    "TABLE", "TH", "TD", "HR", "PRE"
  ]

  // MARK: - Classes to Preserve

  /// Classes that Readability sets itself and should preserve
  static let classesToPreserve = ["page"]

  // MARK: - JSON-LD Article Types

  static let jsonLdArticleTypes = [
    "Article", "AdvertiserContentArticle", "NewsArticle",
    "AnalysisNewsArticle", "AskPublicNewsArticle",
    "BackgroundNewsArticle", "OpinionNewsArticle",
    "ReportageNewsArticle", "ReviewNewsArticle", "Report",
    "SatiricalArticle", "ScholarlyArticle", "MedicalScholarlyArticle",
    "SocialMediaPosting", "BlogPosting", "LiveBlogPosting",
    "DiscussionForumPosting", "TechArticle", "APIReference"
  ]
}

/// Each retry relaxes one more constraint, in declaration order.
enum ExtractionPass: Int, CaseIterable {
  case strict = 1
  case keepUnlikely
  case ignoreWeights
  case skipConditionalCleanup

  var stripUnlikely: Bool {
    self == .strict
  }

  var weightClasses: Bool {
    self == .strict || self == .keepUnlikely
  }

  var cleanConditionally: Bool {
    self != .skipConditionalCleanup
  }

  var activeFlags: [String] {
    var names: [String] = []
    if stripUnlikely {
      names.append("STRIP")
    }
    if weightClasses {
      names.append("WEIGHT")
    }
    if cleanConditionally {
      names.append("CLEAN")
    }
    return names
  }
}
