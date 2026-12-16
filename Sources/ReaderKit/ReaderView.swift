// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import OSLog
import Readability
import RichText
import SwiftUI

/// Loads the article at `link`, extracts its readable content with Readability,
/// and renders it natively (no WebKit). Pass `style` to apply the reading theme,
/// font, and size — changing it re-renders without re-fetching or re-parsing.
public struct ReaderView: View {
  let link: URL
  let style: ReaderStyle
  /// Creates a reader for the article at `link`.
  public init(link: URL, style: ReaderStyle = .init()) {
    self.link = link
    self.style = style
  }

  public var body: some View {
    // A new article owns new state. Style changes keep the current task and content.
    ArticleView(link: link, style: style).id(link)
  }
}

private struct ArticleView: View {
  private enum Phase {
    case loading
    case loaded([ArticleBlock])
    case unavailable
  }

  let link: URL
  let style: ReaderStyle
  @State private var phase = Phase.loading

  var body: some View {
    Group {
      switch phase {
      case let .loaded(blocks):
        RichTextView(blocks: blocks, style: style)
      case .loading:
        VStack {
          ProgressView()
          Text("Article is loading...", bundle: .module)
        }
        .foregroundStyle(style.secondaryTextColor)
        .frame(maxWidth: .infinity)
        .containerRelativeFrame(.vertical)
      case .unavailable:
        ContentUnavailableView {
          Label {
            Text("Article not found", bundle: .module)
          } icon: {
            Image(systemName: "doc.questionmark")
          }
        }
        .foregroundStyle(style.secondaryTextColor)
        .frame(maxWidth: .infinity)
        .containerRelativeFrame(.vertical)
      }
    }
    .task {
      do {
        let blocks = try await ReaderLoader.load(from: link)
        try Task.checkCancellation()
        phase = blocks.isEmpty ? .unavailable : .loaded(blocks)
      } catch {
        // URLSession can report URLError.cancelled instead of CancellationError.
        guard !Task.isCancelled else { return }
        Logger.parser.error("Failed to load article: \(error, privacy: .private)")
        phase = .unavailable
      }
    }
  }
}
