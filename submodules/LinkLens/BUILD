load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library", "swift_test")

swift_library(
    name = "LinkLens",
    module_name = "LinkLens",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/UrlWhitelist",
    ],
    visibility = [
        "//visibility:public",
    ],
)

# Host (macOS) test: the module needs nothing but Foundation and UrlWhitelist.
# Run with `./build-input/bazel-9.2.0-darwin-arm64 test //submodules/LinkLens:LinkLensTests`.
swift_test(
    name = "LinkLensTests",
    srcs = [
        "Tests/LinkLensTests.swift",
    ],
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        ":LinkLens",
    ],
)
