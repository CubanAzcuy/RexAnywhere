import SwiftMultiplatform
import Glibc
import SwiftMultiplatformFoundation

/// JetBrains Mono (OFL), as on Android, read from the files: `assets/fonts` of a packaged app, else Android's copy in this project, for a
/// run from its folder.
public let terminalFont = FontFamily(Font(file: fontFile("JetBrainsMono-Regular")), Font(file: fontFile("JetBrainsMono-Bold"), weight: .bold),
                                     Font(file: fontFile("JetBrainsMono-Italic"), style: .italic))

private func fontFile(_ name: String) -> SwiftMultiplatformFoundation.URL {
    let packaged = "\(ComposeLinux.assets)/fonts/\(name).ttf"
    let path = access(packaged, R_OK) == 0 ? packaged : "platform/android/app/src/main/assets/fonts/\(name).ttf"
    return SwiftMultiplatformFoundation.URL(fileURLWithPath: path)
}
