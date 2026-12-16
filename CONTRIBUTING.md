# Contributing

ReaderKit uses Swift tools 6.4 and the Swift 6 language mode.
CI installs checksum-verified builds of SwiftFormat, SwiftLint and actionlint.
The quality gate uses the tools on your PATH. It checks their results without
requiring specific versions. Use Xcode 27 or later with the iOS and macOS SDKs.
Release tags must still identify the checked-out commit and use `MAJOR.MINOR.PATCH`.
Update `CITATION.cff` when publishing a release.

## Dependency checks

The package accepts minor and patch updates within each dependency's major version.
The checked-in lockfiles keep local development and CI builds reproducible.
When updating packages, use the same pins for the library and the sample clients.
Refresh both lockfiles together and run the consumer and lower-bound checks.

```bash
swift package update
cp Package.resolved CompileFixtures/Consumer/Package.resolved
./scripts/verify-consumers.sh
./scripts/test-minimum-dependencies.sh
```

The last command builds and tests a temporary copy in Release mode. It reads
the direct dependency lower bounds from `Package.swift` and leaves the working
copy and both lockfiles untouched.

## Development

1. Make a focused change in the applicable target.
2. Add Swift Testing coverage in the matching test target.
3. Use small, synthetic HTML fixtures when possible.
4. Run the focused tests, then run the full package suite.
5. Build the demo when the change affects `ReaderView` or RichText presentation.

```bash
swift build -Xswiftc -warnings-as-errors
swift test -Xswiftc -warnings-as-errors
xcodebuild \
  -project Examples/ReaderKitDemo/ReaderKitDemo.xcodeproj \
  -scheme ReaderKitDemo \
  -destination 'generic/platform=macOS' \
  CODE_SIGNING_ALLOWED=NO \
  build
```

Do not commit captured web pages without clear redistribution rights.
Remove credentials, cookies, identifiers, and personal data from every fixture.

Update public documentation when a change affects behavior or API.
Update notices and provenance when a change incorporates third-party work.

## Licensing Contributions

By submitting a contribution, you license each changed file under the license
assigned to its destination path in the
[license section of the README](README.md#license-and-attribution).
This path assignment applies only to material that you have the right to license.

Do not submit third-party material unless you have the right to redistribute it.
Preserve all required copyright, license, attribution, and modification notices.

Use conventional commit messages.
Follow the [Code of Conduct](CODE_OF_CONDUCT.md).
Report vulnerabilities through [SECURITY.md](SECURITY.md), not through a public issue.
