import SwiftUI

/// 잠금 화면에 빠른 입력 넣는 방법 (설정 → 도움말, 사용자 요청 2026-12-28).
/// 맨 위 그림으로 어디에 놓이는지 먼저 보여 주고, 그 아래에 순서대로 적는다.
/// 앱을 열지 않고 적는 방법(아이폰의 단축어 버튼에 "바로 적기")을 먼저, 앱의 빠른 입력 창을 여는 위젯을 다음에 둔다.
/// 맨 아래 버튼과 제어 센터 버튼은 iOS 18부터라서 그 전 아이폰에는 위젯 방법만 보인다.
struct LockScreenGuideView: View {
    var body: some View {
        List {
            Group {
                pictureSection
                if hasControls {
                    buttonSection
                }
                widgetSection
                if hasControls {
                    controlCenterSection
                }
                troubleSection
            }
            .listRowBackground(Theme.card)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("잠금 화면에서 빠른 입력")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var hasControls: Bool {
        if #available(iOS 18.0, *) { return true }
        return false
    }

    // MARK: - Sections

    private var pictureSection: some View {
        Section {
            LockGuidePicture(showsButton: hasControls)
        }
    }

    private var widgetSection: some View {
        Section {
            LockGuideSteps([
                "화면을 켜고, 밀어 올리지 말고 **배경의 빈 곳**을 손가락으로 꾹 눌러요. 아래에 나온 **사용자화**를 누르고, 고르는 화면이 나오면 **잠금 화면**을 골라요.",
                "**위젯 추가** 칸을 눌러요. 시계 바로 아래나 화면 아래쪽에 있어요. 이미 위젯이 있으면 그 칸을 눌러요.",
                "목록에서 **한달**을 누르고, 옆으로 넘기면 나오는 **빠른 입력**을 눌러요. 자리가 없으면 다른 위젯을 하나 빼요.",
                "목록을 닫고 오른쪽 위 **완료**를 눌러요.",
            ])
        } header: {
            Text(hasControls ? "2. 위젯으로 빠른 입력 열기" : "위젯으로 빠른 입력 열기")
        } footer: {
            if !hasControls {
                Text("iOS 18부터는 화면 맨 아래의 손전등 자리와 제어 센터에도 넣을 수 있어요.")
            }
        }
    }

    private var buttonSection: some View {
        Section {
            LockGuideSteps([
                "화면을 켜고, 밀어 올리지 말고 **배경의 빈 곳**을 손가락으로 꾹 눌러요. 아래에 나온 **사용자화**를 누르고, 고르는 화면이 나오면 **잠금 화면**을 골라요.",
                "맨 아래 손전등이나 카메라의 \(Image(systemName: "minus.circle.fill")) 를 눌러 빼요.",
                "빈자리의 \(Image(systemName: "plus.circle")) 를 누르고, 목록에서 **단축어**나 **단축어 실행**을 눌러요.",
                "**선택**을 누르고, **한달**을 누른 다음 **바로 적기**를 눌러요.",
                "빈 곳을 눌러 작은 창을 닫고, 오른쪽 위 **완료**를 눌러요.",
            ])
        } header: {
            Text("1. 앱을 열지 않고 바로 적기")
        } footer: {
            Text("손전등처럼 지그시 누르면 글자 칸이 떠요. \"점심 12000 아빠\"처럼 적고 파란 버튼을 누르면 저장돼요.")
        }
    }

    private var controlCenterSection: some View {
        Section {
            LockGuideSteps([
                "화면 오른쪽 위 끝에서 아래로 쓸어내려 제어 센터를 열어요.",
                "왼쪽 위 \(Image(systemName: "plus")) 를 누르고, 맨 아래 **제어 항목 추가**를 눌러요.",
                "목록에서 **단축어**나 **단축어 실행**을 누르고, 위와 같이 **바로 적기**를 골라요. 빠른 입력 창을 여는 버튼을 넣으려면 **한달**의 **빠른 입력**을 눌러요.",
            ])
        } header: {
            Text("제어 센터에 넣기")
        }
    }

    private var troubleSection: some View {
        Section {
            LockGuideAnswer(
                question: "목록에 한달이 없어요",
                answer: "앱을 새로 설치한 뒤에는 한달을 한 번 열어 주세요. 바로 안 뜰 수도 있으니 잠시 뒤에 다시 보고, 그래도 없으면 아이폰을 껐다 켜 보세요. SideStore로 설치할 때 **Keep App Extensions**를 골라야 위젯과 버튼이 함께 들어와요. **바로 적기**는 iOS 18.2부터 나와요."
            )
            LockGuideAnswer(
                question: "적었는데 답이 안 떠요",
                answer: "글자 칸을 오래 열어 두면 아이폰이 적은 것을 넘겨주지 못할 때가 있어요. 한달을 열어 적혔는지 확인하고, 없으면 다시 적어 주세요. 금액을 묻던 중이었으면 한달을 열 때 아래에 **이어 적기**가 잠깐 떠요."
            )
            LockGuideAnswer(
                question: "잘못 적었어요",
                answer: "한달을 열어 캘린더나 가계부에서 그 내역을 누르면 고치거나 지울 수 있어요."
            )
        } header: {
            Text("잘 안 될 때")
        }
    }
}

// MARK: - Steps

/// 번호를 매긴 순서. 한 칸 안에 이어서 적는다 (줄마다 선을 긋지 않는다).
private struct LockGuideSteps: View {
    private let steps: [LocalizedStringKey]

    init(_ steps: [LocalizedStringKey]) {
        self.steps = steps
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(steps.indices, id: \.self) { index in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: String(index + 1))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.accentText)
                        .frame(width: 24, height: 24)
                        .background(Theme.accentSoft, in: Circle())
                    Text(steps[index])
                        .font(.callout)
                        .foregroundStyle(Theme.textPrimary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
    }
}

/// 자주 막히는 것: 질문과 답
private struct LockGuideAnswer: View {
    let question: LocalizedStringKey
    let answer: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(question)
                .font(.callout.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
            Text(answer)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(2)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Picture

/// 어디에 놓이는지: 작은 잠금 화면 그림과 설명
private struct LockGuidePicture: View {
    let showsButton: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 24))
        layout {
            LockGuidePhone(showsButton: showsButton)
            VStack(alignment: .leading, spacing: 20) {
                if showsButton {
                    place(1, title: "맨 아래 버튼", detail: "앱을 열지 않고 바로 적어요")
                }
                place(2, title: "위젯", detail: "누르면 빠른 입력 창이 열려요")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
    }

    private func place(_ number: Int, title: String, detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if showsButton {
                LockGuideNumber(number)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 그림과 설명을 이어 주는 번호
private struct LockGuideNumber: View {
    let number: Int

    init(_ number: Int) {
        self.number = number
    }

    var body: some View {
        Text(verbatim: String(number))
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Theme.background)
            .frame(width: 18, height: 18)
            .background(Theme.textPrimary, in: Circle())
    }
}

/// 잠금 화면 그림. 빠른 입력이 놓이는 자리만 노랗게 칠한다.
private struct LockGuidePhone: View {
    let showsButton: Bool

    private var frameShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: "9:41")
                .font(.system(size: 38, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            HStack(spacing: 8) {
                widget
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.elevated)
                    .frame(width: 56, height: 36)
            }
            .padding(.top, 8)
            Spacer(minLength: 0)
            HStack {
                if showsButton {
                    spot(1) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 14, weight: .semibold))
                            .offset(x: 0.5, y: -0.5)
                    }
                    .frame(width: 34, height: 34)
                } else {
                    greyButton("flashlight.off.fill")
                }
                Spacer(minLength: 0)
                greyButton("camera.fill")
            }
        }
        .padding(.top, 24)
        .padding([.horizontal, .bottom], 14)
        .frame(width: 136, height: 236)
        .background(Theme.background, in: frameShape)
        .overlay {
            frameShape.strokeBorder(Theme.textPrimary.opacity(0.75), lineWidth: 2.5)
        }
        .accessibilityHidden(true)
    }

    private var widget: some View {
        spot(2) {
            VStack(spacing: 0) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 13, weight: .semibold))
                    .offset(x: 0.5)
                Text(verbatim: "입력")
                    .font(.system(size: 8, weight: .semibold))
            }
        }
        .frame(width: 36, height: 36)
    }

    private func spot<Content: View>(_ number: Int, @ViewBuilder content: () -> Content) -> some View {
        content()
            .foregroundStyle(Theme.textOnAccent)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.accent, in: Circle())
            .overlay(alignment: .topTrailing) {
                if showsButton {
                    LockGuideNumber(number)
                        .scaleEffect(0.85)
                        .offset(x: 8, y: -8)
                }
            }
    }

    private func greyButton(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.textSecondary)
            .frame(width: 34, height: 34)
            .background(Theme.elevated, in: Circle())
    }
}

#Preview {
    NavigationStack {
        LockScreenGuideView()
    }
}
