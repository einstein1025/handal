import SwiftUI

/// 따라 하는 순서 하나: 할 일과 아이폰 화면 사진. 누를 자리는 사진에 빨간 동그라미로 그려 두었다.
struct LockGuideShot: Identifiable {
    /// 사진 이름의 뒷부분 (`LockGuide26-minus` 의 minus)
    let id: String
    let title: String
    var detail: String? = nil
}

extension LockGuideShot {
    /// 아이폰 화면이 iOS 26에서 달라져서 사진을 따로 둔다
    private static var isNewLook: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    var imageName: String {
        (LockGuideShot.isNewLook ? "LockGuide26-" : "LockGuide18-") + id
    }

    /// 잠금 화면을 고치는 화면까지. 버튼을 넣을 때도 위젯을 넣을 때도 같다
    private static var opening: [LockGuideShot] {
        let lock = LockGuideShot(id: "lock", title: "배경 빈 곳을 꾹 눌러요", detail: "화면을 켜고, 밀어 올리지 말고 눌러요")
        // iOS 26은 고르는 화면 없이 바로 고치는 화면으로 간다
        if isNewLook {
            return [
                lock,
                LockGuideShot(id: "customize", title: "사용자화를 눌러요", detail: "고르는 화면이 나오면 잠금 화면을 눌러요"),
            ]
        }
        return [
            lock,
            LockGuideShot(id: "customize", title: "사용자화를 눌러요"),
            LockGuideShot(id: "which", title: "잠금 화면을 골라요", detail: "이 화면이 안 나오면 다음으로 넘어가요"),
        ]
    }

    /// 앱을 열지 않고 적는 맨 아래 버튼 넣기
    static var button: [LockGuideShot] {
        opening + [
            LockGuideShot(id: "minus", title: "손전등의 − 를 눌러요", detail: "카메라 자리에 넣어도 돼요"),
            LockGuideShot(id: "plus", title: "빈자리의 + 를 눌러요"),
            LockGuideShot(id: "list", title: isNewLook ? "단축어 실행을 눌러요" : "단축어를 눌러요"),
            LockGuideShot(id: "card", title: "선택을 눌러요"),
            LockGuideShot(id: "choose", title: "한달을 눌러요", detail: "안 보이면 아래로 내려요"),
            LockGuideShot(id: "pick", title: "바로 적기를 눌러요"),
            LockGuideShot(id: "done", title: "완료를 눌러요", detail: "빈 곳을 눌러 작은 창을 먼저 닫아요"),
        ]
    }

    /// 위젯 줄 열기. 비어 있으면 "위젯 추가"라고 적혀 있다
    private static func box(_ whenFilled: String) -> LockGuideShot {
        LockGuideShot(
            id: "box",
            title: "위젯 추가를 눌러요",
            detail: isNewLook ? "시계 바로 아래나 화면 아래쪽에 있어요. \(whenFilled)" : whenFilled
        )
    }

    /// iOS 26은 위젯 줄을 화면 아래쪽으로 옮기기도 한다
    private static var closing: String {
        isNewLook ? "작은 창을 X 로 먼저 닫아요. 위젯이 화면 아래쪽으로 내려가도 괜찮아요" : "작은 창을 X 로 먼저 닫아요"
    }

    /// 시계 아래에서 앱을 열지 않고 적기: 아이폰의 단축어 위젯에 "바로 적기"를 맞춘다 (사용자 요청 2026-12-29)
    static var record: [LockGuideShot] {
        opening + [
            box("위젯이 이미 있으면 그 줄을 누르고, 꽉 찼으면 − 를 눌러 하나를 빼요"),
            LockGuideShot(id: "shortcut", title: "단축어를 눌러요", detail: "목록이 안 보이면 X 를 누르고 위젯 줄을 다시 눌러요"),
            LockGuideShot(id: "run", title: "가운데 그림을 눌러요", detail: "누르면 위 빈칸에 바로 놓여요"),
            LockGuideShot(id: "placed", title: "방금 놓인 그림을 눌러요", detail: "무엇을 할지 고르는 목록이 떠요"),
            LockGuideShot(id: "ours", title: "한달을 눌러요", detail: "안 보이면 아래로 내려요"),
            LockGuideShot(id: "pick", title: "바로 적기를 눌러요"),
            LockGuideShot(id: "recorded", title: "완료를 눌러요", detail: closing),
        ]
    }

    /// 시계 아래에 일정·오리 위젯을 나란히 넣기. 남는 한 칸은 바로 적기 자리다
    static var widget: [LockGuideShot] {
        opening + [
            box("위젯이 이미 있으면 그 줄을 눌러요"),
            LockGuideShot(id: "widgets", title: "한달을 눌러요", detail: "안 보이면 아래로 내려요"),
            LockGuideShot(id: "agenda", title: "일정 목록을 눌러요", detail: "누르면 위 칸에 바로 놓여요"),
            LockGuideShot(id: "duck", title: "오리를 눌러요", detail: "옆으로 한 번 넘기면 나와요"),
            LockGuideShot(id: "recorded", title: "완료를 눌러요", detail: closing),
        ]
    }

    /// iOS 17: 바로 적기 대신 앱의 빠른 입력 창을 여는 기록 위젯까지 셋
    static var widgetWithQuickEntry: [LockGuideShot] {
        opening + [
            box("위젯이 이미 있으면 그 줄을 눌러요"),
            LockGuideShot(id: "widgets", title: "한달을 눌러요", detail: "안 보이면 아래로 내려요"),
            LockGuideShot(id: "agenda", title: "일정 목록을 눌러요", detail: "누르면 위 칸에 바로 놓여요"),
            LockGuideShot(id: "duck", title: "오리를 눌러요", detail: "옆으로 한 번 넘기면 나와요"),
            LockGuideShot(id: "quick", title: "기록을 눌러요", detail: "한 번 더 넘기면 나와요"),
            LockGuideShot(id: "saved", title: "완료를 눌러요", detail: closing),
        ]
    }
}

/// 사진을 옆으로 넘기며 1번부터 따라 한다 (사용자 요청 2026-12-28: 사진처럼 넣으면 따라 하기 쉽다).
struct LockGuideShots: View {
    let shots: [LockGuideShot]

    @ScaledMetric(relativeTo: .callout) private var scaledWidth: CGFloat = 200

    /// 글자를 크게 쓰면 설명이 들어가게 넓히되, 가장 좁은 화면(320)에서도 옆 사진이 조금 보이게 남긴다
    private var width: CGFloat { min(max(scaledWidth, 200), 232) }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 20) {
                ForEach(Array(shots.enumerated()), id: \.element.id) { index, shot in
                    page(index + 1, shot)
                }
            }
            // 설명 길이가 달라도 사진은 나란히 놓이게 높이를 맞춘다
            .fixedSize(horizontal: false, vertical: true)
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .scrollIndicators(.hidden)
        .padding(.vertical, 16)
    }

    private func page(_ number: Int, _ shot: LockGuideShot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                LockGuideStepNumber(number)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: shot.title)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    if let detail = shot.detail {
                        Text(verbatim: detail)
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            picture(shot)
        }
        .frame(width: width, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func picture(_ shot: LockGuideShot) -> some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.15, style: .continuous)
        return Image(shot.imageName)
            .resizable()
            .scaledToFit()
            .frame(width: width)
            // 위 설명이 늘어나면서 사진 높이를 빼앗지 않게 한다
            .fixedSize(horizontal: false, vertical: true)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(Theme.separator, lineWidth: 1)
            }
            .accessibilityHidden(true)
    }
}

/// 순서 번호: 옅은 노란 동그라미
struct LockGuideStepNumber: View {
    let number: Int

    init(_ number: Int) {
        self.number = number
    }

    var body: some View {
        Text(verbatim: String(number))
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Theme.accentText)
            .frame(width: 24, height: 24)
            .background(Theme.accentSoft, in: Circle())
    }
}
