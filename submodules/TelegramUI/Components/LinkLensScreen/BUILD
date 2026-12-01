load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "LinkLensScreen",
    module_name = "LinkLensScreen",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/AsyncDisplayKit",
        "//submodules/Display",
        "//submodules/ComponentFlow",
        "//submodules/TelegramUI/Components/LottieComponent",
        "//submodules/AppBundle",
        "//submodules/TelegramPresentationData",
        "//submodules/LinkLens",
    ],
    visibility = [
        "//visibility:public",
    ],
)
