import Foundation

// What the app's wiring asks of the computer it runs on. The native render has these in each platform's `Navigation.swift`.

/// The platform a Rex server is told this client runs on.
#if os(macOS)
let rexPlatformName = "macos"
#elseif os(Windows)
let rexPlatformName = "windows"
#else
let rexPlatformName = "linux"
#endif

/// Started from a terminal of Rex, the app finds that server in `REX_SERVER`, which Rex sets in each of its terminals.
func rexServerOfThisComputer() -> String? { ProcessInfo.processInfo.environment["REX_SERVER"].flatMap { $0.isEmpty ? nil : $0 } }

/// The Rex terminal this command runs in, from `REX_BLOCK`; nil outside Rex.
func rexTerminalOfThisCommand() -> String? { ProcessInfo.processInfo.environment["REX_BLOCK"].flatMap { $0.isEmpty ? nil : $0 } }
