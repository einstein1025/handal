import SwiftUI
import UniformTypeIdentifiers

/// 설정 화면의 "데이터" 구역: 백업 내보내기 / 불러오기, 예시 데이터 넣기, 모든 데이터 지우기.
/// 데이터를 바꾸는 동작은 잃을 데이터가 있을 때만 한 번 더 묻고, 바꾼 뒤에는 store 가 "되돌리기" 토스트를 띄운다.
///
/// - 내보내기: 백업 파일을 만들어 공유 시트로 (파일 앱 저장, AirDrop 등). 마지막으로 내보낸 날을 줄에 보여 준다.
/// - 불러오기: 고른 파일을 먼저 읽어 보고, 한달 백업이 아니면 바로 알려 준다.
///   맞으면 무엇이 들어 있는지(내역·카드·일정 수) 보여 주고 바꿀지 묻는다.
/// - 알림 창은 그 동작을 시작한 줄에 붙인다 (목록 밖으로 스크롤된 줄에 붙은 창은 뜨지 않을 수 있어서).
struct ManageDataSection: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    /// 마지막으로 백업을 내보낸 시각 (1970년 기준 초, 0 = 아직 없음).
    /// 화면 안내용 기록이라 데이터 파일이 아니라 이 기기에만 둔다.
    @AppStorage("handal.manage.lastBackupAt") private var lastBackupAt: Double = 0

    /// 공유 시트로 내보낼 백업 파일
    @State private var exportFile: ManageBackupFile? = nil
    @State private var exportAlert: ManageDataAlert? = nil
    @State private var isImporting = false
    /// 고른 백업 파일 (확인을 기다리는 중)
    @State private var pendingImport: ManageBackupFile? = nil
    @State private var showsImportConfirm = false
    @State private var importAlert: ManageDataAlert? = nil
    @State private var showsSampleConfirm = false
    @State private var showsEraseConfirm = false
    @State private var showsEraseFinal = false

    var body: some View {
        Section {
            exportRow
            importRow
            sampleRow
            eraseRow
        } header: {
            Text("데이터")
        } footer: {
            Text(footerText)
        }
    }

    private var footerText: String {
        let transactionCount = store.data.transactions.count
        let eventCount = store.data.events.count
        return "지금 내역 " + WonFormat.number(transactionCount) + "건, 일정 " + WonFormat.number(eventCount)
            + "개가 저장돼 있어요. 백업 파일에는 카드, 고정 지출·수입, 설정까지 모두 들어 있어서 새 기기로 옮길 때 쓸 수 있어요."
    }

    /// 바꾸면 사라질 데이터가 있는지 (없으면 확인 없이 바로 진행한다)
    private var hasDataToLose: Bool {
        store.hasAnyRecords || !store.activeCards.isEmpty || !store.archivedPaymentMethods.isEmpty
    }

    // MARK: - Rows

    private var exportRow: some View {
        Button {
            exportBackup()
        } label: {
            ManageRowLabel("백업 내보내기", symbol: "square.and.arrow.up", palette: .blue, value: lastBackupText)
        }
        .sheet(item: $exportFile) { file in
            ManageShareSheet(items: [file.url]) { completed in
                finishExport(completed: completed)
            }
            .ignoresSafeArea()
            .manageSheetChrome(store: store, router: router)
            .presentationDetents([.medium, .large])
        }
        .alert(exportAlert?.title ?? "", isPresented: alertBinding($exportAlert), presenting: exportAlert) { _ in
            Button("확인", role: .cancel) {}
        } message: { alert in
            Text(alert.message)
        }
        .shellClosesLocalSheets {
            exportFile = nil
            exportAlert = nil
        }
    }

    private var importRow: some View {
        Button {
            isImporting = true
        } label: {
            ManageRowLabel("백업 불러오기", symbol: "square.and.arrow.down", palette: .teal)
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [UTType.json]) { result in
            handlePickedFile(result)
        }
        .confirmationDialog(
            "백업을 불러올까요?",
            isPresented: $showsImportConfirm,
            titleVisibility: .visible,
            presenting: pendingImport
        ) { file in
            Button("불러오기", role: .destructive) {
                performImport(file)
            }
            Button("취소", role: .cancel) {
                discardPendingImport()
            }
        } message: { file in
            Text(importConfirmMessage(for: file))
        }
        .alert(importAlert?.title ?? "", isPresented: alertBinding($importAlert), presenting: importAlert) { _ in
            Button("확인", role: .cancel) {}
        } message: { alert in
            Text(alert.message)
        }
        .shellClosesLocalSheets {
            isImporting = false
            importAlert = nil
            if showsImportConfirm {
                showsImportConfirm = false
                discardPendingImport()
            }
        }
    }

    private var sampleRow: some View {
        Button {
            if hasDataToLose {
                Haptics.warning()
                showsSampleConfirm = true
            } else {
                // 잃을 데이터가 없으면 묻지 않고 바로 넣는다 (되돌리기 토스트는 그대로)
                loadSample()
            }
        } label: {
            ManageRowLabel("예시 데이터 넣기", symbol: "sparkles", palette: .yellow)
        }
        .confirmationDialog("예시 데이터를 넣을까요?", isPresented: $showsSampleConfirm, titleVisibility: .visible) {
            Button("예시 데이터 넣기", role: .destructive) {
                loadSample()
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("지금 데이터가 예시 데이터로 바뀌어요. 화면·알림·보안 설정은 그대로이고, 넣은 뒤 잠깐 동안은 되돌릴 수 있어요.")
        }
        .shellClosesLocalSheets {
            showsSampleConfirm = false
        }
    }

    private var eraseRow: some View {
        Button {
            Haptics.warning()
            showsEraseConfirm = true
        } label: {
            ManageRowLabel("모든 데이터 지우기", symbol: "trash.fill", palette: .red, titleColor: Theme.danger)
        }
        .confirmationDialog("모든 데이터를 지울까요?", isPresented: $showsEraseConfirm, titleVisibility: .visible) {
            Button("먼저 백업하기") {
                afterDialogCloses {
                    exportBackup()
                }
            }
            Button("지우기", role: .destructive) {
                afterDialogCloses {
                    Haptics.warning()
                    showsEraseFinal = true
                }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("내역, 일정, 카드, 고정 지출·수입, 예산이 모두 지워지고 설정도 처음으로 돌아가요. 지우기 전에 백업해 두면 안심이에요.")
        }
        .alert("정말 모두 지울까요?", isPresented: $showsEraseFinal) {
            Button("모두 지우기", role: .destructive) {
                store.eraseAllData()
                Haptics.success()
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("지운 뒤 잠깐 동안만 되돌릴 수 있어요.")
        }
        .shellClosesLocalSheets {
            showsEraseConfirm = false
            showsEraseFinal = false
        }
    }

    // MARK: - Last backup

    /// "오늘" / "어제" / "3일 전" / "11월 2일" / "2025년 11월 2일" (내보낸 적이 없으면 nil)
    private var lastBackupText: String? {
        guard lastBackupAt > 0 else { return nil }
        let calendar = store.calendar
        let backupDay = DayKey(date: Date(timeIntervalSince1970: lastBackupAt), calendar: calendar)
        let today = store.today
        let days = backupDay.days(to: today, calendar: calendar)
        if days <= 0 { return "오늘" }
        if days == 1 { return "어제" }
        if days < 31 { return String(days) + "일 전" }
        if backupDay.year == today.year { return DateText.monthDayLong(backupDay) }
        return DateText.fullDate(backupDay)
    }

    // MARK: - Export

    private func exportBackup() {
        do {
            let url = try store.exportBackupFile()
            exportFile = ManageBackupFile(url: url, summary: nil)
        } catch {
            Haptics.error()
            afterDialogCloses {
                exportAlert = ManageDataAlert(
                    title: "백업 파일을 만들지 못했어요",
                    message: "저장 공간을 확인하고 다시 시도해 주세요."
                )
            }
        }
    }

    private func finishExport(completed: Bool) {
        exportFile = nil
        guard completed else { return }
        lastBackupAt = Date().timeIntervalSince1970
        Haptics.success()
        store.showToast("백업 파일을 내보냈어요", systemImage: "checkmark.circle.fill")
    }

    // MARK: - Sample & erase

    private func loadSample() {
        store.loadSampleData()
        Haptics.success()
    }

    // MARK: - Import

    private func handlePickedFile(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            guard let picked = readPickedFile(url) else {
                showImportAlert(ManageDataAlert(
                    title: "파일을 열지 못했어요",
                    message: "파일을 읽을 수 없어요. 다른 백업 파일을 골라 주세요."
                ))
                return
            }
            // 바꾸기 전에 먼저 읽어 본다: 한달 백업이 아니면 확인을 묻지 않고 바로 알려 준다
            let backup: AppData
            do {
                backup = try DataFileStore.decodeBackup(picked.data)
            } catch {
                removeTemporaryCopy(picked.url)
                showImportAlert(ManageDataAlert(
                    title: "백업을 불러오지 못했어요",
                    message: importErrorMessage(for: error)
                ))
                return
            }
            let file = ManageBackupFile(url: picked.url, summary: ManageDataSection.summary(of: backup, calendar: store.calendar))
            if hasDataToLose {
                pendingImport = file
                afterDialogCloses {
                    Haptics.warning()
                    showsImportConfirm = true
                }
            } else {
                afterDialogCloses {
                    performImport(file)
                }
            }
        case .failure(let error):
            if let cocoaError = error as? CocoaError, cocoaError.code == .userCancelled {
                return
            }
            showImportAlert(ManageDataAlert(
                title: "파일을 열지 못했어요",
                message: "다른 백업 파일을 골라 주세요."
            ))
        }
    }

    private func performImport(_ file: ManageBackupFile) {
        do {
            try store.importBackup(from: file.url)
            Haptics.success()
        } catch {
            showImportAlert(ManageDataAlert(
                title: "백업을 불러오지 못했어요",
                message: importErrorMessage(for: error)
            ))
        }
        removeTemporaryCopy(file.url)
        pendingImport = nil
    }

    /// 확인 창·파일 선택 창이 닫히는 중에 알림 창을 띄우면 무시될 수 있어서 조금 기다렸다가 띄운다
    private func showImportAlert(_ alert: ManageDataAlert) {
        Haptics.error()
        afterDialogCloses {
            importAlert = alert
        }
    }

    private func discardPendingImport() {
        if let file = pendingImport {
            removeTemporaryCopy(file.url)
        }
        pendingImport = nil
    }

    private func importErrorMessage(for error: Error) -> String {
        let guide = "한달에서 내보낸 백업 파일(.json)인지 확인해 주세요. 지금 데이터는 그대로예요."
        if let storeError = error as? DataFileStore.StoreError, let description = storeError.errorDescription {
            return description + ". " + guide
        }
        return guide
    }

    private func importConfirmMessage(for file: ManageBackupFile) -> String {
        let replaceNote = "불러오면 지금 데이터가 이 내용으로 바뀌어요. 불러온 뒤 잠깐 동안은 되돌릴 수 있어요."
        guard let summary = file.summary else { return replaceNote }
        return summary + "\n" + replaceNote
    }

    /// "내역 123건, 카드 3장, 일정 45개를 담은 백업이에요. 마지막 기록은 2026년 12월 3일이에요."
    private static func summary(of backup: AppData, calendar: Calendar) -> String {
        let transactionCount = backup.transactions.count
        let eventCount = backup.events.count
        let cardCount = backup.paymentMethods.filter { !$0.isCash }.count
        if transactionCount == 0 && eventCount == 0 && cardCount == 0 {
            return "비어 있는 백업이에요."
        }
        var text = "내역 " + WonFormat.number(transactionCount) + "건, 카드 " + WonFormat.number(cardCount)
            + "장, 일정 " + WonFormat.number(eventCount) + "개를 담은 백업이에요."
        let latest = backup.transactions.map { $0.updatedAt }.max()
        if let latest {
            let day = DayKey(date: latest, calendar: calendar)
            text += " 마지막 기록은 " + DateText.fullDate(day) + "이에요."
        }
        return text
    }

    // MARK: - Files

    private var importFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("HandalImport", isDirectory: true)
    }

    /// 고른 파일을 읽고, 확인을 기다리는 동안 접근 권한이 사라지지 않게 임시 폴더에 사본을 만든다.
    /// 사본을 만들지 못하면 원래 주소를 그대로 쓴다. 읽을 수 없으면 nil.
    private func readPickedFile(_ url: URL) -> (url: URL, data: Data)? {
        let isAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if isAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let raw: Data
        do {
            raw = try Data(contentsOf: url)
        } catch {
            return nil
        }
        let folder = importFolder
        // 지난번에 남은 사본은 정리한다
        try? FileManager.default.removeItem(at: folder)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let destination = folder.appendingPathComponent(UUID().uuidString + ".json")
            try raw.write(to: destination, options: .atomic)
            return (url: destination, data: raw)
        } catch {
            return (url: url, data: raw)
        }
    }

    /// 임시 폴더에 만든 사본만 지운다 (사용자가 고른 원본은 건드리지 않는다)
    private func removeTemporaryCopy(_ url: URL) {
        let folder = importFolder
        guard url.deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path else { return }
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Helpers

    private func alertBinding(_ alert: Binding<ManageDataAlert?>) -> Binding<Bool> {
        Binding(
            get: { alert.wrappedValue != nil },
            set: { isPresented in
                if !isPresented {
                    alert.wrappedValue = nil
                }
            }
        )
    }

    /// 확인 창·파일 선택 창이 완전히 닫힌 뒤에 다음 창을 띄운다 (겹쳐 띄우면 무시될 수 있다)
    private func afterDialogCloses(_ action: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            action()
        }
    }
}

// MARK: - Private types

private struct ManageBackupFile: Identifiable {
    let id = UUID()
    let url: URL
    /// 불러올 백업에 무엇이 들어 있는지 (내보낼 파일이면 nil)
    let summary: String?
}

private struct ManageDataAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}
