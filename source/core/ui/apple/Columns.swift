import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Where a screen stands: the only column (a phone, a narrow window), the narrow list, or the details beside it.
public enum AppColumn: Hashable { case only, list, detail }

public let LocalAppColumn = compositionLocalOf { AppColumn.only }

/// The terminal open beside the list, for the list to mark.
public let LocalOpenTerminalId = compositionLocalOf { String?.none }

/// Brings a hidden list back.
public struct ShowList {
    public var show: () -> Void

    public init(_ show: @escaping () -> Void) {
        self.show = show
    }
}

/// Set while the list is hidden.
public let LocalShowList = compositionLocalOf { ShowList?.none }

/// Hides the list, for the button that stands on it.
public let LocalHideList = compositionLocalOf { ShowList?.none }
