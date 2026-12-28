import SwiftUI

/// 화면 아래에 잠깐 떠오르는 알림 ("저장했어요", "삭제했어요 · 되돌리기").
/// 떠 있는 표면(iOS 26 Liquid Glass / 그 이전 머티리얼) 위에 아이콘 + 메시지 + "되돌리기".
///
/// - 메시지가 길면 두 줄까지 보이고, "되돌리기"는 항상 보인다(줄어들거나 잘리지 않는다).
/// - 가로 폭은 내용에 맞추고 최대 480pt (아이패드·가로 화면에서 너무 길어지지 않게).
/// - VoiceOver 를 켠 사용자에게는 메시지를 소리 내어 알려 준다 (토스트는 초점을 받지 않으므로).
///
///     .overlay(alignment: .bottom) {
///         if let toast = store.toast {
///             ToastView(message: toast.message, systemImage: toast.systemImage, onUndo: toast.undo)
///                 .padding(.bottom, 12)
///                 .transition(ToastView.transition)
///                 .id(toast.id)
///         }
///     }
///     .animation(Motion.bounce, value: store.toast)
struct ToastView: View {
    private let message: String
    private let systemImage: String?
    private let tint: Color?
    private let onUndo: (() -> Void)?
    private let undoTitle: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isIconShown = false

    /// - Parameters:
    ///   - message: 보여 줄 문장
    ///   - systemImage: 앞에 붙일 SF Symbol (선택)
    ///   - tint: 아이콘 색. 없으면 심볼 이름으로 고른다 (checkmark → 초록, exclamationmark → 주황, trash → 회색, 그 외 → 갈색)
    ///   - undoTitle: 버튼에 적는 말
    ///   - onUndo: 있으면 "되돌리기" 버튼을 보여 준다
    init(message: String, systemImage: String? = nil, tint: Color? = nil, undoTitle: String = "되돌리기", onUndo: (() -> Void)? = nil) {
        self.message = message
        self.systemImage = systemImage
        self.tint = tint
        self.undoTitle = undoTitle
        self.onUndo = onUndo
    }

    /// 아래에서 튕기듯 올라와 앉고, 사라질 때는 위로 살짝 떠오르며 옅어진다
    static var transition: AnyTransition {
        .asymmetric(
            insertion: .move(edge: .bottom).combined(with: .scale(scale: 0.92, anchor: .bottom)).combined(with: .opacity),
            removal: .offset(y: -16).combined(with: .scale(scale: 0.95)).combined(with: .opacity)
        )
    }

    /// 손가락으로 아래로 밀어서 닫을 때는 밀던 쪽으로 내려간다
    static var pushedDownTransition: AnyTransition {
        .move(edge: .bottom).combined(with: .opacity)
    }

    var body: some View {
        HStack(spacing: 10) {
            if let systemImage {
                Image(systemName: systemImage)
                    .symbolRenderingMode(.monochrome)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .scaleEffect(isIconShown || reduceMotion ? 1 : 0.4)
                    .accessibilityHidden(true)
            }
            Text(message)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            if let onUndo {
                Button(action: onUndo) {
                    Text(undoTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accentText)
                        .lineLimit(1)
                        .padding(.leading, 6)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SoftPressButtonStyle())
                .fixedSize()
                .layoutPriority(1)
                .accessibilityHint(undoTitle == "되돌리기" ? "방금 한 일을 취소해요" : "")
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, onUndo == nil ? 18 : 12)
        .padding(.vertical, onUndo == nil ? 14 : 2)
        .frame(minHeight: 48)
        .floatingSurface(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .frame(maxWidth: 480)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .onAppear {
            announce(message)
            // 알림이 자리를 잡을 즈음 아이콘이 톡 커진다. 저장한 창은 기다리지 않고 바로 닫는다
            withAnimation(Motion.bounce.delay(0.1)) {
                isIconShown = true
            }
        }
        .onChange(of: message) { _, newValue in
            announce(newValue)
        }
    }

    private func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }

    private var iconColor: Color {
        if let tint { return tint }
        guard let systemImage else { return Theme.accentText }
        if systemImage.hasPrefix("checkmark") { return Theme.success }
        if systemImage.contains("exclamationmark") { return Theme.warning }
        if systemImage.contains("trash") { return Theme.textSecondary }
        return Theme.accentText
    }
}
