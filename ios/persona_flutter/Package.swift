// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "persona_flutter",
    platforms: [
        .iOS("15.0")
    ],
    products: [
        .library(name: "persona-flutter", targets: ["persona_flutter"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        .package(url: "https://github.com/persona-id/inquiry-ios-2.git", exact: "5.1.1")
    ],
    targets: [
        .target(
            name: "persona_flutter",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "PersonaInquirySDK2", package: "inquiry-ios-2")
            ]
        )
    ]
)
