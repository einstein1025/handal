import SwiftUI

/// 달 고르기 시트: 연도·월 휠 + "이번 달" + "완료".
/// - "완료"를 눌러야 바뀐다 (아래로 밀어 닫으면 그대로).
/// - "이번 달"은 바로 이번 달로 이동하고 닫힌다. 캘린더는 `onCurrentMonth` 를 줘서 오늘까지 고른다.
/// - 시트 높이와 손잡이는 이 뷰가 스스로 정한다.
///
///     .sheet(isPresented: $showMonthPicker) {
///         MonthPickerSheet(month: $router.month, currentMonth: store.currentMonth)
///     }
struct MonthPickerSheet: View {
    @Binding private var month: MonthKey
    private let currentMonth: MonthKey
    private let isAwayFromToday: Bool
    private let onCurrentMonth: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var year: Int
    @State private var monthNumber: Int

    /// 휠(216pt 고정)을 뺀 나머지(제목 줄, 완료 버튼, 여백) 높이. 글자가 커지면 같이 커져서 버튼이 잘리지 않는다.
    @ScaledMetric(relativeTo: .headline) private var chromeHeight: CGFloat = 204
    private let wheelHeight: CGFloat = 216

    /// - Parameters:
    ///   - month: 고른 달이 들어갈 곳
    ///   - currentMonth: "이번 달" (기본: 기기 시각 기준)
    ///   - isAwayFromToday: 이번 달을 보고 있어도 오늘이 아닌 날을 골라 둔 상태인지. 그러면 "이번 달"이 계속 강조색이다
    ///   - onCurrentMonth: "이번 달"을 눌렀을 때 달만 바꾸는 대신 할 일 (nil 이면 달만 바꾼다)
    init(
        month: Binding<MonthKey>,
        currentMonth: MonthKey = MonthKey.current(),
        isAwayFromToday: Bool = false,
        onCurrentMonth: (() -> Void)? = nil
    ) {
        self._month = month
        self.currentMonth = currentMonth
        self.isAwayFromToday = isAwayFromToday
        self.onCurrentMonth = onCurrentMonth
        self._year = State(initialValue: month.wrappedValue.year)
        self._monthNumber = State(initialValue: month.wrappedValue.month)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 24)
                .padding(.top, 28)

            HStack(spacing: 0) {
                Picker("연도", selection: $year) {
                    ForEach(years, id: \.self) { value in
                        Text(verbatim: DateText.yearTitle(value)).tag(value)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .clipped()
                .contentShape(Rectangle())

                Picker("월", selection: $monthNumber) {
                    ForEach(1...12, id: \.self) { value in
                        Text(verbatim: "\(value)월").tag(value)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .clipped()
                .contentShape(Rectangle())
            }
            .frame(height: wheelHeight)
            .padding(.horizontal, 16)

            Button {
                month = MonthKey(year: year, month: monthNumber)
                dismiss()
            } label: {
                Text("완료")
            }
            .buttonStyle(FilledActionButtonStyle())
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(wheelHeight + chromeHeight)])
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("어느 달로 갈까요?")
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .shrinksOnlyIfNeeded(0.8)
            Spacer(minLength: 8)
            JumpToTodayButton("이번 달", isActive: !isShowingCurrentMonth || isAwayFromToday) {
                if let onCurrentMonth {
                    onCurrentMonth()
                } else {
                    month = currentMonth
                }
                dismiss()
            }
        }
    }

    private var isShowingCurrentMonth: Bool {
        year == currentMonth.year && monthNumber == currentMonth.month
    }

    /// 이번 해 앞뒤 10년 (지금 보고 있는 해가 범위 밖이면 그 해까지 넓힌다)
    private var years: [Int] {
        let base = currentMonth.year
        let lower = min(base - 10, month.year)
        let upper = max(base + 10, month.year)
        return Array(lower...upper)
    }
}
