// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import SwiftUI

/// Renders a parsed article as native SwiftUI. Sizes to its content, so it
/// composes inside a parent `ScrollView` (no nested scroll, no fixed height).
public struct RichTextView: View {
  private let blocks: [ArticleBlock]
  private let style: ReaderStyle
  /// Scale a percentage once. Scaling individual point sizes rounds both
  /// dimensions to display pixels, losing small adjustments in thumbnails.
  @ScaledMetric(relativeTo: .body) private var scalePercent: CGFloat = 100

  /// Creates a view that renders `blocks` with the given style.
  public init(blocks: [ArticleBlock], style: ReaderStyle = ReaderStyle()) {
    self.blocks = blocks
    self.style = style
  }

  private var scaledStyle: ReaderStyle {
    var scaled = style
    let factor = scalePercent / 100
    scaled.baseFontSize *= factor
    scaled.lineSpacing *= factor
    return scaled
  }

  public var body: some View {
    let style = scaledStyle
    LazyVStack(alignment: .leading, spacing: style.baseFontSize) {
      ForEach(blocks.indices, id: \.self) { index in
        BlockView(block: blocks[index], style: style)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .tint(style.linkColor)
    .foregroundStyle(style.textColor)
  }
}
