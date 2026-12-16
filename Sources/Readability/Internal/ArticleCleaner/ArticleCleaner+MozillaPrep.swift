// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Cleanup passes ported from Mozilla Readability.js `_prepArticle` and its
/// helpers. Faithful-to-upstream by design; behavioral deviations belong in
/// `ArticleCleaner+Heuristics` or a site rule, not here.
extension ArticleCleaner {
  /// Convert DIV elements to P elements where appropriate
  /// This implements Mozilla's div-to-p conversion logic
  func convertDivsToParagraphs(_ element: Element) throws {
    let divs = try DOMHelpers.selectExcludingRoot("div", in: element)

    for div in divs {
      // Skip if already converted
      guard div.tagName().lowercased() == "div" else { continue }
      // Skip detached top-level container created after extraction.
      guard div.parent() != nil else { continue }

      try DOMTraversal.wrapPhrasingContent(in: div)

      // If DIV has exactly one P child and low link density, unwrap to that P.
      if DOMTraversal.hasSingleTagInsideElement(div, tag: "P"),
         try DOMHelpers.getLinkDensity(div) < 0.25,
         !shouldPreserveFigureImageWrapper(div),
         !shouldPreserveMathFormulaWrapper(div),
         let parent = div.parent(),
         parent.children().count == 1
      {
        if let onlyChild = div.children().first {
          try div.replaceWith(onlyChild)
        }
        continue
      }

      // If no block children remain, convert DIV to P.
      if !DOMTraversal.hasChildBlockElement(div) {
        if shouldPreserveFigureImageWrapper(div) {
          continue
        }
        _ = try DOMHelpers.setNodeTag(div, newTag: "p")
      }
    }
  }

  /// Remove style attributes and presentational attributes
  func cleanStyles(_ element: Element) throws {
    // Match Mozilla: keep SVG subtree untouched.
    if element.tagName().lowercased() == "svg" {
      return
    }

    // Mozilla only removes presentational attributes here.
    for attr in Configuration.presentationalAttributes {
      try element.removeAttr(attr)
    }

    // Match Mozilla's deprecated width/height stripping for specific tags.
    if Configuration.deprecatedSizeAttributeElems.contains(element.tagName().uppercased()) {
      try element.removeAttr("width")
      try element.removeAttr("height")
    }

    // Recursively clean children
    for child in element.children() {
      try cleanStyles(child)
    }
  }

  func cleanElementsByTag(_ element: Element, tags: [String]) throws {
    let selector = tags.joined(separator: ", ")
    try element.select(selector).remove()
  }

  func cleanConditionally(_ root: Element, tag: String) throws {
    for node in try DOMHelpers.selectExcludingRoot(tag, in: root).reversed() {
      guard node.parent() != nil, try shouldRemove(node, tag: tag) else { continue }
      try node.remove()
    }
  }

  private func shouldRemove(_ node: Element, tag: String) throws -> Bool {
    let identity = DOMHelpers.getClassAndId(node)
    if try isProtected(node, identity: identity) {
      return false
    }

    let weight = getClassWeight(identity)
    if weight < 0 {
      return true
    }

    let text = try DOMHelpers.getInnerText(node)
    if hasManyCommas(text) {
      return false
    }
    // Disallowed embeds have already been removed during unwanted-element cleanup.
    if try !node.select("object, embed, iframe, video[src], video source[src], picture source[srcset]").isEmpty() {
      return false
    }
    if isAdvertisementWord(text) || isLoadingWord(text) {
      return true
    }

    let length = text.count
    let isList = try isMostlyList(node, tag: tag, length: length)
    let images = try node.select("img").count
    if isList, try isImageList(node, images: images) {
      return false
    }
    if try hasExcessControls(node, list: isList, images: images) {
      return true
    }

    return try lacksArticleContent(node, length: length, weight: weight, isList: isList, images: images)
  }

  private func lacksArticleContent(
    _ node: Element, length: Int, weight: Double, isList: Bool, images: Int
  ) throws -> Bool {
    let density = try DOMHelpers.getLinkDensity(node, knownTextLength: length)
    if !isList, length < 25, images == 0 || images > 2, density > 0, !hasAncestorTag(node, tag: "figure"),
       try textDensity(node, selector: "h1, h2, h3, h4, h5, h6", length: length) < 0.9
    {
      return true
    }
    if weight >= 25 || !isList {
      let threshold = (weight < 25 ? 0.2 : 0.5) + options.linkDensityModifier
      if density > threshold {
        return true
      }
    }
    guard images == 0 else { return false }
    return try textDensity(node, selector: Self.contentSelector, length: length) == 0
  }

  private func hasExcessControls(_ node: Element, list: Bool, images: Int) throws -> Bool {
    let paragraphs = try node.select("p").count
    if images > 1, paragraphs * 2 < images, !hasAncestorTag(node, tag: "figure") {
      return true
    }
    if !list, try node.select("li").count - 100 > paragraphs {
      return true
    }
    return try node.select("input").count > paragraphs / 3
  }

  private func isProtected(_ node: Element, identity: String) throws -> Bool {
    let dataType = try node.attr("data-type").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if dataType == "footnote" || dataType == "footnotes" {
      return true
    }
    if DOMHelpers.hasStructuredFootnotes(node, identity: identity, dataType: dataType) {
      return true
    }
    if DOMHelpers.isShareControl(identity), DOMHelpers.containsArticleMedia(node) {
      return true
    }
    if hasAncestorTag(node, tag: "code") || hasAncestorTag(node, tag: "table", predicate: isDataTable) {
      return true
    }
    guard !dataTableNodeIDs.isEmpty else { return false }
    return try node.select("table").contains(where: isDataTable)
  }

  private func isMostlyList(_ node: Element, tag: String, length: Int) throws -> Bool {
    if tag == "ul" || tag == "ol" {
      return true
    }
    return try textDensity(node, selector: "ul, ol", length: length) > 0.9
  }

  private func isImageList(_ node: Element, images: Int) throws -> Bool {
    guard !node.children().contains(where: { $0.children().count > 1 }) else { return false }
    return try images == node.select("li").count
  }

  private func hasManyCommas(_ text: String) -> Bool {
    let separators = CharacterSet(charactersIn: ",\u{060C}\u{FE50}\u{FE10}\u{FE11}\u{2E41}\u{2E34}\u{2E32}\u{FF0C}")
    return text.unicodeScalars.lazy.filter { separators.contains($0) }.prefix(10).count == 10
  }

  private static let contentSelector = (["span", "li", "td"] + Configuration.divToPElements.map { $0.lowercased() }).joined(separator: ", ")

  private func textDensity(_ element: Element, selector: String, length: Int) throws -> Double {
    guard length > 0 else { return 0 }
    var total = 0
    for child in try element.select(selector) {
      total += try DOMHelpers.getInnerText(child).count
    }
    return Double(total) / Double(length)
  }

  func markDataTables(_ root: Element) throws {
    for table in try DOMHelpers.selectExcludingRoot("table", in: root) where try containsTabularData(table) {
      dataTableNodeIDs.insert(ObjectIdentifier(table))
    }
  }

  private func containsTabularData(_ table: Element) throws -> Bool {
    guard try table.attr("role") != "presentation", try table.attr("datatable") != "0" else { return false }
    if try !table.attr("summary").isEmpty {
      return true
    }
    if let caption = try table.select("caption").first(), !caption.getChildNodes().isEmpty {
      return true
    }
    if try !table.select("col, colgroup, tfoot, thead, th").isEmpty() {
      return true
    }
    if try table.select("table").contains(where: { $0 !== table }) {
      return false
    }

    let size = try getRowAndColumnCount(table)
    guard size.rows > 1, size.columns > 1 else { return false }
    return size.rows >= 10 || size.columns > 4 || size.rows * size.columns > 10
  }

  private func getRowAndColumnCount(_ table: Element) throws -> (rows: Int, columns: Int) {
    /// Larger values cannot affect the classification. Bound each addend
    /// before addition, even when an attribute contains Int.max.
    func span(_ cell: Element, _ name: String, limit: Int) -> Int {
      let value = Int((try? cell.attr(name)) ?? "") ?? 1
      return min(max(1, value), limit)
    }

    var rows = 0
    var columns = 0
    for (index, row) in try table.select("tr").enumerated() {
      let rowNumber = min(index + 1, 10)
      rows = max(rows, rowNumber)
      var width = 0
      for cell in row.children() where ["td", "th"].contains(cell.tagName().lowercased()) {
        rows = max(rows, min(10, rowNumber - 1 + span(cell, "rowspan", limit: 10)))
        width = min(5, width + span(cell, "colspan", limit: 5))
      }
      columns = max(columns, width)
    }
    return (rows, columns)
  }

  private func isDataTable(_ element: Element) -> Bool {
    dataTableNodeIDs.contains(ObjectIdentifier(element))
  }

  private func shouldPreserveFigureImageWrapper(_ element: Element) -> Bool {
    DOMHelpers.shouldPreserveFigureImageWrapper(
      element,
      hasFigureAncestor: hasAncestorTag(element, tag: "figure")
    )
  }

  /// Preserve wrappers for math-render image blocks (for example Wikimedia math formulas),
  /// where Mozilla keeps `div > p > img` structure.
  private func shouldPreserveMathFormulaWrapper(_ element: Element) -> Bool {
    guard DOMTraversal.hasSingleTagInsideElement(element, tag: "P") else { return false }
    return (try? element.select("p > img[src*='/media/math/render/']")).map { !$0.isEmpty() } ?? false
  }

  private func isAdvertisementWord(_ text: String) -> Bool {
    let pattern = "^(ad(vertising|vertisement)?|pub(licité)?|werb(ung)?|广告|Реклама|Anuncio)$"
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
      .range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
  }

  private func isLoadingWord(_ text: String) -> Bool {
    let pattern = "^((loading|正在加载|Загрузка|chargement|cargando)(…|\\.\\.\\.)?)$"
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
      .range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
  }

  /// Get class/id weight for an element
  private func getClassWeight(_ classAndId: String) -> Double {
    guard allowWeightClasses else { return 0 }
    var weight: Double = 0

    if !Configuration.matchedNegativePatterns(in: classAndId).isEmpty {
      weight -= 25
    }
    if Configuration.positivePatterns.contains(where: { classAndId.contains($0) }) {
      weight += 25
    }

    return weight
  }

  // MARK: - Single Cell Table Handling

  /// Convert single-cell tables to divs or ps
  func handleSingleCellTables(_ element: Element) throws {
    let tables = try element.select("table")

    for table in tables {
      let tbody: Element = if DOMTraversal.hasSingleTagInsideElement(table, tag: "TBODY"), let firstChild = table.children().first {
        firstChild
      } else {
        table
      }

      guard DOMTraversal.hasSingleTagInsideElement(tbody, tag: "TR"), let row = tbody.children().first else {
        continue
      }

      let cellTag: String
      if DOMTraversal.hasSingleTagInsideElement(row, tag: "TD") {
        cellTag = "TD"
      } else if DOMTraversal.hasSingleTagInsideElement(row, tag: "TH") {
        cellTag = "TH"
      } else {
        continue
      }

      guard row.children().count == 1,
            let cell = row.children().first,
            cell.tagName().uppercased() == cellTag
      else {
        continue
      }

      // Determine new tag based on content
      let allPhrasing = cell.getChildNodes().allSatisfy { DOMTraversal.isPhrasingContent($0) }
      let newTag = allPhrasing ? "p" : "div"

      let newElement = try DOMHelpers.setNodeTag(cell, newTag: newTag)
      if newTag == "p" {
        try newElement.removeAttr("dir")
      }
      try table.replaceWith(newElement)
    }
  }

  // MARK: - Post-Processing (_prepArticle functionality)

  /// Remove BR tags that appear before P tags or at the end of containers
  func removeExtraBRs(_ element: Element) throws {
    let brs = try element.select("br")

    for br in brs {
      if shouldRemoveBRBeforeParagraph(br) {
        try br.remove()
      }
    }
  }

  /// Remove BR only when it is part of a BR chain that leads into a paragraph.
  /// Keep trailing BRs that are not followed by paragraph content.
  private func shouldRemoveBRBeforeParagraph(_ br: Element) -> Bool {
    var cursor = br.nextSibling()

    while let node = cursor {
      if let text = node as? TextNode {
        if text.text().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          cursor = node.nextSibling()
          continue
        }
        return false
      }

      if let el = node as? Element {
        let tag = el.tagName().lowercased()
        if tag == "br" {
          cursor = node.nextSibling()
          continue
        }
        return tag == "p"
      }

      cursor = node.nextSibling()
    }

    return false
  }

  /// Remove empty paragraph elements
  func removeEmptyParagraphs(_ element: Element) throws {
    for paragraph in try element.select("p") {
      guard try paragraph.text().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !DOMHelpers.containsArticleMedia(paragraph) else { continue }
      try paragraph.remove()
    }
  }

  /// Replace H1 elements with H2 (H1 should be reserved for article title)
  func replaceH1WithH2(_ element: Element) throws {
    let h1s = try element.select("h1")

    for h1 in h1s {
      _ = try DOMHelpers.setNodeTag(h1, newTag: "h2")
    }
  }
}
