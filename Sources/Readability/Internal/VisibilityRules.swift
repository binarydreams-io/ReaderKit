// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Shared visibility/hidden-node rules used across extraction and cleanup.
enum VisibilityRules {
  /// Scoring visibility follows Mozilla behavior:
  /// hidden/style-hidden are invisible; aria-hidden may keep fallback-image.
  static func isProbablyVisibleForScoring(_ element: Element) -> Bool {
    var current: Element? = element
    while let node = current {
      if hasStyleHidden(node) || node.hasAttr("hidden") {
        return false
      }

      if isAriaHidden(node) {
        // Keep Mozilla's fallback-image exception only for the node itself.
        if node === element {
          let className = (try? element.className()) ?? ""
          if !className.contains("fallback-image") {
            return false
          }
        } else {
          return false
        }
      }

      current = node.parent()
    }

    return true
  }

  /// Strict removal visibility used during preprocessing/cleanup.
  /// Hidden/style-hidden nodes are removed; aria-hidden nodes are removed
  /// except media/math fallbacks that must survive for content parity.
  static func shouldRemoveAsHidden(_ element: Element) -> Bool {
    if element.hasAttr("hidden") || hasStyleHidden(element) {
      return true
    }

    if isAriaHidden(element) {
      return !shouldKeepAriaHiddenMedia(element)
    }

    return false
  }

  /// Stop at each hidden ancestor. Its descendants are already outside the
  /// article, and inspecting them can materialize large attribute values.
  static func removeHiddenElements(from root: Element) throws {
    var pending = [root]
    while let element = pending.popLast() {
      if shouldRemoveAsHidden(element) {
        try element.remove()
      } else {
        pending.append(contentsOf: element.children())
      }
    }
  }

  private static func isAriaHidden(_ element: Element) -> Bool {
    let ariaHidden = (try? element.attr("aria-hidden").lowercased()) ?? ""
    return ariaHidden == "true"
  }

  /// Keep aria-hidden media/math nodes that carry meaningful article content
  /// (for example Wikimedia math fallback images).
  private static func shouldKeepAriaHiddenMedia(_ element: Element) -> Bool {
    let tag = element.tagName().lowercased()
    if ["img", "picture", "source", "video", "audio"].contains(tag) {
      return true
    }

    let className = ((try? element.className()) ?? "").lowercased()
    if className.contains("mwe-math") {
      return true
    }

    return false
  }

  private static func hasStyleHidden(_ element: Element) -> Bool {
    guard element.hasAttr("style"), let style = try? element.attr("style") else { return false }
    let whitespace = CharacterSet(charactersIn: " \t\n\r\u{C}")
    for declaration in style.lowercased().split(separator: ";") {
      let pair = declaration.split(separator: ":", maxSplits: 1)
      guard pair.count == 2 else { continue }
      let property = pair[0].trimmingCharacters(in: whitespace)
      guard property == "display" || property == "visibility" else { continue }
      let parts = pair[1].split(separator: "!", maxSplits: 1, omittingEmptySubsequences: false)
      guard parts.count == 1 || parts[1].trimmingCharacters(in: whitespace) == "important" else { continue }
      let value = parts[0].trimmingCharacters(in: whitespace)
      if value == (property == "display" ? "none" : "hidden") {
        return true
      }
    }
    return false
  }
}
