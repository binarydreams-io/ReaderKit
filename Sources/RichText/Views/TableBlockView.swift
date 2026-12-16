// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import SwiftUI

struct TableBlockView: View {
  let table: ArticleTable
  let style: ReaderStyle

  var body: some View {
    ScrollView(.horizontal) {
      Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
        ForEach(table.cellBlocks.indices, id: \.self) { rowIndex in
          let row = table.cellBlocks[rowIndex]
          let isHeader = table.hasHeaderRow && rowIndex == 0
          GridRow {
            ForEach(row.indices, id: \.self) { column in
              cell(row[column], isHeader: isHeader)
            }
          }
          if isHeader {
            Divider()
          }
        }
      }
      .padding(8)
    }
    .scrollIndicators(.hidden)
    .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
  }

  private func cell(_ blocks: [ArticleBlock], isHeader: Bool) -> some View {
    VStack(alignment: .leading, spacing: style.baseFontSize / 3) {
      ForEach(blocks.indices, id: \.self) { index in
        if case let .paragraph(text) = blocks[index] {
          Text(text)
            .font(.system(size: style.baseFontSize * 0.9, weight: isHeader ? .semibold : .regular, design: style.fontDesign))
        } else {
          BlockView(block: blocks[index], style: style)
            .frame(maxWidth: 280)
        }
      }
    }
  }
}
