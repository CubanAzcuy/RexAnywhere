// swift-tools-version:6.0
import Foundation
import PackageDescription

// A Swift Multiplatform app. source/ is the app: every module is a folder, and what only one platform needs is in the module's folder
// android, apple or linux (material: both Android and Linux). platform/ has each platform's own project and start.
let platform = Context.environment["COMPOSE_PLATFORM"] ?? {
    #if os(Linux)
    "linux"
    #else
    "apple"
    #endif
}()
let isTestingLogic = platform == "none"           // COMPOSE_PLATFORM=none swift test: everything but the screens, on this computer itself
/// The platform whose folders are compiled. The tests of the logic run on this computer, so they take its own.
let folders: String = {
    guard isTestingLogic else { return platform }
    #if os(Linux)
    return "linux"
    #else
    return "apple"
    #endif
}()
// The libraries come from GitHub; Package.resolved keeps which version, `swift package update` brings the newest. To work on them too, put their
// repos side by side and set SWIFT_MULTIPLATFORM_LOCAL to that folder.
func library(_ repo: String) -> Package.Dependency {
    Context.environment["SWIFT_MULTIPLATFORM_LOCAL"].map { .package(path: "\($0)/\(repo)") } ?? .package(url: "https://github.com/CubanAzcuy/\(repo).git", branch: "main")
}
func module(_ name: String, _ path: String, _ dependencies: [Target.Dependency] = [], di: Bool = true, linker: [LinkerSetting] = []) -> Target {
    // Android and Linux share the screens made of Material, in the folders named material.
    let others = (["android", "apple", "linux", "windows"].filter { $0 != folders } + (folders == "apple" ? ["material"] : [])).flatMap { [$0, "ui/\($0)"] }
    return .target(name: name, dependencies: dependencies, path: path,
                   exclude: (others + (isTestingLogic ? ["ui"] : [])).filter { FileManager.default.fileExists(atPath: "\(Context.packageDirectory)/\(path)/\($0)") },
                   linkerSettings: linker, plugins: di ? [.plugin(name: "SafeDIGenerator", package: "SafeDI")] : [])
}
/// A feature is two modules. `api` is the key that opens it, for other features; `impl` is its presenter, state and events, and its screen in
/// the folder ui. Only the app depends on an `impl`.
func feature(_ name: String, _ path: String, api: [Target.Dependency] = [], impl: [Target.Dependency] = []) -> [Target] {
    [module("Feature\(name)Api", "\(path)/api", [navigation] + api, di: false),
     module("Feature\(name)Impl", "\(path)/impl", [.init(stringLiteral: "Feature\(name)Api"), "CorePresenter", "CoreNavigation", "DataRexApi", "DataServersApi", runtime, safeDI]
        + impl + (isTestingLogic ? [] : ["CoreUI", ui]))]
}

let ui = Target.Dependency.product(name: "SwiftMultiplatform", package: "swift-multiplatform")
let runtime = Target.Dependency.product(name: "SwiftMultiplatformRuntime", package: "swift-multiplatform")
let headless = Target.Dependency.product(name: "SwiftMultiplatformMolecule", package: "swift-multiplatform")       // a presenter without a screen, for tests
let storage = Target.Dependency.product(name: "SwiftMultiplatformStorage", package: "swift-multiplatform-storage")
let safeDI = Target.Dependency.product(name: "SafeDI", package: "SafeDI")       // it checks the tree of dependencies and writes the code that makes it
let navigation = Target.Dependency.product(name: "SwiftMultiplatformNavigation", package: "swift-multiplatform-navigation")
let platformBridge = Target.Dependency.product(name: "SwiftMultiplatformPlatformBridge", package: "swift-multiplatform-platform")       // pickers
let navigationUI = Target.Dependency.product(name: "SwiftMultiplatformNavigationUI", package: "swift-multiplatform-navigation")

// zlib, for compressed WebSocket messages, is the system's own. Apple's SDK and Android's NDK have it as the Swift module `zlib`; Linux
// has the library but no module, so there a small one of ours names its header (the zlib development package).
let zlib: [Target.Dependency] = folders == "linux" ? ["CZlib", "COpenSSL"] : []        // and TLS, which there is OpenSSL's
let webSocketLibraries: [LinkerSetting] = [.linkedLibrary("z")] + (folders == "android" ? [.linkedLibrary("log")] : [])

let features = ["Servers", "Sessions", "Pane", "NewTerminal"]
let everything: [Target.Dependency] = ["CoreNavigation", "CorePresenter", "CoreWebSocket", "CoreRex", "CorePrompts", "DataRexApi", "DataRexImpl", "DataServersApi", "DataServersImpl", "DataAlerts"]
    + features.flatMap { [.init(stringLiteral: "Feature\($0)Api"), .init(stringLiteral: "Feature\($0)Impl")] }

let package = Package(
    name: "RexAnywhere",
    platforms: [.iOS(.v17), .tvOS(.v17), .macOS(.v14)],
    products: [.library(name: "SharedApp", targets: ["SharedApp"])],        // for the Xcode project in platform/ios
    dependencies: [library("swift-multiplatform"), library("swift-multiplatform-navigation"), library("swift-multiplatform-storage"),
                   library("swift-multiplatform-platform"),
                   .package(url: "https://github.com/dfed/SafeDI.git", from: "2.4.6")],
    targets: [
        module("CoreNavigation", "source/core/navigation", [navigation], di: false),
        module("CorePresenter", "source/core/presenter", ["CoreNavigation", navigation, runtime, safeDI]),
        // The Rex protocol, with nothing of the app in it: a WebSocket of our own, then the control connection over it.
        module("CoreWebSocket", "source/core/websocket", zlib + (folders == "android" ? [platformBridge] : []), di: false, linker: webSocketLibraries),       // Java's TLS
        module("CoreRex", "source/core/rex", ["CoreWebSocket"], di: false),
        module("CorePrompts", "source/core/prompts", di: false),
        // For the tests of the logic only the plain files of its folder, without the screens' library.
        isTestingLogic ? .target(name: "CoreUI", dependencies: ["DataRexApi"], path: "source/core/ui", exclude: ["android", "apple", "linux", "material"])
                       : module("CoreUI", "source/core/ui", ["CorePresenter", "DataRexApi", ui, runtime]),
        module("DataRexApi", "source/data/rex/api", ["CoreRex"], di: false),
        module("DataRexImpl", "source/data/rex/impl", ["DataRexApi", "CoreRex", "CoreWebSocket", runtime, safeDI]),
        module("DataServersApi", "source/data/servers/api", di: false),
        module("DataServersImpl", "source/data/servers/impl", ["DataServersApi", storage, runtime, safeDI]),        // the passwords: its platform folders hold the keystore of each
        // Which terminals to tell the person about; the platform's part of it is in source/app.
        module("DataAlerts", "source/data/alerts", ["DataRexApi", "DataServersApi", "CoreUI", runtime, safeDI]),
    ] + feature("Servers", "source/feature/servers", impl: ["FeatureSessionsApi"])
      + feature("Sessions", "source/feature/sessions", impl: ["FeaturePaneApi", "FeatureNewTerminalApi", "FeatureServersApi"])
      + feature("Pane", "source/feature/pane", api: ["DataRexApi"], impl: ["CorePrompts"] + (isTestingLogic ? ["CoreUI"] : [platformBridge]))
      + feature("NewTerminal", "source/feature/newterminal", impl: ["FeaturePaneApi"]) + [
        // swift-multiplatform module: new ones come above this line
        module("SharedApp", "source/app", everything + ["CoreUI", ui, runtime, safeDI, navigation, navigationUI, platformBridge]),
        .testTarget(name: "LogicTests", dependencies: everything + ["CoreUI", storage, runtime, headless, navigation], path: "tests/logic"),
    ],
    swiftLanguageModes: [.v5]
)

// The starts. On Apple platforms that is the Xcode project.
if folders == "linux" {
    package.targets.append(.systemLibrary(name: "CZlib", path: "source/core/czlib/linux"))
    package.targets.append(.systemLibrary(name: "COpenSSL", path: "source/core/copenssl/linux"))
}
switch platform {
case "none":
    package.products = []
    package.targets.removeAll { $0.name == "SharedApp" }
case "android":
    package.products = [.library(name: "RexAnywhere", type: .dynamic, targets: ["AndroidApp"])]
    package.targets.append(.target(name: "AndroidApp", dependencies: ["SharedApp", ui], path: "platform/android/swift"))
case "linux":
    package.products = [.executable(name: "RexAnywhere-linux", targets: ["LinuxApp"])]
    package.targets.append(.executableTarget(name: "LinuxApp", dependencies: ["SharedApp", ui], path: "platform/linux"))
default: break
}
