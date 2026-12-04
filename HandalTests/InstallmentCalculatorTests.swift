import XCTest
@testable import Handal

final class InstallmentCalculatorTests: XCTestCase {
    func testSplitAddsRemainderToFirstRound() {
        XCTAssertEqual(InstallmentCalculator.split(359_000, into: 3), [119_668, 119_666, 119_666])
        XCTAssertEqual(InstallmentCalculator.split(300_000, into: 3), [100_000, 100_000, 100_000])
        XCTAssertEqual(InstallmentCalculator.split(10, into: 4), [4, 2, 2, 2])
        XCTAssertEqual(InstallmentCalculator.split(1_290_000, into: 6).reduce(0, +), 1_290_000)
    }

    func testSplitWithLessThanTwoReturnsTotal() {
        XCTAssertEqual(InstallmentCalculator.split(50_000, into: 1), [50_000])
        XCTAssertEqual(InstallmentCalculator.split(50_000, into: 0), [50_000])
        XCTAssertEqual(InstallmentCalculator.split(50_000, into: -3), [50_000])
    }

    func testScheduleClampsDayToMonthEnd() {
        let tx = TestFactory.expense(359_000, on: TestDates.date(2026, 1, 31, 15), title: "에어팟", installment: Installment(months: 3))
        let schedule = InstallmentCalculator.schedule(for: tx, calendar: .app)

        XCTAssertEqual(schedule.count, 3)
        XCTAssertEqual(schedule.map(\.round), [1, 2, 3])
        XCTAssertEqual(schedule.map(\.day), [
            TestDates.day(2026, 1, 31),
            TestDates.day(2026, 2, 28),
            TestDates.day(2026, 3, 31),
        ])
        XCTAssertEqual(schedule.map(\.month), [
            TestDates.month(2026, 1),
            TestDates.month(2026, 2),
            TestDates.month(2026, 3),
        ])
        XCTAssertEqual(schedule.map(\.amount), [119_668, 119_666, 119_666])
        XCTAssertTrue(schedule.allSatisfy { $0.totalRounds == 3 && !$0.isPayoff && $0.fee == 0 })
        XCTAssertEqual(schedule.reduce(0) { $0 + $1.amount }, 359_000)
        XCTAssertEqual(schedule[1].id, "i-\(tx.id.uuidString)-2")
    }

    func testScheduleFromNovember30ClampsOnlyFebruary() {
        // 11/30 구매: 12/30, 1/30 그대로, 2월은 말일(2/28), 3월은 다시 30일
        let tx = TestFactory.expense(359_000, on: TestDates.date(2026, 11, 30, 13), title: "에어팟", installment: Installment(months: 5))
        let schedule = InstallmentCalculator.schedule(for: tx)
        XCTAssertEqual(schedule.map(\.day), [
            TestDates.day(2026, 11, 30),
            TestDates.day(2026, 12, 30),
            TestDates.day(2027, 1, 30),
            TestDates.day(2027, 2, 28),
            TestDates.day(2027, 3, 30),
        ])
        XCTAssertEqual(schedule.map(\.amount), [71_800, 71_800, 71_800, 71_800, 71_800])

        let threeMonths = TestFactory.expense(359_000, on: TestDates.date(2026, 11, 30, 13), installment: Installment(months: 3))
        let short = InstallmentCalculator.schedule(for: threeMonths)
        XCTAssertEqual(short.map(\.amount), [119_668, 119_666, 119_666])
        XCTAssertEqual(short.map(\.month), [TestDates.month(2026, 11), TestDates.month(2026, 12), TestDates.month(2027, 1)])
        XCTAssertEqual(InstallmentCalculator.endMonth(for: threeMonths), TestDates.month(2027, 1))
    }

    func testScheduleKeepsPurchaseTime() {
        let tx = TestFactory.expense(200_000, on: TestDates.date(2026, 5, 10, 18, 30), installment: Installment(months: 2))
        let schedule = InstallmentCalculator.schedule(for: tx)
        XCTAssertEqual(schedule.count, 2)
        let parts = Calendar.app.dateComponents([.hour, .minute], from: schedule[1].date)
        XCTAssertEqual(parts.hour, 18)
        XCTAssertEqual(parts.minute, 30)
        XCTAssertEqual(schedule[1].day, TestDates.day(2026, 6, 10))
    }

    func testFeeIsSplitAndAddedPerRound() {
        var installment = Installment(months: 3)
        installment.isInterestFree = false
        installment.totalFee = 10_000
        let tx = TestFactory.expense(300_000, on: TestDates.date(2026, 3, 10), installment: installment)
        let schedule = InstallmentCalculator.schedule(for: tx)

        XCTAssertEqual(schedule.map(\.principal), [100_000, 100_000, 100_000])
        XCTAssertEqual(schedule.map(\.fee), [3_334, 3_333, 3_333])
        XCTAssertEqual(schedule.map(\.amount), [103_334, 103_333, 103_333])
        XCTAssertEqual(InstallmentCalculator.totalAmount(for: tx), 310_000)
    }

    func testInterestFreeIgnoresFee() {
        var installment = Installment(months: 2)
        installment.isInterestFree = true
        installment.totalFee = 9_999
        let tx = TestFactory.expense(100_000, on: TestDates.date(2026, 3, 10), installment: installment)
        XCTAssertEqual(InstallmentCalculator.schedule(for: tx).map(\.fee), [0, 0])
        XCTAssertEqual(InstallmentCalculator.totalAmount(for: tx), 100_000)
    }

    func testPayoffMonthAbsorbsRemainingRounds() {
        var installment = Installment(months: 6)
        installment.paidOffMonth = TestDates.month(2026, 3)
        let tx = TestFactory.expense(600_000, on: TestDates.date(2026, 1, 10), installment: installment)
        let schedule = InstallmentCalculator.schedule(for: tx)

        XCTAssertEqual(schedule.count, 3)
        XCTAssertEqual(schedule.map(\.amount), [100_000, 100_000, 400_000])
        XCTAssertEqual(schedule.last?.isPayoff, true)
        XCTAssertEqual(schedule.last?.month, TestDates.month(2026, 3))
        XCTAssertEqual(InstallmentCalculator.endMonth(for: tx), TestDates.month(2026, 3))
        XCTAssertEqual(InstallmentCalculator.remainingAmount(for: tx, after: TestDates.month(2026, 2)), 400_000)
        XCTAssertEqual(InstallmentCalculator.remainingAmount(for: tx, after: TestDates.month(2026, 3)), 0)
        XCTAssertNil(InstallmentCalculator.portion(for: tx, in: TestDates.month(2026, 4)))
        XCTAssertEqual(schedule.reduce(0) { $0 + $1.amount }, 600_000)

        let summary = InstallmentCalculator.summary(for: tx, in: TestDates.month(2026, 3))
        XCTAssertEqual(summary?.isPaidOff, true)
        XCTAssertEqual(summary?.isLastRound, true)
        XCTAssertEqual(summary?.monthAmount, 400_000)
    }

    func testPayoffWithFeeIncludesRemainingFee() {
        var installment = Installment(months: 4)
        installment.isInterestFree = false
        installment.totalFee = 8_000
        installment.paidOffMonth = TestDates.month(2026, 2)
        let tx = TestFactory.expense(400_000, on: TestDates.date(2026, 1, 5), installment: installment)
        let schedule = InstallmentCalculator.schedule(for: tx)

        XCTAssertEqual(schedule.count, 2)
        XCTAssertEqual(schedule[1].principal, 300_000)
        XCTAssertEqual(schedule[1].fee, 6_000)
        XCTAssertEqual(schedule.reduce(0) { $0 + $1.amount }, 408_000)
    }

    func testPayoffBeforePurchaseMonthPaysAllInFirstRound() {
        var installment = Installment(months: 3)
        installment.paidOffMonth = TestDates.month(2025, 12)
        let tx = TestFactory.expense(300_000, on: TestDates.date(2026, 1, 5), installment: installment)
        let schedule = InstallmentCalculator.schedule(for: tx)
        XCTAssertEqual(schedule.count, 1)
        XCTAssertEqual(schedule.first?.amount, 300_000)
        XCTAssertEqual(schedule.first?.isPayoff, true)
    }

    func testPayoffAfterLastRoundHasNoEffect() {
        var installment = Installment(months: 2)
        installment.paidOffMonth = TestDates.month(2027, 1)
        let tx = TestFactory.expense(200_000, on: TestDates.date(2026, 1, 5), installment: installment)
        let schedule = InstallmentCalculator.schedule(for: tx)
        XCTAssertEqual(schedule.count, 2)
        XCTAssertFalse(schedule.contains { $0.isPayoff })
        // 효과 없는 상환 달은 "중도 상환함"으로 보지 않는다
        XCTAssertEqual(InstallmentCalculator.summary(for: tx, in: TestDates.month(2026, 2))?.isPaidOff, false)
    }

    func testNonInstallmentHasNoSchedule() {
        let plain = TestFactory.expense(10_000, on: TestDates.date(2026, 1, 5))
        XCTAssertTrue(InstallmentCalculator.schedule(for: plain).isEmpty)

        let oneMonth = TestFactory.expense(10_000, on: TestDates.date(2026, 1, 5), installment: Installment(months: 1))
        XCTAssertFalse(oneMonth.isInstallment)
        XCTAssertTrue(InstallmentCalculator.schedule(for: oneMonth).isEmpty)

        var income = TestFactory.income(10_000, on: TestDates.date(2026, 1, 5))
        income.installment = Installment(months: 3)
        XCTAssertTrue(InstallmentCalculator.schedule(for: income).isEmpty)
        XCTAssertNil(InstallmentCalculator.endMonth(for: income))
    }

    func testPortionPaidAndRemainingForMonth() {
        let tx = TestFactory.expense(1_290_000, on: TestDates.date(2026, 9, 20, 14), title: "노트북", installment: Installment(months: 6))
        let december = TestDates.month(2026, 12)

        let portion = InstallmentCalculator.portion(for: tx, in: december)
        XCTAssertEqual(portion?.round, 4)
        XCTAssertEqual(portion?.amount, 215_000)
        XCTAssertEqual(portion?.day, TestDates.day(2026, 12, 20))
        XCTAssertNil(InstallmentCalculator.portion(for: tx, in: TestDates.month(2026, 8)))
        XCTAssertNil(InstallmentCalculator.portion(for: tx, in: TestDates.month(2027, 3)))

        XCTAssertEqual(InstallmentCalculator.paidAmount(for: tx, through: december), 860_000)
        XCTAssertEqual(InstallmentCalculator.remainingAmount(for: tx, after: december), 430_000)
        XCTAssertEqual(InstallmentCalculator.remainingRounds(for: tx, after: december), 2)
        XCTAssertEqual(InstallmentCalculator.endMonth(for: tx), TestDates.month(2027, 2))

        let summary = InstallmentCalculator.summary(for: tx, in: december)
        XCTAssertEqual(summary?.round, 4)
        XCTAssertEqual(summary?.totalRounds, 6)
        XCTAssertEqual(summary?.remainingAmount, 430_000)
        XCTAssertEqual(summary?.remainingRounds, 2)
        XCTAssertEqual(summary?.endMonth, TestDates.month(2027, 2))
        XCTAssertEqual(summary?.title, "노트북")
        XCTAssertEqual(summary?.isLastRound, false)

        let last = InstallmentCalculator.summary(for: tx, in: TestDates.month(2027, 2))
        XCTAssertEqual(last?.isLastRound, true)
        XCTAssertEqual(last?.progress, 1)
    }

    func testSummariesListOnlyActiveInstallments() {
        let active = TestFactory.expense(300_000, on: TestDates.date(2026, 11, 1), installment: Installment(months: 3))
        let finished = TestFactory.expense(200_000, on: TestDates.date(2026, 1, 1), installment: Installment(months: 2))
        let plain = TestFactory.expense(5_000, on: TestDates.date(2026, 12, 1))
        let summaries = InstallmentCalculator.summaries(transactions: [active, finished, plain], in: TestDates.month(2026, 12))
        XCTAssertEqual(summaries.map(\.transactionID), [active.id])
    }
}
