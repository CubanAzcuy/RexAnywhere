import Foundation

let rexPlatformName = "linux"

/// Started from a terminal of Rex, the app finds that server in `REX_SERVER`, which Rex sets in each of its terminals.
func rexServerOfThisComputer() -> String? { ProcessInfo.processInfo.environment["REX_SERVER"] }
