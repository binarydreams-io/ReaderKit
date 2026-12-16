// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import NukeUI
import SwiftUI

struct EmbedBlockView: View {
  let embed: ArticleEmbed
  let style: ReaderStyle
  @Environment(\.openURL) private var openURL

  var body: some View {
    Button { openURL(embed.url) } label: {
      switch embed.kind {
      case let .video(posterURL):
        ZStack {
          if let posterURL {
            LazyImage(url: posterURL) { state in
              if let img = state.image {
                img.resizable().scaledToFit()
              } else {
                posterPlaceholder
              }
            }
          } else {
            posterPlaceholder
          }
          Image(systemName: "play.circle.fill")
            .font(.system(size: 48))
            .foregroundStyle(.white, .black.opacity(0.5))
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
      case .link:
        HStack(spacing: 10) {
          Image(systemName: "link")
          Text(verbatim: embed.title ?? embed.url.host() ?? embed.url.absoluteString)
            .font(.system(size: style.baseFontSize, design: style.fontDesign))
          Spacer()
          Image(systemName: "arrow.up.forward.square")
        }
        .padding(12)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
      }
    }
    .buttonStyle(.plain)
    .accessibilityLabel(accessibilityLabel)
  }

  private var posterPlaceholder: some View {
    Rectangle().fill(.quaternary).aspectRatio(16.0 / 9.0, contentMode: .fit)
  }

  private var accessibilityLabel: Text {
    if let title = embed.title, !title.isEmpty {
      return Text(verbatim: title)
    }
    switch embed.kind {
    case .video: return Text("Open video", bundle: .module)
    case .link: return Text(verbatim: embed.url.host() ?? embed.url.absoluteString)
    }
  }
}
