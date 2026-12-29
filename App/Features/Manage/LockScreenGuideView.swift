import SwiftUI

/// 잠금 화면에 빠른 입력 넣는 방법 (설정 → 도움말, 사용자 요청 2026-12-28).
/// 맨 위 그림으로 어디에 놓이는지 먼저 보여 주고, 그 아래에 아이폰 화면 사진으로 순서대로 보여 준다 (`LockGuideShots`).
/// 앱을 열지 않고 적는 두 자리(시계 아래의 단축어 위젯, 맨 아래 단축어 버튼)를 먼저, 일정·오리 위젯을 다음에 둔다.
/// 바로 적기는 iOS 18.2부터 목록에 나와서, 그 전 아이폰에는 앱을 여는 위젯 방법만 보인다.
struct LockScreenGuideView: View {
    var body: some View {
        List {
            Group {
                pictureSection
                if hasControls {
                    recordSection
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
        if #available(iOS 18.2, *) { return true }
        return false
    }

    // MARK: - Sections

    private var pictureSection: some View {
        Section {
            LockGuidePicture(showsButton: hasControls)
        }
    }

    private var recordSection: some View {
        Section {
            LockGuideShots(shots: LockGuideShot.record)
                .listRowInsets(EdgeInsets())
        } header: {
            Text("1. 시계 아래에서 바로 적기")
        } footer: {
            Text("사진에는 일정과 오리가 먼저 들어 있어요. 비어 있어도 똑같이 하면 돼요. 넣은 그림을 누르면 화면 위쪽에 글자 칸이 떠요. \"점심 12000 아빠\"처럼 적고 파란 버튼을 누르면 앱을 열지 않고 저장돼요. 화면이 잠겨 있으면 얼굴이나 지문을 먼저 확인할 수 있어요.")
        }
    }

    private var widgetSection: some View {
        Section {
            LockGuideShots(shots: hasControls ? LockGuideShot.widget : LockGuideShot.widgetWithQuickEntry)
                .listRowInsets(EdgeInsets())
        } header: {
            Text(hasControls ? "3. 일정 · 오리 위젯 넣기" : "일정 · 오리 · 기록 위젯 넣기")
        } footer: {
            if hasControls {
                Text("일정은 캘린더에 적은 대로 저절로 나와요. 위젯 줄이 꽉 찼으면 먼저 빼야 넣을 수 있어요. 한달의 빠른 입력 위젯(기록)은 누르면 앱이 열려요.")
            } else {
                Text("일정은 캘린더에 적은 대로 저절로 나와요. 기록을 누르면 빠른 입력 창이 열려요. 이미 위젯이 꽉 찼으면 먼저 빼야 넣을 수 있어요. iOS 18.2부터는 앱을 열지 않고 바로 적는 방법도 있어요.")
            }
        }
    }

    private var buttonSection: some View {
        Section {
            LockGuideShots(shots: LockGuideShot.button)
                .listRowInsets(EdgeInsets())
        } header: {
            Text("2. 맨 아래 버튼으로 바로 적기")
        } footer: {
            Text("넣은 버튼을 손전등처럼 지그시 누르면 똑같은 글자 칸이 떠요. 홈 버튼이 있는 아이폰(SE)에는 이 자리가 없으니 시계 아래나 제어 센터를 써 주세요.")
        }
    }

    private var controlCenterSection: some View {
        Section {
            LockGuideSteps([
                "화면 오른쪽 위 끝에서 아래로 쓸어내려 제어 센터를 열어요. 홈 버튼이 있으면 화면 맨 아래에서 위로 쓸어올려요.",
                "왼쪽 위 \(Image(systemName: "plus")) 를 누르고, 맨 아래 **제어 항목 추가**를 눌러요.",
                "목록에서 **단축어**나 **단축어 실행**을 누르고, 사진처럼 **바로 적기**를 골라요. 빠른 입력 창을 여는 버튼을 넣으려면 **한달**의 **빠른 입력**을 눌러요.",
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
                    LockGuideStepNumber(index + 1)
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
                    place(1, title: "시계 아래", detail: "일정, 오리와 나란히 놓고, 누르면 앱을 열지 않고 바로 적어요")
                    place(2, title: "맨 아래 버튼", detail: "지그시 누르면 똑같이 바로 적어요")
                } else {
                    place(1, title: "위젯 세 개", detail: "일정과 예산이 보이고, 기록을 누르면 빠른 입력 창이 열려요")
                }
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
            HStack(spacing: 5) {
                agenda
                duck
                record
            }
            .padding(.top, 10)
            Spacer(minLength: 0)
            HStack {
                if showsButton {
                    spot(2) {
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

    /// 일정 목록 자리
    private var agenda: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach([20, 28, 24] as [CGFloat], id: \.self) { width in
                Capsule()
                    .fill(Theme.textSecondary.opacity(0.55))
                    .frame(width: width, height: 3)
            }
        }
        .frame(width: 38, height: 30)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    /// 오리 자리: 예산 고리
    private var duck: some View {
        ZStack {
            Circle()
                .fill(Theme.elevated)
            Circle()
                .inset(by: 4)
                .trim(from: 0, to: 0.7)
                .stroke(Theme.textSecondary.opacity(0.7), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 30, height: 30)
    }

    private var record: some View {
        spot(1) {
            if showsButton {
                // 아이폰의 단축어 위젯. "+ 기록"은 앱을 여는 우리 위젯의 모양이라 여기에 그리면 헷갈린다
                Image(systemName: "square.stack.3d.up.fill")
                    .font(.system(size: 14, weight: .semibold))
            } else {
                VStack(spacing: 0) {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                    Text(verbatim: "기록")
                        .font(.system(size: 7, weight: .semibold))
                }
            }
        }
        .frame(width: 30, height: 30)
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
