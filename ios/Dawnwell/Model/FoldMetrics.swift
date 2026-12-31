import CoreGraphics

/// Where the cards go on a foldable iPhone Duo. The width decides, not the phone model.
enum FoldMetrics {
    /// From this content width cards stand in two columns. Regular iPhones (up to 440 pt) and Duo's outer
    /// display (466 pt) stay below it; its inner display is 669 pt wide upright and 951 pt turned.
    static let twoColumns: CGFloat = 600
    static let columnGap: CGFloat = 20
    /// Screens that stay in one column don't grow wider than this.
    static let readable: CGFloat = 640

    static func isWide(_ width: CGFloat?) -> Bool {
        guard let width, width.isFinite else { return false }
        return width >= twoColumns
    }

    /// Equal columns, so the fold runs between them.
    static func columnWidth(_ width: CGFloat) -> CGFloat { max(0, (width - columnGap) / 2) }

    /// Height of parts one under another. An empty part leaves no gap.
    static func stackHeight(_ heights: [CGFloat], gap: CGFloat) -> CGFloat {
        let visible = heights.filter { $0 > 0 }
        return visible.reduce(0, +) + gap * CGFloat(max(0, visible.count - 1))
    }
}
