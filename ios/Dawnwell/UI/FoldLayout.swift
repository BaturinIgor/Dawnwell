import SwiftUI

/// Two groups of cards: one under the other, or side by side on a wide screen. A Layout and not an `if`,
/// so folding the phone doesn't recreate the cards or lose what was being typed.
struct FoldColumns: Layout {
    var gap: CGFloat = Metrics.gap

    private func heights(_ subviews: Subviews, _ width: CGFloat?) -> [CGFloat] {
        subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        if let width = proposal.width, FoldMetrics.isWide(width) {
            return CGSize(width: width, height: heights(subviews, FoldMetrics.columnWidth(width)).max() ?? 0)
        }
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        return CGSize(width: width, height: FoldMetrics.stackHeight(heights(subviews, width), gap: gap))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let wide = FoldMetrics.isWide(bounds.width)
        let width = wide ? FoldMetrics.columnWidth(bounds.width) : bounds.width
        var x = bounds.minX, y = bounds.minY
        for (subview, height) in zip(subviews, heights(subviews, width)) {
            subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: width, height: nil))
            if wide { x += width + FoldMetrics.columnGap } else if height > 0 { y += height + gap }
        }
    }
}

extension View {
    /// Keeps a one-column screen readable on a wide display and centers it. No change on a regular iPhone.
    func readableColumn() -> some View {
        frame(maxWidth: FoldMetrics.readable).frame(maxWidth: .infinity)
    }
}
