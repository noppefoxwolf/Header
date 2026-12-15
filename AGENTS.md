# AGENTS.md

## Verifying the Package and Example with Xcode

`Header` and `Example.swiftpm` are iOS UIKit targets. `swift build` and `swift test` resolve for macOS and cannot build UIKit-based targets. Verify changes with `xcodebuild` using Xcode's iOS SDK.

### Running Tests

Run the following from the repository root (adjust the simulator name to an installed iOS Simulator):

```sh
xcodebuild \
  -scheme Header \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  test
```

### Building the Example App

Run the following from the repository root:

```sh
cd Example.swiftpm
xcodebuild \
  -scheme Example \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /tmp/header-example-derived \
  build
```

For dependency updates, run the same command and inspect `Package.resolved` as well.

On success, the output ends with `** BUILD SUCCEEDED **`. For simulator verification, replace `generic/platform=iOS` with an installed iOS Simulator destination.
