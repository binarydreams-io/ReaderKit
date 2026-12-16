// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: Apache-2.0

//
//  String+HTML.swift
//  ReaderKit
//
//  Created by Leonid Frolov on 30.11.2025.
//

import Foundation
import SwiftSoup

extension String {
  /// The parsed body's text, including text in elements hidden by CSS or attributes.
  /// This helper does not run article extraction or evaluate layout.
  /// - Throws: A SwiftSoup parsing error if the HTML cannot be parsed.
  public func htmlText() throws -> String {
    let document = try SwiftSoup.parse(self)
    return try document.body()?.text() ?? ""
  }

  /// Resolvable image source URLs in document order. Relative sources
  /// require a base URL in the HTML. Images without a usable src are skipped.
  /// - Throws: A SwiftSoup parsing error if the HTML cannot be parsed.
  public func htmlImageURLs() throws -> [URL] {
    let document = try SwiftSoup.parse(self)
    let elements = try document.select("img").array()

    return elements.compactMap { element in
      guard let urlString = try? element.absUrl("src"), !urlString.isEmpty else {
        return nil
      }
      return URL(string: urlString)
    }
  }
}
