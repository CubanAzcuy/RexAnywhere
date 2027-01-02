import CorePresenter
import SwiftMultiplatform
import SwiftMultiplatformMaterial3
import SwiftMultiplatformRuntime

/// Material 3, light or dark as the system says. Light has a soft grey behind white cards, dark has raised grey cards on near black.
@Composable
public func AppTheme(_ content: @escaping () -> Void) {
    let isDark = LocalColorScheme.current.isDark
    let view = LocalView.current
    DisposableEffect(isDark) {
        view?.setDarkSystemBarIcons(!isDark)
        return {}
    }
    MaterialTheme(colorScheme: isDark ? darkColors : lightColors, content: content)
}

public let darkColors = darkColorScheme(
    primary: Color(0xFFA8C8FF),
    onPrimary: Color(0xFF06305F),
    primaryContainer: Color(0xFF254776),
    onPrimaryContainer: Color(0xFFD6E3FF),
    secondaryContainer: Color(0xFF3D4758),
    onSecondaryContainer: Color(0xFFDAE2F9),
    background: Color(0xFF111318),
    onBackground: Color(0xFFE2E2E9),
    surface: Color(0xFF111318),
    onSurface: Color(0xFFE2E2E9),
    onSurfaceVariant: Color(0xFFC4C6D0),
    outline: Color(0xFF8E9099),
    outlineVariant: Color(0xFF3A3D45),
    surfaceContainer: Color(0xFF1E2025),
    surfaceContainerHigh: Color(0xFF282A2F),
    surfaceContainerHighest: Color(0xFF33353A),
    surfaceContainerLow: Color(0xFF1C1E23)
)

public let lightColors = lightColorScheme(
    primary: Color(0xFF2F5DA8),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFD6E3FF),
    onPrimaryContainer: Color(0xFF001B3D),
    secondaryContainer: Color(0xFFDAE2F9),
    onSecondaryContainer: Color(0xFF131C2B),
    background: Color(0xFFEFF0F6),
    onBackground: Color(0xFF1A1B20),
    surface: Color(0xFFEFF0F6),
    onSurface: Color(0xFF1A1B20),
    onSurfaceVariant: Color(0xFF44474F),
    outline: Color(0xFF74777F),
    outlineVariant: Color(0xFFD5D7E0),
    surfaceContainer: Color(0xFFFFFFFF),
    surfaceContainerHigh: Color(0xFFFFFFFF),
    surfaceContainerHighest: Color(0xFFE6E8EF),
    surfaceContainerLow: Color(0xFFFFFFFF)
)

/// A bar of the screen's own colour with a title, and a way back when there is one.
@Composable
public func AppTopBar(
    _ title: String,
    onBack: (() -> Void)? = nil,
    actions: @escaping () -> Void = {}
) {
    let background = MaterialThemeValues.colorScheme.background
    TopAppBar(
        title: { Text(title, size: 22, overflow: .ellipsis, maxLines: 1) },
        navigationIcon: {
            if let onBack {
                IconButton(onClick: onBack) {
                    Icon(imageVector: arrowBackIcon, contentDescription: "Back")
                }
            }
        },
        actions: actions,
        colors: TopAppBarDefaults.topAppBarColors(
            containerColor: background,
            scrolledContainerColor: background
        )
    )
}

/// A heading above a card.
@Composable
public func SectionHeading(_ text: String, _ modifier: Modifier = .empty) {
    Text(
        text,
        modifier: modifier,
        size: 13,
        fontWeight: .semibold,
        color: MaterialThemeValues.colorScheme.onSurfaceVariant
    )
}

/// Rows that belong together, on one rounded card.
@Composable
public func GroupCard(_ modifier: Modifier = .empty, content: @escaping () -> Void) {
    Surface(
        modifier.fillMaxWidth(),
        shape: .rounded(20),
        color: MaterialThemeValues.colorScheme.surfaceContainer
    ) {
        Column(Modifier.empty.fillMaxWidth()) { content() }
    }
}

/// The full-width button that does what the screen is for.
@Composable
public func WideButton(
    _ text: String,
    modifier: Modifier = .empty,
    enabled: Bool = true,
    onClick: @escaping () -> Void
) {
    Button(
        onClick: onClick,
        modifier: modifier
            .fillMaxWidth()
            .heightIn(min: 52),
        enabled: enabled,
        shape: .rounded(percent: 50)
    ) {
        Text(text, size: 16, fontWeight: .semibold)
    }
}
