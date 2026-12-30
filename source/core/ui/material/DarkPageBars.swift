import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// For a page that is dark whatever the appearance: the system's clock and icons are light over it, and back to their own after the last such
/// page. They are counted, as one page can come before the other has gone.
@Composable
public func DarkPageBars() {
    let isDark = LocalColorScheme.current.isDark
    let view = LocalView.current
    DisposableEffect(isDark) {
        darkPages += 1
        view?.setDarkSystemBarIcons(false)
        return {
            darkPages -= 1
            if darkPages == 0 { view?.setDarkSystemBarIcons(!isDark) }
        }
    }
}

nonisolated(unsafe) private var darkPages = 0
