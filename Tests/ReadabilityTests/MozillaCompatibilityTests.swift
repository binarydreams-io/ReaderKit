// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
@testable import Readability
import Testing

extension Tag {
  @Tag static var slow: Self
  @Tag static var compatibility: Self
}

/// Mozilla expectations live next to each input. A missing field is not
/// an expected value. Readerability classification is outside this API.
@Suite("Mozilla Compatibility Tests", .tags(.slow, .compatibility))
struct MozillaCompatibilityTests {
  @Test
  func `the complete fixture bundle is present`() {
    #expect(TestLoader.fixtures.count >= 54)
    #expect(Set(TestLoader.widgetCases).isSubset(of: TestLoader.fixtures))
  }

  @Test(arguments: TestLoader.fixtures.filter { !TestLoader.widgetCases.contains($0) })
  func `article structure and metadata match the Mozilla fixture`(fixture: String) throws {
    let input = try TestLoader.loadTestCase(named: fixture)
    let expected = input.expectedMetadata
    let base = input.sourceURL ?? URL(string: "http://fakehost/test/index.html")
    let result = try Readability(html: input.sourceHTML, baseURL: base, options: .init(classesToPreserve: ["caption"])).parse()

    let comparison = DOMComparator.compare(result.content, input.expectedHTML)
    #expect(comparison.isEqual, "\(fixture): \(comparison.diff)")
    #expect(result.title == (expected.title ?? ""))
    #expect(result.byline == expected.byline)
    #expect(result.dir == expected.dir)
    if let language = expected.lang {
      #expect(result.lang == language)
    }
    if fixture == "replace-brs" {
      // DOM textContent omits line breaks. ReaderKit preserves a word boundary
      // between the words on either side of the original <br>.
      #expect(result.excerpt == "Lorem ipsum dolor sit")
    } else if let excerpt = expected.excerpt {
      #expect(result.excerpt == excerpt)
    }
    #expect(result.siteName == expected.siteName)
    #expect(result.publishedTime == expected.publishedTime)
  }
}
