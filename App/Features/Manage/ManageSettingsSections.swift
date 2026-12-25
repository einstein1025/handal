import SwiftUI
import UIKit
import UserNotifications

// MARK: - 알림

/// 설정 화면의 "알림" 구역.
/// - 알림 받기: 전체 스위치. 끄면 아래 알림이 모두 멈추고, 다시 켜면 각 설정대로 돌아온다.
/// - 일정 알림 (+ 새 일정 기본 알림), 고정 지출·수입 알림(전날), 예산 알림(앱 안 토스트)을 따로 켜고 끈다.
/// 기기 알림이 필요한 옵션을 켜면 권한을 묻고, 꺼져 있으면 설정 앱으로 가는 안내를 보여 준다.
struct ManageNotificationSection: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Binding private var notificationsDenied: Bool

    /// - Parameter notificationsDenied: 기기 설정에서 알림이 꺼져 있는지 (ManageScreen 이 확인해서 넘긴다)
    init(notificationsDenied: Binding<Bool>) {
        self._notificationsDenied = notificationsDenied
    }

    var body: some View {
        Section {
            Toggle(isOn: masterBinding) {
                ManageRowLabel("알림 받기", symbol: "bell.fill", palette: .red)
            }
            .tint(Theme.accentStrong)
            if store.settings.notificationsEnabled {
                Toggle(isOn: eventAlertBinding) {
                    ManageRowLabel("일정 알림", symbol: "calendar.badge.clock", palette: .orange)
                }
                .tint(Theme.accentStrong)
                if store.settings.eventAlertsEnabled {
                    eventDefaultAlertPicker
                }
                Toggle(isOn: recurringReminderBinding) {
                    ManageRowLabel(RecurringRule.groupName + " 알림", symbol: "clock.fill", palette: .purple)
                }
                .tint(Theme.accentStrong)
                Toggle(isOn: budgetAlertBinding) {
                    ManageRowLabel("예산 알림", symbol: "chart.pie.fill", palette: .blue)
                }
                .tint(Theme.accentStrong)
            }
            // 켠 스위치가 손가락 아래에서 밀려나지 않게 안내는 맨 아래에 둔다
            if showsDeniedNotice {
                deniedNotice
            }
        } header: {
            Text("알림")
        } footer: {
            Text(verbatim: footerText)
        }
    }

    private var footerText: String {
        let settings = store.settings
        guard settings.notificationsEnabled else {
            return "알림을 모두 껐어요. 일정에 정해 둔 알림도 오지 않아요. 다시 켜면 예전 설정 그대로 돌아와요."
        }
        var sentences: [String] = []
        if settings.eventAlertsEnabled {
            sentences.append("일정 알림은 일정마다 정한 시간에 보내 드려요.")
        } else {
            sentences.append("일정 알림을 꺼 두면 일정에 정해 둔 알림은 남겨 두고 보내지만 않아요.")
        }
        if settings.recurringRemindersEnabled {
            sentences.append(RecurringRule.groupName + " 알림은 나가거나 들어오기 전날 저녁 8시에 보내 드려요.")
        }
        if settings.budgetAlertsEnabled {
            sentences.append("예산 알림은 이번 달 지출이 예산의 80%와 100%에 닿으면 앱에서 알려 드려요.")
        }
        return sentences.joined(separator: " ")
    }

    // MARK: Denied notice

    /// 기기 알림이 꺼져 있는데 기기 알림이 필요한 것이 있을 때만 안내한다
    /// (반복 결제 알림, 또는 일정 알림을 켜 두었고 기본 알림이나 알림을 정한 일정이 있을 때)
    private var showsDeniedNotice: Bool {
        notificationsDenied && needsDeviceNotifications
    }

    /// 지금 설정으로 기기 알림(푸시)이 필요한지. 권한을 묻거나 '꺼져 있어요' 안내를 띄울지 이것으로 정한다.
    /// 예산 알림은 앱 안 토스트라 권한이 필요 없다.
    private var needsDeviceNotifications: Bool {
        let settings = store.settings
        if settings.sendsRecurringReminders {
            return true
        }
        guard settings.sendsEventAlerts else { return false }
        return settings.defaultEventAlert != .none || store.data.events.contains { $0.alert != .none }
    }

    private var deniedNotice: some View {
        NoticeCallout(
            "기기 설정에서 한달 알림이 꺼져 있어요. 알림을 받으려면 설정에서 켜 주세요.",
            systemImage: "bell.slash.fill",
            tone: .warning,
            actionTitle: "설정 열기"
        ) {
            openSystemSettings()
        }
        .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
    }

    // MARK: Controls

    private var masterBinding: Binding<Bool> {
        Binding(
            get: { store.settings.notificationsEnabled },
            set: { newValue in
                withAnimation(Theme.snappy) {
                    store.updateSettings { $0.notificationsEnabled = newValue }
                }
                if newValue && needsDeviceNotifications {
                    requestPermissionIfNeeded()
                }
            }
        )
    }

    private var eventAlertBinding: Binding<Bool> {
        Binding(
            get: { store.settings.eventAlertsEnabled },
            set: { newValue in
                withAnimation(Theme.snappy) {
                    store.updateSettings { $0.eventAlertsEnabled = newValue }
                }
                if newValue && needsDeviceNotifications {
                    requestPermissionIfNeeded()
                }
            }
        )
    }

    private var budgetAlertBinding: Binding<Bool> {
        Binding(
            get: { store.settings.budgetAlertsEnabled },
            set: { newValue in
                store.updateSettings { $0.budgetAlertsEnabled = newValue }
            }
        )
    }

    private var recurringReminderBinding: Binding<Bool> {
        Binding(
            get: { store.settings.recurringRemindersEnabled },
            set: { newValue in
                // '꺼져 있어요' 안내 줄이 함께 나타나거나 사라질 수 있다
                withAnimation(Theme.snappy) {
                    store.updateSettings { $0.recurringRemindersEnabled = newValue }
                }
                if newValue {
                    requestPermissionIfNeeded()
                }
            }
        )
    }

    private var eventDefaultAlertBinding: Binding<EventAlert> {
        Binding(
            get: { store.settings.defaultEventAlert },
            set: { newValue in
                withAnimation(Theme.snappy) {
                    store.updateSettings { $0.defaultEventAlert = newValue }
                }
                if newValue != .none {
                    requestPermissionIfNeeded()
                }
            }
        )
    }

    private var eventDefaultAlertPicker: some View {
        Picker(selection: eventDefaultAlertBinding) {
            ForEach(EventAlert.options(isAllDay: false)) { option in
                Text(option.displayName(isAllDay: false))
                    .tag(option)
            }
        } label: {
            ManageRowLabel("새 일정 기본 알림", symbol: "alarm.fill", palette: .yellow)
        }
        .pickerStyle(.menu)
    }

    // MARK: Actions

    /// 알림이 필요한 옵션을 켰을 때: 아직 묻지 않았으면 권한을 묻고, 거절돼 있으면 안내를 띄운다.
    private func requestPermissionIfNeeded() {
        Task { @MainActor in
            let service = NotificationService.shared
            let status = await service.authorizationStatus()
            let denied: Bool
            switch status {
            case .notDetermined:
                let granted = await service.requestAuthorization()
                denied = !granted
            case .denied:
                denied = true
            default:
                denied = false
            }
            if denied {
                Haptics.warning()
            }
            withAnimation(Theme.snappy) {
                notificationsDenied = denied
            }
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }
}

// MARK: - 보안

/// 설정 화면의 "보안" 구역: Face ID(또는 Touch ID·암호) 잠금, 위젯에서 금액 숨기기.
/// 잠금을 켤 때는 먼저 인증하고, 실패하면 스위치가 원래대로 돌아간다.
struct ManageSecuritySection: View {
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    /// 인증하는 동안 스위치에 미리 보여 줄 값
    @State private var pendingLockValue: Bool? = nil
    @State private var isUpdatingLock = false
    @State private var canAuthenticate = true
    @State private var biometryName = "Face ID"
    @State private var biometrySymbol = "faceid"

    var body: some View {
        Section {
            lockToggle
            Toggle(isOn: hideAmountsBinding) {
                ManageRowLabel("위젯에서 금액 숨기기", symbol: "eye.slash.fill", palette: .indigo)
            }
            .tint(Theme.accentStrong)
        } header: {
            Text("보안")
        } footer: {
            Text(footerText)
        }
    }

    private var lockToggle: some View {
        Toggle(isOn: lockBinding) {
            ManageRowLabel(biometryName + " 잠금", symbol: biometrySymbol, palette: .green)
        }
        .tint(Theme.accentStrong)
        // 기기에 암호가 없으면 켤 수 없다 (이미 켜져 있으면 끌 수는 있게 둔다)
        .disabled(!canAuthenticate && !store.settings.appLockEnabled)
        .onAppear {
            refreshBiometry()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                refreshBiometry()
            }
        }
    }

    private var footerText: String {
        let lockSentence: String
        if canAuthenticate {
            lockSentence = "잠금을 켜면 앱을 열 때 " + biometryName + "로 잠금을 풀어요."
        } else {
            lockSentence = "기기에 암호를 설정하면 앱 잠금을 쓸 수 있어요."
        }
        return lockSentence + " 금액을 숨기면 위젯에 " + WonFormat.hiddenText + "로 보여요."
    }

    // MARK: Bindings

    private var lockBinding: Binding<Bool> {
        Binding(
            get: { pendingLockValue ?? store.settings.appLockEnabled },
            set: { newValue in
                updateLock(newValue)
            }
        )
    }

    private var hideAmountsBinding: Binding<Bool> {
        Binding(
            get: { store.settings.hideAmountsInWidgets },
            set: { newValue in
                store.updateSettings { $0.hideAmountsInWidgets = newValue }
            }
        )
    }

    // MARK: Actions

    private func updateLock(_ newValue: Bool) {
        guard !isUpdatingLock, newValue != store.settings.appLockEnabled else { return }
        let appStore = store
        let name = biometryName
        pendingLockValue = newValue
        isUpdatingLock = true
        Task { @MainActor in
            let result = await appStore.setAppLockEnabled(newValue)
            withAnimation(Theme.snappy) {
                pendingLockValue = nil
                isUpdatingLock = false
            }
            guard result == newValue else {
                // 인증을 취소했거나 실패: 스위치만 원래대로 (안내는 store 가 필요할 때 띄운다)
                return
            }
            Haptics.success()
            if newValue {
                appStore.showToast(name + " 잠금을 켰어요", systemImage: "lock.fill")
            } else {
                appStore.showToast("앱 잠금을 껐어요", systemImage: "lock.open.fill")
            }
        }
    }

    private func refreshBiometry() {
        let service = AppLockService.shared
        canAuthenticate = service.canAuthenticate
        biometryName = service.biometryName
        biometrySymbol = service.biometrySystemImage
    }
}
