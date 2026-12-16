// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import Foundation
import RichText

let blocks = try RichText(html: "<p>A native article block.</p>").blocks()

let url = URL(string: "https://example.com/image.jpg")!
let photo = ArticleImage(url: url, altText: "Photo", linkURL: url.deletingLastPathComponent())
let table = ArticleTable(cellBlocks: [[blocks, [.image(photo)]]], hasHeaderRow: false)
precondition(table.cellBlocks[0][1] == [.image(photo)])
precondition(String(table.rows[0][1].characters) == "Photo")

print("RichText consumer: \(blocks.count) block")
