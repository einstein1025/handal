import Foundation
import UIKit
import UserNotifications

/// 예약할 알림 한 건 (순수 계산 결과)
struct PlannedNotification: Hashable, Sendable {
    /// "handal." 으로 시작
    var identifier: String
    var title: String
    var body: String
    var fireDate: Date
    var threadIdentifier: String
    /// 알림을 누르면 열 딥링크
    var url: String?
}

/// 어떤 알림을 언제 보낼지 계산한다 (UserNotifications 없이 테스트할 수 있다).
/// - 일정 알림: 앞으로 90일 안의 회차 (`EventAlert.fireDate`) (`settings.sendsEventAlerts` 일 때만)
/// - 고정 지출·수입 알림: `remindDayBefore` 규칙의 예정일 전날 오후 8시 ("내일 넷플릭스 17,000원이 나가요")
///   (`settings.sendsRecurringReminders` 일 때만)
/// - 설정 탭 > 알림의 "알림 받기"를 끄면 아무것도 예약하지 않는다.
/// - 빠른 순으로 최대 60개
enum NotificationPlanner {
    static let identifierPrefix = "handal."
    static let maxPending = 60
    static let horizonDays = 90
    static let reminderHour = 20

    static func plan(data: AppData, now: Date, calendar: Calendar = .app) -> [PlannedNotification] {
        let todayKey = DayKey(date: now, calendar: calendar)
        let horizon = todayKey.adding(days: horizonDays, calendar: calendar).date(calendar: calendar)
        var plans: [PlannedNotification] = []

        // 일정 알림
        var alertByEvent: [UUID: EventAlert] = [:]
        var alertEvents: [CalendarEvent] = []
        // 일정 알림을 꺼 두었으면 일정마다 정해 둔 알림도 예약하지 않는다 (설정은 그대로 남는다)
        let alertCandidates = data.settings.sendsEventAlerts ? data.events : []
        for event in alertCandidates where event.alert != .none {
            alertByEvent[event.id] = event.alert
            alertEvents.append(event)
        }
        if !alertEvents.isEmpty {
            let from = todayKey.date(calendar: calendar)
            // 하루 전 알림을 위해 하루 더 본다
            let to = todayKey.adding(days: horizonDays + 2, calendar: calendar).date(calendar: calendar)
            for occurrence in EventExpander.occurrences(events: alertEvents, from: from, to: to, calendar: calendar) {
                guard let alert = alertByEvent[occurrence.eventID],
                      let fireDate = alert.fireDate(forOccurrenceStart: occurrence.start, isAllDay: occurrence.isAllDay, calendar: calendar),
                      fireDate > now,
                      fireDate <= horizon else { continue }
                let startDay = DayKey(date: occurrence.start, calendar: calendar)
                let stamp = Int(occurrence.start.timeIntervalSince1970)
                plans.append(PlannedNotification(
                    identifier: "\(identifierPrefix)event.\(occurrence.eventID.uuidString).\(stamp)",
                    title: occurrence.title.isEmpty ? "일정" : occurrence.title,
                    body: eventBody(for: occurrence, fireDate: fireDate, calendar: calendar),
                    fireDate: fireDate,
                    threadIdentifier: "\(identifierPrefix)events",
                    url: HandalDeepLink.day(startDay).urlString
                ))
            }
        }

        // 반복 내역 알림 (예정일 전날 오후 8시)
        if data.settings.sendsRecurringReminders {
            // 이미 기록된 회차 (규칙|달 → 내역)
            var recorded: [String: TransactionRecord] = [:]
            for tx in data.transactions {
                if let ruleID = tx.recurringRuleID, let month = tx.recurringMonth {
                    recorded["\(ruleID.uuidString)|\(month.description)"] = tx
                }
            }
            var categoryNames: [UUID: String] = [:]
            for category in data.categories {
                categoryNames[category.id] = category.name
            }
            for rule in data.recurringRules where rule.isActive && rule.remindDayBefore {
                for offset in 0...3 {
                    let month = todayKey.monthKey.adding(months: offset)
                    guard RecurringEngine.isScheduled(rule, in: month) else { continue }
                    let dueDay: DayKey
                    let amount: Won
                    if let record = recorded["\(rule.id.uuidString)|\(month.description)"] {
                        // 이미 기록된 회차는 날짜가 오늘 뒤인 내역만 그 날짜 전날 알린다
                        // (예: 25일 월급을 미리 적고 '고정 수입으로 등록'을 켠 달)
                        let recordDay = DayKey(date: record.date, calendar: calendar)
                        guard recordDay > todayKey else { continue }
                        dueDay = recordDay
                        amount = record.amount
                    } else {
                        dueDay = RecurringEngine.dueDay(for: rule, in: month, calendar: calendar)
                        amount = rule.amount
                    }
                    let reminderDay = dueDay.adding(days: -1, calendar: calendar)
                    let fireDate = CalendarMath.date(on: reminderDay, hour: reminderHour, calendar: calendar)
                    guard fireDate > now, fireDate <= horizon else { continue }
                    var name = rule.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    if name.isEmpty {
                        name = rule.categoryID.flatMap { categoryNames[$0] } ?? rule.kind.displayName
                    }
                    let amountText = wonText(amount)
                    let title: String
                    let body: String
                    switch rule.kind {
                    case .expense:
                        title = "내일 결제 예정이에요"
                        body = "내일 \(name) \(amountText)이 나가요"
                    case .income:
                        title = "내일 입금 예정이에요"
                        body = "내일 \(name) \(amountText)이 들어와요"
                    }
                    plans.append(PlannedNotification(
                        identifier: "\(identifierPrefix)recurring.\(rule.id.uuidString).\(month.description)",
                        title: title,
                        body: body,
                        fireDate: fireDate,
                        threadIdentifier: "\(identifierPrefix)recurring",
                        url: HandalDeepLink.ledger(month).urlString
                    ))
                }
            }
        }

        plans.sort { lhs, rhs in
            if lhs.fireDate != rhs.fireDate { return lhs.fireDate < rhs.fireDate }
            return lhs.identifier < rhs.identifier
        }
        return Array(plans.prefix(maxPending))
    }

    /// 이미 걸려 있는 알림과 견주어 지울 것과 새로 걸 것만 고른다. 같은 것은 그대로 둔다.
    /// (지출을 하나 적을 때마다 60개를 다시 걸면, 단축어로 적을 때 답이 몇 초씩 늦는다.)
    static func changes(
        pending: [PlannedNotification],
        plans: [PlannedNotification]
    ) -> (removed: [String], added: [PlannedNotification]) {
        let wanted = Set(plans.map(\.identifier))
        let kept = Set(pending)
        return (
            removed: pending.map(\.identifier).filter { !wanted.contains($0) },
            added: plans.filter { !kept.contains($0) }
        )
    }

    // MARK: - 문구

    /// "오늘 오후 2:00 · 강남역", "내일 하루 종일"
    static func eventBody(for occurrence: EventOccurrence, fireDate: Date, calendar: Calendar = .app) -> String {
        let startDay = DayKey(date: occurrence.start, calendar: calendar)
        let fireDay = DayKey(date: fireDate, calendar: calendar)
        let dayWord: String
        switch fireDay.days(to: startDay, calendar: calendar) {
        case 0: dayWord = "오늘"
        case 1: dayWord = "내일"
        default: dayWord = "\(startDay.month)월 \(startDay.day)일"
        }
        var text: String
        if occurrence.isAllDay {
            text = "\(dayWord) 하루 종일"
        } else {
            text = "\(dayWord) \(timeText(occurrence.start, calendar: calendar))"
        }
        let location = occurrence.location.trimmingCharacters(in: .whitespacesAndNewlines)
        if !location.isEmpty {
            text += " · \(location)"
        }
        return text
    }

    /// "오후 2:00"
    static func timeText(_ date: Date, calendar: Calendar = .app) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        let period = hour < 12 ? "오전" : "오후"
        var displayHour = hour % 12
        if displayHour == 0 {
            displayHour = 12
        }
        let minuteText = minute < 10 ? "0\(minute)" : "\(minute)"
        return "\(period) \(displayHour):\(minuteText)"
    }

    /// "17,000원"
    static func wonText(_ amount: Won) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "ko_KR")
        let number = formatter.string(from: NSNumber(value: amount)) ?? "\(amount)"
        return number + "원"
    }
}

/// 로컬 알림 예약. 데이터가 바뀌면 AppStore 가 (디바운스해서) `reschedule` 을 부른다.
/// 권한은 알림이 필요한 순간에만 요청하며, 기다리지 않는다 (모두 비동기).
@MainActor
final class NotificationService {
    static let shared = NotificationService()

    /// 앱 시작 시 `UNUserNotificationCenter.current().delegate = NotificationService.shared.delegate` 로 설정한다.
    let delegate = HandalNotificationDelegate.shared

    private var runningJob: Task<Void, Never>?
    private var queuedJob: (data: AppData, now: Date)?

    private var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    /// 현재 권한 상태
    func authorizationStatus() async -> UNAuthorizationStatus {
        let settings = await center.notificationSettings()
        return settings.authorizationStatus
    }

    /// 알림을 보낼 수 있는 상태인지
    func isAuthorized() async -> Bool {
        let status = await authorizationStatus()
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    /// 권한을 요청한다. 허용되면 true.
    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    /// 우리 알림을 데이터에 맞춘다 (최대 60개, 빠른 순). 바뀐 것만 지우고 새로 건다.
    /// 예약할 알림이 있는데 아직 권한을 묻지 않았다면 이때 묻는다.
    /// 이미 진행 중이면 끝난 뒤 최신 데이터로 한 번 더 하고, 그것까지 끝나야 돌아온다.
    func reschedule(using data: AppData, now: Date = Date()) async {
        queuedJob = (data, now)
        if runningJob == nil {
            runningJob = Task {
                while let job = self.queuedJob {
                    self.queuedJob = nil
                    await self.perform(data: job.data, now: job.now)
                }
                self.runningJob = nil
            }
        }
        if let runningJob { await runningJob.value }
    }

    /// 우리가 예약한 알림을 모두 지운다.
    func removeAllScheduled() async {
        await removeOurPendingRequests()
    }

    // MARK: - Private

    private func perform(data: AppData, now: Date) async {
        let calendar = Calendar.app
        // 걸어 둔 알림은 초까지만 남으므로 초 아래를 버리고 견준다
        let plans = NotificationPlanner.plan(data: data, now: now).map { plan in
            var plan = plan
            plan.fireDate = Date(timeIntervalSinceReferenceDate: plan.fireDate.timeIntervalSinceReferenceDate.rounded(.down))
            return plan
        }
        let pending = await ourPendingRequests().map { Self.plan(from: $0, calendar: calendar) }
        let changes = NotificationPlanner.changes(pending: pending, plans: plans)
        if !changes.removed.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: changes.removed)
        }
        guard !changes.added.isEmpty else { return }

        var status = await authorizationStatus()
        if status == .notDetermined {
            // 단축어 때문에 화면 없이 켜져 있을 때는 묻지 않는다. 앱을 열면 다시 와서 묻는다
            guard UIApplication.shared.applicationState != .background else { return }
            let granted = await requestAuthorization()
            status = granted ? .authorized : .denied
        }
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        for plan in changes.added {
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.sound = .default
            content.threadIdentifier = plan.threadIdentifier
            if let url = plan.url {
                content.userInfo = ["url": url]
            }
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: plan.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            // 같은 이름으로 걸려 있던 것은 새것으로 바뀐다
            let request = UNNotificationRequest(identifier: plan.identifier, content: content, trigger: trigger)
            do {
                try await center.add(request)
            } catch {
                continue
            }
        }
    }

    private func ourPendingRequests() async -> [UNNotificationRequest] {
        let pending = await center.pendingNotificationRequests()
        return pending.filter { $0.identifier.hasPrefix(NotificationPlanner.identifierPrefix) }
    }

    private func removeOurPendingRequests() async {
        let identifiers = await ourPendingRequests().map { $0.identifier }
        if !identifiers.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: identifiers)
        }
    }

    /// 걸려 있는 알림을 계산 결과와 견줄 수 있는 모양으로. 언제인지 알 수 없으면 아주 옛날로 두어 다시 걸리게 한다
    private static func plan(from request: UNNotificationRequest, calendar: Calendar) -> PlannedNotification {
        let components = (request.trigger as? UNCalendarNotificationTrigger)?.dateComponents
        return PlannedNotification(
            identifier: request.identifier,
            title: request.content.title,
            body: request.content.body,
            fireDate: components.flatMap { calendar.date(from: $0) } ?? .distantPast,
            threadIdentifier: request.content.threadIdentifier,
            url: request.content.userInfo["url"] as? String
        )
    }
}

/// 앱이 켜져 있을 때도 배너를 보여주고, 알림을 누르면 해당 화면 딥링크를 연다.
final class HandalNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = HandalNotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let urlString = response.notification.request.content.userInfo["url"] as? String
        completionHandler()
        guard let urlString, let url = URL(string: urlString) else { return }
        // 앱 자신의 URL 을 열면 SwiftUI onOpenURL → AppRouter.handle(url:) 로 전달된다.
        Task { @MainActor in
            _ = await UIApplication.shared.open(url, options: [:])
        }
    }
}
