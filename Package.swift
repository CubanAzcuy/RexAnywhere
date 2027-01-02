// swift-tools-version:6.0
import Foundation
import PackageDescription

// A Swift Multiplatform app. source/ is the app: every module is a folder, and what only one platform needs is in the module's folder
// android, apple, linux or windows (material: both Android and Linux). platform/ has each platform's own project and start.
//
// A build is a render on a platform. The render is what draws the screens: `native` (the UI library; a module's folder `ui`), `terminal`
// (text in a terminal; a module's folder `terminal`), later `web`; `none` for the tests of the logic. Renders never borrow each other's
// screens. The platform is where it runs. COMPOSE_PLATFORM says both, as it always did: android, apple and linux are that platform drawn
// natively, `none` is the logic alone, and `terminal` is the terminal render on the platform this computer is.
let platform = Context.environment["COMPOSE_PLATFORM"] ?? {
    #if os(Linux)
    "linux"
    #else
    "apple"
    #endif
}()
let isTestingLogic = platform == "none"           // COMPOSE_PLATFORM=none swift test: everything but the screens, on this computer itself
let isTerminal = platform == "terminal"           // COMPOSE_PLATFORM=terminal: the command `rexanywhere`
/// Without the screens that the UI library draws.
let hasNoNativeScreens = isTestingLogic || isTerminal
/// The platform whose folders are compiled. The tests of the logic and the terminal run on this computer, so they take its own.
let folders: String = {
    guard hasNoNativeScreens else { return platform }
    #if os(Linux)
    return "linux"
    #elseif os(Windows)
    return "windows"
    #else
    return "apple"
    #endif
}()
// The libraries come from GitHub; Package.resolved keeps which version, `swift package update` brings the newest. To work on them too, put their
// repos side by side and set SWIFT_MULTIPLATFORM_LOCAL to that folder.
func library(_ repo: String) -> Package.Dependency {
    Context.environment["SWIFT_MULTIPLATFORM_LOCAL"].map { .package(path: "\($0)/\(repo)") } ?? .package(url: "https://github.com/CubanAzcuy/\(repo).git", branch: "main")
}
/// Those of `names` that are in `path`: SwiftPM refuses to leave out what is not there.
func existing(_ names: [String], in path: String) -> [String] {
    names.filter { FileManager.default.fileExists(atPath: Context.packageDirectory + "/" + path + "/" + $0) }
}
func module(_ name: String, _ path: String, _ dependencies: [Target.Dependency] = [], di: Bool = true, linker: [LinkerSetting] = []) -> Target {
    // The other platforms' folders, also inside a render's folder; and the folders of the renders this build is not.
    // Android and Linux share the screens made of Material, in the folders named material.
    let others = (["android", "apple", "linux", "windows"].filter { $0 != folders } + (folders == "apple" ? ["material"] : [])).flatMap { [$0, "ui/\($0)", "terminal/\($0)"] }
    let otherRenders = (hasNoNativeScreens ? ["ui"] : []) + (isTerminal ? [] : ["terminal"])
    return .target(name: name, dependencies: dependencies, path: path,
                   exclude: existing(others + otherRenders, in: path),
                   linkerSettings: linker, plugins: di ? [.plugin(name: "SafeDIGenerator", package: "SafeDI")] : [])
}
/// A feature is two modules. `api` is the key that opens it, for other features; `impl` is its presenter, state and events, and its screens:
/// in the folder `ui` for the native render, in the folder `terminal` for the terminal. Only the app depends on an `impl`.
func feature(_ name: String, _ path: String, api: [Target.Dependency] = [], impl: [Target.Dependency] = []) -> [Target] {
    [module("Feature\(name)Api", "\(path)/api", [navigation] + api, di: false),
     module("Feature\(name)Impl", "\(path)/impl", [.init(stringLiteral: "Feature\(name)Api"), "CorePresenter", "CoreNavigation", "DataRexApi", "DataServersApi", runtime, safeDI]
        + impl + renderDependencies)]
}

let ui = Target.Dependency.product(name: "SwiftMultiplatform", package: "swift-multiplatform")
let terminal = Target.Dependency.product(name: "SwiftMultiplatformTerminal", package: "swift-multiplatform-terminal")
// The design libraries, each a product of its own. Cupertino draws the Apple screens; Material 3 those of Android and Linux.
let material3 = Target.Dependency.product(name: "SwiftMultiplatformMaterial3", package: "swift-multiplatform", condition: .when(platforms: [.android, .linux]))
let cupertino = Target.Dependency.product(name: "SwiftMultiplatformCupertino", package: "swift-multiplatform",
                                          condition: .when(platforms: [.iOS, .tvOS, .macOS, .macCatalyst]))
// The app asks Material 3 for the window's size class, which it has on Apple platforms too.
let material3Adaptive = Target.Dependency.product(name: "SwiftMultiplatformMaterial3", package: "swift-multiplatform")
/// What a feature's screens are drawn with, by render.
let renderDependencies: [Target.Dependency] = isTerminal ? ["CoreTerminalUI", "CoreUI", terminal] : isTestingLogic ? [] : ["CoreUI", ui, cupertino, material3]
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

// The terminal render's own modules: its shared controls, what it asks of the computer (per platform in impl), the saved servers
// in a file of its own folder, and a server that is only looked at. The app in `source/app/terminal` is wiring only; what the native render needs of `source/app` is left out.
let terminalModules: [Target] = !isTerminal ? [] : [
    module("CoreTerminalUI", "source/core/terminalui", ["CorePresenter", "DataRexApi", "CoreUI", runtime, terminal], di: false),
    module("CoreHostApi", "source/core/host/api", di: false),
    module("CoreHostImpl", "source/core/host/impl", ["CoreHostApi"], di: false),
    module("DataServersFile", "source/data/servers/file", ["DataServersApi", runtime], di: false),
    module("DataRexReadOnly", "source/data/rex/readonly", ["DataRexApi"], di: false),
]
/// Files and folders of `source/app` that are the native render's: its root, and each platform's (and Material's) navigation and notifications.
let nativeOnlyInApp = ["App.swift", "android", "apple", "linux", "material"]

let features = ["Servers", "Sessions", "Pane", "NewTerminal"]
let everything: [Target.Dependency] = ["CoreNavigation", "CorePresenter", "CoreWebSocket", "CoreRex", "CorePrompts", "DataRexApi", "DataRexImpl", "DataServersApi", "DataServersImpl", "DataAlerts"]
    + features.flatMap { [.init(stringLiteral: "Feature\($0)Api"), .init(stringLiteral: "Feature\($0)Impl")] }
let terminalApp = Target.target(
    name: "SharedApp",
    dependencies: everything.filter { dependency in
        // The desktop app's settings file and its notifications are not the terminal's.
        if case .byNameItem(let name, _) = dependency { return name != "DataServersImpl" && name != "DataAlerts" }
        return true
    } + ["CoreUI", "CoreTerminalUI", "CoreHostApi", "CoreHostImpl", "DataServersFile", "DataRexReadOnly", runtime, safeDI, navigation, terminal],
    path: "source/app", exclude: existing(nativeOnlyInApp, in: "source/app"),
    plugins: [.plugin(name: "SafeDIGenerator", package: "SafeDI")])

let package = Package(
    name: "RexAnywhere",
    platforms: [.iOS(.v17), .tvOS(.v17), .macOS(.v14)],
    products: [.library(name: "SharedApp", targets: ["SharedApp"])],        // for the Xcode project in platform/ios
    dependencies: [library("swift-multiplatform"), library("swift-multiplatform-navigation"), library("swift-multiplatform-storage"),
                   library("swift-multiplatform-platform"),
                   .package(url: "https://github.com/dfed/SafeDI.git", from: "2.4.6")]
        + (isTerminal ? [library("swift-multiplatform-terminal")] : []),
    targets: [
        module("CoreNavigation", "source/core/navigation", [navigation], di: false),
        module("CorePresenter", "source/core/presenter", ["CoreNavigation", navigation, runtime, safeDI]),
        // The Rex protocol, with nothing of the app in it: a WebSocket of our own, then the control connection over it.
        module("CoreWebSocket", "source/core/websocket", zlib + (folders == "android" ? [platformBridge] : []), di: false, linker: webSocketLibraries),       // Java's TLS
        module("CoreRex", "source/core/rex", ["CoreWebSocket"], di: false),
        module("CorePrompts", "source/core/prompts", di: false),
        // For the tests of the logic only the plain files of its folder, without the screens' library.
        hasNoNativeScreens ? .target(name: "CoreUI", dependencies: ["DataRexApi"], path: "source/core/ui", exclude: ["android", "apple", "linux", "material"])
                       : module("CoreUI", "source/core/ui", ["CorePresenter", "DataRexApi", ui, cupertino, material3, runtime]),
        module("DataRexApi", "source/data/rex/api", ["CoreRex"], di: false),
        module("DataRexImpl", "source/data/rex/impl", ["DataRexApi", "CoreRex", "CoreWebSocket", runtime, safeDI]),
        module("DataServersApi", "source/data/servers/api", di: false),
        module("DataServersImpl", "source/data/servers/impl", ["DataServersApi", storage, runtime, safeDI]),        // the passwords: its platform folders hold the keystore of each
        // Which terminals to tell the person about; the platform's part of it is in source/app.
        module("DataAlerts", "source/data/alerts", ["DataRexApi", "DataServersApi", "CoreUI", runtime, safeDI]),
    ] + feature("Servers", "source/feature/servers", impl: ["FeatureSessionsApi"])
      + feature("Sessions", "source/feature/sessions", impl: ["FeaturePaneApi", "FeatureNewTerminalApi", "FeatureServersApi"])
      + feature("Pane", "source/feature/pane", api: ["DataRexApi"], impl: ["CorePrompts"] + (isTestingLogic ? ["CoreUI"] : isTerminal ? [] : [platformBridge]))
      + feature("NewTerminal", "source/feature/newterminal", impl: ["FeaturePaneApi"]) + terminalModules + [
        // swift-multiplatform module: new ones come above this line
        isTerminal ? terminalApp : module("SharedApp", "source/app", everything + ["CoreUI", ui, cupertino, material3Adaptive, runtime, safeDI, navigation, navigationUI, platformBridge]),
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
case "terminal":
    // `rexanywhere`: the app in a terminal, with its own tests. The tests of the logic are run with COMPOSE_PLATFORM=none.
    package.products = [.executable(name: "rexanywhere", targets: ["rexanywhere"])]
    package.targets.removeAll { $0.name == "LogicTests" }
    package.targets.append(.executableTarget(name: "rexanywhere", dependencies: ["SharedApp"], path: "platform/terminal",
                                             exclude: existing(["README.md", "build.sh"], in: "platform/terminal")))
    package.targets.append(.testTarget(name: "TerminalTests", dependencies: ["SharedApp", "CoreTerminalUI", "CoreHostApi", "CoreHostImpl", "DataServersFile", "DataRexReadOnly",
                                                                              "CoreNavigation", "CorePresenter", "CorePrompts", "DataRexApi", "DataServersApi",
                                                                              runtime, navigation, terminal, safeDI]
                                                               + features.flatMap { [.init(stringLiteral: "Feature\($0)Api"), .init(stringLiteral: "Feature\($0)Impl")] },
                                           path: "tests/terminal"))
default: break
}
