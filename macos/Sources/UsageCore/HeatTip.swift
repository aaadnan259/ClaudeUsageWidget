import Foundation

/// Where the heatmap tooltip sits, as in `draw_cell_tip` (rust/src/ui/card_extra.rs):
/// right of and above the pointer, kept inside the card. All in card coordinates.
public enum HeatTip {
    public static let height = 25.0

    public static func origin(cursorX: Double, cursorY: Double, width: Double,
                              cardWidth: Double, cardHeight: Double) -> (x: Double, y: Double) {
        let x = max(min(cursorX + 10, cardWidth - width - 6), 6)
        let y = min(max(cursorY - 30, 4), cardHeight - height - 4)
        return (x, y)
    }
}
