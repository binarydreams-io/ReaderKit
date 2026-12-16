// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import ReaderKitMedia
import SwiftSoup

extension Readability {

  // MARK: - Content Serialization

  /// Both output paths own the detached subtree, so it can be cleaned in place.
  func cleanForOutput(_ cleaned: Element, rules: SiteRuleRegistry) throws {
    // Match Mozilla post-processing order:
    // 1) fix relative links/media URLs
    // 2) simplify nested wrappers
    // 3) optionally strip classes
    try fixRelativeURIs(cleaned)
    try simplifyNestedElements(cleaned)
    try rules.applySerializationRules(to: cleaned)
    if !options.preservesClasses {
      try cleanClasses(cleaned)
    }
    try trimParagraphBoundaryWhitespace(cleaned)
    try wrapOrphanRootCellContentIfNeeded(cleaned)
  }

  func serializeCleaned(_ element: Element) throws -> String {
    doc.outputSettings().prettyPrint(pretty: false)

    // SwiftSoup uses default pretty-print settings for detached nodes.
    // Attach the cleaned article temporarily so pre/code whitespace is
    // emitted with the document's output settings.
    let host = try doc.createElement("div")
    try host.appendChild(element)
    if let body = doc.body() {
      try body.appendChild(host)
    } else {
      try doc.appendChild(host)
    }
    defer {
      try? host.remove()
    }

    return try element.html()
  }

  /// A single `<td>`/`<th>` can end up as the page wrapper's only content
  /// (e.g. after `handleSingleCellTables` flattens a root-level single-cell
  /// table). A bare table cell can't stand outside a `<table>`, so Mozilla
  /// wraps the page wrapper's content in an extra `<div>` before output.
  /// Done here on the DOM — pre-serialization — rather than by pattern-matching
  /// the serialized HTML string and splicing a `<div>` into it with regex.
  private func wrapOrphanRootCellContentIfNeeded(_ articleContent: Element) throws {
    guard let pageWrapper = try articleContent.select("#readability-page-1").first(),
          let firstChild = pageWrapper.children().first,
          ["td", "th"].contains(firstChild.tagName().lowercased())
    else {
      return
    }

    let wrapper = try doc.createElement("div")
    while let child = pageWrapper.getChildNodes().first {
      try wrapper.appendChild(child)
    }
    try pageWrapper.appendChild(wrapper)
  }

  private func cleanClasses(_ element: Element) throws {
    let preservedClasses = Set(Configuration.classesToPreserve + options.classesToPreserve)
    let className = (try? element.className()) ?? ""
    let newClasses = className
      .split(separator: " ")
      .map(String.init)
      .filter { preservedClasses.contains($0) }
      .joined(separator: " ")

    if newClasses.isEmpty {
      try element.removeAttr("class")
    } else {
      try element.attr("class", newClasses)
    }

    for child in element.children() {
      try cleanClasses(child)
    }
  }

  private func fixRelativeURIs(_ articleContent: Element) throws {
    let resolver = try ArticleURLResolver(document: doc)
    for link in try articleContent.select("a[href]") {
      let href = try link.attr("href").trimmingCharacters(in: .whitespacesAndNewlines)
      guard !href.isEmpty else { continue }
      if href.lowercased().hasPrefix("javascript:") {
        try unwrapScriptLink(link)
      } else {
        try link.attr("href", resolver.resolve(href))
      }
    }

    for media in try articleContent.select("img, picture, figure, video, audio, source, iframe, embed, object") {
      for key in ["src", "poster"] where media.hasAttr(key) {
        try media.attr(key, resolver.resolve(media.attr(key)))
      }
      if media.tagName() == "object", media.hasAttr("data") {
        try media.attr("data", resolver.resolve(media.attr("data")))
      }
      if media.hasAttr("srcset") {
        let sources = try media.attr("srcset")
        try media.attr("srcset", ImageSource.rewritingURLs(in: sources, with: resolver.resolve))
      }
    }
  }

  private func unwrapScriptLink(_ link: Element) throws {
    let children = link.getChildNodes()
    if children.count == 1, let text = children.first as? TextNode {
      try link.replaceWith(TextNode(text.getWholeText(), doc.location()))
    } else {
      let span = try doc.createElement("span")
      for child in children {
        try span.appendChild(child)
      }
      try link.replaceWith(span)
    }
  }

  private func simplifyNestedElements(_ articleContent: Element) throws {
    var node: Element? = articleContent

    while let current = node {
      let next = DOMTraversal.getNextNode(current)
      let tagName = current.tagName().uppercased()

      if let _ = current.parent(),
         tagName == "DIV" || tagName == "SECTION",
         !current.id().hasPrefix("readability")
      {
        if DOMTraversal.isElementWithoutContent(current) {
          try current.remove()
        } else if DOMTraversal.hasSingleTagInsideElement(current, tag: "DIV") ||
          DOMTraversal.hasSingleTagInsideElement(current, tag: "SECTION"),
          let child = current.children().first
        {
          try DOMHelpers.copyAttributes(from: current, to: child)
          try current.replaceWith(child)
        }
      }

      node = next
    }
  }

  /// Remove pure-whitespace boundary text nodes from paragraphs to match jsdom output shape.
  private func trimParagraphBoundaryWhitespace(_ articleContent: Element) throws {
    let paragraphs = try articleContent.select("p")
    for paragraph in paragraphs {
      while let first = paragraph.getChildNodes().first as? TextNode,
            DOMTraversal.isWhitespace(first)
      {
        try first.remove()
      }

      while let last = paragraph.getChildNodes().last as? TextNode,
            DOMTraversal.isWhitespace(last)
      {
        try last.remove()
      }
    }
  }
}

/// The HTML base controls relative links, independently of the page's site rules.
private struct ArticleURLResolver {
  let documentURL: URL?
  let base: URL?

  init(document: Document) throws {
    let location = document.location()
    let page = location.isEmpty ? nil : URL(string: location)
    self.documentURL = page
    let href = try document.select("base[href]").first()?.attr("href").trimmingCharacters(in: .whitespacesAndNewlines)
    if let href, !href.isEmpty, let resolved = URL(string: href, relativeTo: page)?.absoluteURL, resolved.scheme != nil {
      self.base = resolved
    } else {
      self.base = page
    }
  }

  func resolve(_ raw: String) -> String {
    let uri = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !uri.isEmpty else { return raw }
    if uri.hasPrefix("#"), base == documentURL {
      return uri
    }
    if uri.lowercased().hasPrefix("data:") {
      return uri
    }

    if let resolved = URL(string: uri, relativeTo: base)?.absoluteURL, resolved.scheme != nil {
      return normalized(resolved)
    }
    guard let base else { return uri }
    if let escaped = uri.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed),
       let resolved = URL(string: escaped, relativeTo: base)?.absoluteURL
    {
      return normalized(resolved)
    }
    guard !uri.hasPrefix("/"), !uri.hasPrefix("#"), uri.firstMatch(of: /^[a-zA-Z][a-zA-Z0-9+.-]*:/) == nil else {
      return uri
    }
    let directory = base.hasDirectoryPath ? base : base.deletingLastPathComponent()
    return directory.absoluteString + uri
  }

  private func normalized(_ url: URL) -> String {
    guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
          parts.host != nil, parts.path.isEmpty else { return url.absoluteString }
    parts.path = "/"
    return parts.string ?? url.absoluteString
  }
}
