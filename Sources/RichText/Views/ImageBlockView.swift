// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import NukeUI
import SwiftUI

struct ImageBlockView: View {
  let image: ArticleImage
  let style: ReaderStyle

  private var distinctAlt: String? {
    guard let alt = image.altText, !alt.isEmpty, alt != image.caption else { return nil }
    return alt
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let destination = image.linkURL {
        Link(destination: destination) {
          VStack(alignment: .leading, spacing: 8) {
            picture
            if distinctAlt == nil {
              // The link already exposes this caption as its label.
              caption.accessibilityLabel(Text(verbatim: "")).accessibilityHidden(true)
            }
          }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: distinctAlt ?? image.caption ?? destination.absoluteString))
      } else {
        picture
          .accessibilityLabel(Text(verbatim: distinctAlt ?? ""))
          .accessibilityHidden(distinctAlt == nil)
      }
      if image.linkURL == nil || distinctAlt != nil {
        caption
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder private var caption: some View {
    if let caption = image.caption {
      Text(verbatim: caption)
        .font(.system(size: style.baseFontSize * 0.85, design: style.fontDesign))
        .foregroundStyle(style.secondaryTextColor)
    }
  }

  private var picture: some View {
    LazyImage(url: image.url) { state in
      if let img = state.image {
        img.resizable().scaledToFit()
      } else if state.error != nil {
        if let fallback = distinctAlt ?? (image.caption == nil ? image.linkURL?.absoluteString : nil) {
          Text(verbatim: fallback)
            .font(.system(size: style.baseFontSize, design: style.fontDesign))
        }
      } else {
        Rectangle().fill(.quaternary).aspectRatio(16.0 / 9.0, contentMode: .fit)
      }
    }
    .frame(maxWidth: .infinity)
    .clipShape(RoundedRectangle(cornerRadius: 8))
  }
}
