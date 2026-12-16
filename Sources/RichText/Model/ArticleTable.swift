// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import Foundation

/// A table in an article.
public struct ArticleTable: Sendable, Equatable {
  /// The text of each cell, row by row. Nested blocks are separated by newlines.
  public let rows: [[AttributedString]]
  /// The original blocks of each cell, indexed by row and column, including media.
  public let cellBlocks: [[[ArticleBlock]]]
  /// Whether the first nonempty row consists entirely of header cells.
  public let hasHeaderRow: Bool

  /// Creates a table from rows of cells.
  public init(rows: [[AttributedString]], hasHeaderRow: Bool) {
    self.rows = rows
    self.cellBlocks = rows.map { $0.map { [.paragraph($0)] } }
    self.hasHeaderRow = hasHeaderRow
  }

  /// Creates a table from the blocks in each cell. `rows` supplies a text
  /// representation for clients that only need the textual content.
  public init(cellBlocks: [[[ArticleBlock]]], hasHeaderRow: Bool) {
    self.cellBlocks = cellBlocks
    self.rows = cellBlocks.map { $0.map(Self.text) }
    self.hasHeaderRow = hasHeaderRow
  }

  private static func text(_ blocks: [ArticleBlock]) -> AttributedString {
    var result = AttributedString()
    func append(_ value: AttributedString) {
      guard !value.characters.isEmpty else { return }
      if !result.characters.isEmpty {
        result.append(AttributedString("\n"))
      }
      result.append(value)
    }
    for block in blocks {
      switch block {
      case let .paragraph(text), let .heading(_, text): append(text)
      case let .codeBlock(code, _): append(AttributedString(code))
      case let .blockquote(quote): append(text(quote))
      case let .list(_, items): items.forEach { append(text($0)) }
      case let .table(table): table.rows.forEach { $0.forEach(append) }
      case let .image(image): append(AttributedString(image.altText ?? image.caption ?? ""))
      case let .embed(embed): append(AttributedString(embed.title ?? ""))
      case .thematicBreak: break
      }
    }
    return result
  }
}
