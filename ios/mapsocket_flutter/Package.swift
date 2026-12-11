// swift-tools-version: 5.9

import Foundation
import PackageDescription

// The MapSocket iOS SDK. Set MAPSOCKET_IOS_PATH to a local checkout of mapsocket-ios to build against it instead of
// the tagged release (plugin development only).
let mapSocketIOS: Package.Dependency = {
    if let path = ProcessInfo.processInfo.environment["MAPSOCKET_IOS_PATH"], !path.isEmpty {
        return .package(path: path)
    }
    return .package(url: "https://github.com/mapsocket/mapsocket-ios.git", from: "0.1.1")
}()

let package = Package(
    name: "mapsocket_flutter",
    platforms: [
        .iOS("15.0")
    ],
    products: [
        .library(name: "mapsocket-flutter", targets: ["mapsocket_flutter"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        mapSocketIOS,
    ],
    targets: [
        .target(
            name: "mapsocket_flutter",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "MapSocket", package: "mapsocket-ios"),
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
