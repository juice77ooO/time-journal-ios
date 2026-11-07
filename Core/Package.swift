// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TimeJournalCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "TimeJournalCore", targets: ["TimeJournalCore"])],
    targets: [
        .target(name: "TimeJournalCore"),
        .testTarget(name: "TimeJournalCoreTests", dependencies: ["TimeJournalCore"])
    ]
)
