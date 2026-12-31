import SwiftUI

/// 다른 단추와 나란히 놓는 작은 스위치 (34×20). 켜면 앱의 노란색이다.
/// 아이폰 기본 스위치는 단추들 옆에 놓으면 혼자 크다 (사용자가 만든 그림, 2026-12-31). 눌리는 높이는 44.
///
///     Toggle("일정명 표시", isOn: $showsNames)
///         .toggleStyle(SmallSwitchStyle())
struct SmallSwitchStyle: ToggleStyle {
    private let trackSize = CGSize(width: 34, height: 20)
    private let knobSize: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(Motion.settle) {
                configuration.isOn.toggle()
            }
        } label: {
            HStack(spacing: 7) {
                configuration.label
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                track(isOn: configuration.isOn)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: configuration.isOn)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) {
                configuration.label
            }
            .toggleStyle(.switch)
        }
    }

    private func track(isOn: Bool) -> some View {
        Capsule()
            .fill(isOn ? Theme.accent : Theme.track)
            .frame(width: trackSize.width, height: trackSize.height)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle()
                    .fill(Color.white)
                    .frame(width: knobSize, height: knobSize)
                    .shadow(color: Color.black.opacity(0.14), radius: 1.5, x: 0, y: 1)
                    .padding(.horizontal, 2)
            }
    }
}
