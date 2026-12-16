// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

extension Readability {

  private static func nonempty(_ value: String?) -> String? {
    guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
    return trimmed
  }

  func extractMetadata(rules: SiteRuleRegistry) throws -> Metadata {
    let tags = try extractMetaMetadata(rules: rules)
    guard options.parsesJSONLD, let article = try jsonLDArticle() else { return tags }
    let publisher = Self.nonempty((article["publisher"] as? [String: Any])?["name"] as? String)
    // Wikimedia puts its short description in the headline.
    let name = publisher?.lowercased().contains("wikimedia foundation") == true
      ? Self.nonempty(article["name"] as? String) : nil
    return Metadata(
      title: name ?? Self.nonempty(article["headline"] as? String) ?? tags.title,
      byline: extractAuthorFromJSONLD(article["author"]) ?? tags.byline,
      excerpt: try decodedDescription(article["description"] as? String) ?? tags.excerpt,
      siteName: publisher ?? tags.siteName,
      publishedTime: Self.nonempty(article["datePublished"] as? String) ?? tags.publishedTime
    )
  }

  /// Ordered keys are also the allowlist. Bare property=author is noisy,
  /// whereas name=author is a standard source for the article byline.
  private enum Field: CaseIterable {
    case title, byline, excerpt, site, published

    var keys: [String] {
      switch self {
      case .title:
        ["dc:title", "dcterm:title", "og:title", "twitter:title", "parsely-title", "title"]
      case .byline:
        [
          "dc:creator", "dcterm:creator", "author", "parsely-author", "weibo:article:author",
          "weibo:webpage:author", "article:author", "og:article:author", "twitter:creator", "og:author"
        ]
      case .excerpt:
        [
          "dc:description", "dcterm:description", "og:description", "weibo:article:description",
          "weibo:webpage:description", "description", "twitter:description"
        ]
      case .site: ["og:site_name", "twitter:site", "dc:publisher", "dcterm:publisher"]
      case .published: ["article:published_time", "parsely-pub-date"]
      }
    }

    static let recognized = Set(allCases.flatMap(\.keys))
  }

  private func extractMetaMetadata(rules: SiteRuleRegistry) throws -> Metadata {
    var values: [String: String] = [:]
    // Looking up [content] would index all attributes in the document,
    // including large SVG path data unrelated to metadata.
    for meta in try doc.getElementsByTag("meta") {
      guard let content = try Self.nonempty(meta.attr("content")) else { continue }
      for attribute in ["property", "name"] where meta.hasAttr(attribute) {
        let raw = try meta.attr(attribute)
        let keys = attribute == "property" ? raw.split(whereSeparator: \.isWhitespace) : [raw[...]]
        for key in keys {
          let normalized = canonicalMetaKey(String(key))
          guard Field.recognized.contains(normalized), normalized != "author" || attribute == "name" else { continue }
          values[normalized] = content
        }
      }
    }

    func value(_ field: Field) -> String? {
      field.keys.lazy.compactMap { values[$0] }.first
    }

    var byline = try rules.applyMetadataBylineRules(value(.byline), document: doc)
    if let author = byline, author.lowercased().hasPrefix("by ") {
      byline = String(author.dropFirst(3))
    }
    return Metadata(
      title: value(.title),
      byline: Self.nonempty(byline),
      excerpt: try decodedDescription(value(.excerpt)),
      siteName: value(.site),
      publishedTime: value(.published)
    )
  }

  private func decodedDescription(_ value: String?) throws -> String? {
    guard let source = Self.nonempty(value) else { return nil }
    return try Parser.unescapeEntities(source, false).replacingOccurrences(of: "\u{0}", with: "\u{fffd}")
  }

  private func canonicalMetaKey(_ raw: String) -> String {
    let key = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if key.hasPrefix("dc.") {
      return "dc:" + key.dropFirst(3)
    }
    for prefix in ["dcterm.", "dcterms.", "dcterms:"] where key.hasPrefix(prefix) {
      return "dcterm:" + key.dropFirst(prefix.count)
    }
    return key
  }

  private static let articleTypes = Set(Configuration.jsonLdArticleTypes.map { $0.lowercased() })

  private static func articleRank(_ type: Any?) -> Int? {
    let types = type as? [String] ?? [type as? String ?? ""]
    return types.compactMap { name -> Int? in
      guard let suffix = name.split(separator: "/").last else { return nil }
      switch suffix.lowercased() {
      case "newsarticle": return 0
      case "article": return 1
      case "webpage": return 3
      case let kind where articleTypes.contains(kind): return 2
      default: return nil
      }
    }.min()
  }

  private func jsonLDArticle() throws -> [String: Any]? {
    var best: [String: Any]?
    var bestRank = Int.max
    func visit(_ json: Any) {
      if let array = json as? [Any] {
        for entry in array {
          visit(entry)
        }
      } else if let object = json as? [String: Any] {
        if let rank = Self.articleRank(object["@type"]), rank < bestRank {
          best = object
          bestRank = rank
        }
        if let graph = object["@graph"] {
          visit(graph)
        }
      }
    }
    for script in try doc.getElementsByTag("script") {
      let type = try script.attr("type").trimmingCharacters(in: .whitespacesAndNewlines)
      guard type.lowercased() == "application/ld+json" else { continue }
      let text = try script.html().replacingOccurrences(of: "<![CDATA[", with: "").replacingOccurrences(of: "]]>", with: "")
      guard let json = try? JSONSerialization.jsonObject(with: Data(text.utf8)) else { continue }
      visit(json)
      if bestRank == 0 {
        break
      }
    }
    return best
  }

  func isLowQualityMetadataByline(_ byline: String) -> Bool {
    let trimmed = byline.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.hasPrefix("@"), trimmed.count > 1 {
      return true
    }

    let lower = trimmed.lowercased()
    if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
      return true
    }
    if lower.contains("facebook.com/") || lower.contains("twitter.com/") {
      return true
    }
    return false
  }

  private func extractAuthorFromJSONLD(_ author: Any?) -> String? {
    guard let author else { return nil }

    if let authorArray = author as? [Any] {
      let names = authorArray.compactMap { extractAuthorFromJSONLD($0) }
      return names.isEmpty ? nil : names.joined(separator: ", ")
    }

    if let authorString = author as? String {
      return Self.nonempty(authorString)
    }

    if let authorObject = author as? [String: Any],
       let name = authorObject["name"] as? String
    {
      return Self.nonempty(name)
    }

    return nil
  }
}
