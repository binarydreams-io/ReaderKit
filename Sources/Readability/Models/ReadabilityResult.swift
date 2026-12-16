// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation

/// The readable article and the metadata that `Readability.parse()` extracts from a page.
public struct ReadabilityResult: Sendable {
  /// The article title.
  public let title: String
  /// The author or byline text.
  public let byline: String?
  /// The text direction of the document, as the HTML `dir` attribute gives it.
  public let dir: String?
  /// The language of the document, as the HTML `lang` attribute gives it.
  public let lang: String?
  /// The cleaned article HTML.
  public let content: String
  /// The plain text of the article.
  public let textContent: String
  /// A short summary of the article.
  public let excerpt: String?
  /// The number of `Character` values in `textContent`.
  public let textLength: Int
  /// The name of the publication.
  public let siteName: String?
  /// The publication time exactly as the page metadata gives it.
  ///
  /// The format changes from site to site. Use `publishedDate` for a parsed value.
  public let publishedTime: String?

  /// Creates a result from extracted article values.
  ///
  /// The initializer calculates `textLength` from `textContent`.
  public init(
    title: String,
    byline: String? = nil,
    dir: String? = nil,
    lang: String? = nil,
    content: String,
    textContent: String,
    excerpt: String? = nil,
    siteName: String? = nil,
    publishedTime: String? = nil
  ) {
    self.title = title
    self.byline = byline
    self.dir = dir
    self.lang = lang
    self.content = content
    self.textContent = textContent
    self.excerpt = excerpt
    self.textLength = textContent.count
    self.siteName = siteName
    self.publishedTime = publishedTime
  }
}

extension ReadabilityResult {
  /// Parses the publication time on each access.
  ///
  /// Accepts a calendar date (midnight UTC) or an ISO 8601 date-time with
  /// seconds, an optional fraction and a time zone. Returns `nil` for invalid
  /// dates and for times without a zone. The original string is unchanged.
  public var publishedDate: Date? {
    Self.parsePublishedTime(publishedTime)
  }

  static func parsePublishedTime(_ publishedTime: String?) -> Date? {
    guard let value = publishedTime?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }

    // Foundation accepts prefixes and normalizes dates such as February 31.
    let day = String(value.prefix(10))
    let calendarDate = Date.ISO8601FormatStyle().year().month().day()
    guard let date = try? calendarDate.parse(day), calendarDate.format(date) == day else { return nil }
    if value == day {
      return date
    }

    let time = value.dropFirst(10)
    guard time.wholeMatch(of: /T(?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](?:\.[0-9]+)?(?:Z|[+-](?:[01][0-9]|2[0-3]):?[0-5][0-9])/) != nil else {
      return nil
    }
    let timestamp = Date.ISO8601FormatStyle(includingFractionalSeconds: time.contains("."))
    return try? timestamp.parse(value)
  }
}
