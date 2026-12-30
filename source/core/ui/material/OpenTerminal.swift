import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The terminal shown beside the list, whose row is marked; nil in one column.
public let LocalOpenTerminalId = compositionLocalOf { String?.none }

/// Whether the page is one of two columns, which already stand below the system's status bar.
public let LocalInColumns = compositionLocalOf { false }
