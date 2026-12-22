import SwiftUI

extension View {
    /// 한 줄 글자를 제 크기로 보여 주고, 정말 자리가 모자랄 때만 줄인다.
    ///
    /// `minimumScaleFactor` 만 쓰면 옆에 다른 글자가 있는 줄에서 자리가 넉넉해도 작게 그려질 때가 있다.
    /// 그래서 제 크기로 들어가는지 먼저 보고, 안 들어갈 때만 줄어드는 쪽을 고른다.
    /// 옆 글자와 자리를 나누는 줄에서는 `.layoutPriority(1)` 을 함께 붙인다.
    ///
    ///     Text("247,918원 / 1,000,000원")
    ///         .font(.subheadline.weight(.semibold))
    ///         .shrinksOnlyIfNeeded(0.7)
    ///         .layoutPriority(1)
    func shrinksOnlyIfNeeded(_ minimumScale: CGFloat = 0.7) -> some View {
        ViewThatFits(in: .horizontal) {
            self.lineLimit(1)
            self.lineLimit(1).minimumScaleFactor(minimumScale)
        }
    }
}
