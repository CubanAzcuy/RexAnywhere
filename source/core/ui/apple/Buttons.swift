import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// A symbol in a circle: back, more, send. It is the face only; give it a click or put it in a menu.
@Composable
public func RoundFace(
    _ systemName: String,
    label: String,
    background: Color,
    tint: Color,
    modifier: Modifier = .empty,
    size: CGFloat = 44,
    pointSize: CGFloat = 18
) {
    Box(
        modifier
            .size(size)
            .background(background, shape: .circle),
        contentAlignment: .center
    ) {
        Icon(
            systemName: systemName,
            contentDescription: label,
            pointSize: pointSize,
            weight: .semibold,
            tint: tint
        )
    }
}

@Composable
public func RoundButton(
    _ systemName: String,
    label: String,
    background: Color,
    tint: Color,
    modifier: Modifier = .empty,
    size: CGFloat = 44,
    pointSize: CGFloat = 18,
    onClick: @escaping () -> Void
) {
    Box(
        modifier
            .clip(.circle)
            .clickable(role: .button, onClick)
    ) {
        RoundFace(
            systemName,
            label: label,
            background: background,
            tint: tint,
            size: size,
            pointSize: pointSize
        )
    }
}
