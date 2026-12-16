// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import Foundation
import SwiftSoup

/// Adjacent text nodes share one run of HTML whitespace. Delay a trailing
/// space until there is text after it, preserving the original attributes.
struct InlineText {
  private var text = AttributedString()
  private var pendingSpace: AttributeContainer?

  mutating func append(_ source: String, attributes: AttributeContainer) {
    var run = ""
    var space = false
    for scalar in source.unicodeScalars {
      switch scalar.value {
      case 9, 10, 12, 13, 32:
        space = true
      default:
        if space {
          if run.isEmpty {
            pendingSpace = pendingSpace ?? attributes
          } else {
            run.append(" ")
          }
          space = false
        }
        run.unicodeScalars.append(scalar)
      }
    }
    if !run.isEmpty {
      if let pendingSpace, let last = text.characters.last, last != "\n" {
        text.append(AttributedString(" ", attributes: pendingSpace))
      }
      pendingSpace = nil
      text.append(AttributedString(run, attributes: attributes))
    }
    if space {
      pendingSpace = pendingSpace ?? attributes
    }
  }

  mutating func lineBreak() {
    pendingSpace = nil
    text.append(AttributedString("\n"))
  }

  mutating func flush(into blocks: inout [ArticleBlock], heading: Int?) {
    defer { self = InlineText() }
    guard !text.characters.isEmpty else { return }
    blocks.append(heading.map { .heading(level: $0, text) } ?? .paragraph(text))
  }
}

extension RichText {
  func inlineAttributes(for element: Element, inheriting attributes: AttributeContainer) throws -> AttributeContainer {
    var result = attributes
    var intent = attributes.inlinePresentationIntent ?? []
    switch element.tagName().lowercased() {
    case "strong", "b": intent.insert(.stronglyEmphasized)
    case "em", "i", "cite", "dfn", "var": intent.insert(.emphasized)
    case "code", "kbd", "samp", "tt": intent.insert(.code)
    case "s", "del", "strike": intent.insert(.strikethrough)
    case "a": result.link = try url(for: "href", in: element) ?? result.link
    default: break
    }
    if !intent.isEmpty {
      result.inlinePresentationIntent = intent
    }
    return result
  }

  func codeBlock(in element: Element) throws -> ArticleBlock? {
    var code = ""
    func collect(_ node: Node) {
      if let text = node as? TextNode {
        code += text.getWholeText()
      } else if let child = node as? Element {
        if child.tagName().lowercased() == "br" {
          code.append("\n")
        }
        for item in child.getChildNodes() {
          collect(item)
        }
      }
    }
    collect(element)
    guard !code.isEmpty else { return nil }
    let classes = try element.select("code").first()?.className() ?? element.className()
    let language = classes.split(whereSeparator: \.isWhitespace).first { $0.hasPrefix("language-") && $0.count > 9 }
    return .codeBlock(code: code, language: language.map { String($0.dropFirst(9)) })
  }
}
