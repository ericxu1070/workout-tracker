// swift-tools-version: 5.9

// Replaces flutter_litert's own manifest: Xcode takes a project's local package
// over a plugin's with the same folder name. It is that manifest without LiteRt
// and LiteRtMetalAccelerator, 19 MB that only the CompiledModel API uses.

import Foundation
import PackageDescription

if !FileManager.default.fileExists(atPath: Context.packageDirectory + "/Sources/flutter_litert") {
    fatalError("flutter_litert is no longer 4.3.0. In flutter/ios, rename flutter_litert-4.3.0 (also in Sources and Runner.xcodeproj) to the new version and copy its Package.swift without LiteRt and LiteRtMetalAccelerator.")
}

let package = Package(
    name: "flutter_litert",
    platforms: [
        .iOS("15.0")
    ],
    products: [
        .library(name: "flutter-litert", type: .dynamic, targets: ["flutter_litert"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../Flutter/ephemeral/Packages/.packages/FlutterFramework")
    ],
    targets: [
        .binaryTarget(
            name: "TensorFlowLiteC",
            url: "https://github.com/google-ai-edge/flutter_litert/releases/download/tflite-ios-v2.21.0-xnn1/TensorFlowLiteC-spm.xcframework.zip",
            checksum: "f3165e8f5c4a44fce74ed9ea33db0ced1394b4034d12cb06ac7f0ae0e4c0bdba"
        ),
        .binaryTarget(
            name: "TensorFlowLiteCMetal",
            url: "https://github.com/google-ai-edge/flutter_litert/releases/download/tflite-ios-v2.21.0-xnn1/TensorFlowLiteCMetal-spm.xcframework.zip",
            checksum: "b0bfbdcfa8be4951d375dae6bfc614f80e5000758f48ff3d977dd640a862d02b"
        ),
        .binaryTarget(
            name: "TensorFlowLiteCCoreML",
            url: "https://github.com/google-ai-edge/flutter_litert/releases/download/coreml-ios-v1.2.0/TensorFlowLiteCCoreML-spm.xcframework.zip",
            checksum: "a16b908a36ad17cb520b6a79a8f81aa45b57e8c2abf970746686d3458b41aedd"
        ),
        .target(
            name: "flutter_litert",
            dependencies: [
                .target(name: "TensorFlowLiteC"),
                .target(name: "TensorFlowLiteCMetal"),
                .target(name: "TensorFlowLiteCCoreML"),
                .target(name: "flutter_litert_delegate_symbols"),
                .target(name: "flutter_litert_custom_ops"),
                .target(name: "flutter_litert_gpu_shim"),
                .target(name: "flutter_litert_npu_shim"),
                .product(name: "FlutterFramework", package: "FlutterFramework"),
            ],
            path: "Sources/flutter_litert",
            resources: [
                .process("PrivacyInfo.xcprivacy"),
            ],
            linkerSettings: [
                .linkedFramework("Metal", .when(platforms: [.iOS])),
                .linkedFramework("CoreML", .when(platforms: [.iOS])),
                .linkedFramework("Accelerate", .when(platforms: [.iOS])),
                .linkedLibrary("c++"),
            ]
        ),
        .target(
            name: "flutter_litert_delegate_symbols",
            dependencies: [
                .target(name: "TensorFlowLiteC"),
                .target(name: "TensorFlowLiteCMetal"),
                .target(name: "TensorFlowLiteCCoreML"),
            ],
            path: "Sources/flutter_litert_delegate_symbols",
            publicHeadersPath: "include"
        ),
        .target(
            name: "flutter_litert_custom_ops",
            dependencies: [
                .target(name: "TensorFlowLiteC"),
            ],
            path: "Sources/flutter_litert_custom_ops",
            publicHeadersPath: "include"
        ),
        .target(
            name: "flutter_litert_gpu_shim",
            path: "Sources/flutter_litert_gpu_shim",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedFramework("CoreFoundation", .when(platforms: [.iOS])),
            ]
        ),
        .target(
            name: "flutter_litert_npu_shim",
            path: "Sources/flutter_litert_npu_shim",
            publicHeadersPath: "include"
        )
    ]
)
