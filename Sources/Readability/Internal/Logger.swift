// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: Apache-2.0

//
//  Logger.swift
//  ReaderKit
//
//  Created by Leonid Frolov on 06.12.2025.
//

import OSLog

extension Logger {
  /// Keep extraction and loading logs independent of the host app's bundle ID.
  package static let parser = Logger(subsystem: "io.binarydreams.ReaderKit", category: "parser")
}
