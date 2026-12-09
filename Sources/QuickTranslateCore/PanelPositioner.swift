import CoreGraphics
import Foundation

/// Computes a screen-clamped origin for the floating translation panel near the cursor.
public enum PanelPositioner {
    public static func computeOrigin(
        mouseLocation: CGPoint,
        panelSize: CGSize,
        visibleFrame: CGRect,
        margin: CGFloat = 12,
        cursorOffset: CGFloat = 14
    ) -> CGPoint {
        // AppKit coordinates have origin at bottom-left.
        // Prefer placing the panel to the right and slightly below the cursor.
        var x = mouseLocation.x + cursorOffset
        var y = mouseLocation.y - panelSize.height - cursorOffset

        // If there is not enough space below, flip above the cursor.
        if y < visibleFrame.minY + margin {
            y = mouseLocation.y + cursorOffset
        }

        // Clamp horizontally and vertically inside the screen's visible frame.
        let minX = visibleFrame.minX + margin
        let maxX = max(minX, visibleFrame.maxX - panelSize.width - margin)
        x = min(max(x, minX), maxX)

        let minY = visibleFrame.minY + margin
        let maxY = max(minY, visibleFrame.maxY - panelSize.height - margin)
        y = min(max(y, minY), maxY)

        return CGPoint(x: x, y: y)
    }
}
