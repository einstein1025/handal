# 한달 (Handal) — Implementation Spec

Personal iOS app: calendar + household ledger (가계부) + budget + payment methods + recurring
items + installments + income + Home/Lock Screen widgets. SwiftUI, iOS 17+, Korean UI.

This document is the contract every implementer follows. Read sections 0, 2 and the section(s)
for the files you own. Then read the actual code of everything you depend on before writing.

---------------------------------------------------------------------------------------------------

## 0. Ground rules (MUST read)

1. **There is no Swift compiler while writing this code.** Code is written on Windows and will be
   built later on a Mac. Every file must compile on the first try with Xcode 16 or newer
   (including Xcode 26), deployment target **iOS 17.0**, **Swift 5 language mode**
   (`SWIFT_VERSION = 5.0`). Prefer boring, well-known APIs. If you are not sure an API exists on
   iOS 17 with exactly that signature, do not use it — choose a simpler alternative.
2. Before using any type/function written by someone else, open the file and check the exact
   name, labels, optionality and types. Never guess a signature.
3. No third-party packages. Allowed frameworks: Foundation, SwiftUI, Charts, WidgetKit,
   UserNotifications, LocalAuthentication, UniformTypeIdentifiers, Observation, Combine (app only),
   UIKit (only for UIColor, haptics, UIApplication in App/).
4. Targets & folders (Xcode 16 *synchronized folders*: every `.swift` file inside a folder is
   compiled automatically into the targets listed — no project file edits needed):

   | Folder | Compiled into | Notes |
   |---|---|---|
   | `Shared/Models`, `Shared/Logic`, `Shared/Store` | app **and** widget | Foundation only (no SwiftUI/UIKit imports) |
   | `Shared/Design` | app **and** widget | SwiftUI + UIKit OK. **No `UIApplication.shared`** (not available in extensions) |
   | `App/` | app (`Handal` module) | |
   | `Widgets/` | widget extension (`HandalWidgets` module) | cannot see anything in `App/` |
   | `HandalTests/` | unit tests | `@testable import Handal` |

   Never put Info.plist / entitlements / asset catalogs into these folders except
   `App/Assets.xcassets` (already exists). Config files live in `Config/`.
5. All files of one target share one namespace. **Type names must be unique project-wide.**
   Only create the public types your section lists. Helper types must be `private` (or
   `fileprivate`) and live in your own file.
6. Use `@Observable` (Observation, iOS 17) for state classes, annotate them `@MainActor`.
   Inject with `.environment(store)` / `.environment(router)`; read with
   `@Environment(AppStore.self) private var store`. For two-way bindings into an observable use
   `@Bindable var router = router` inside `body`.
7. Forbidden unless wrapped in `if #available(iOS 18.0, *)`: `Tab { }` builder API,
   `Color.mix`, `MeshGradient`, `@Entry`, `onScrollGeometryChange`, `ScrollPosition` type,
   `.presentationSizing`, `ControlWidget`, `.widgetAccentedRenderingMode`. iOS 26 Liquid Glass
   (`glassEffect`) may only be used through the helper in `Shared/Design/Glass.swift`.
   Allowed iOS 17 APIs (good to use): `ContentUnavailableView`, `.sensoryFeedback`,
   `.contentTransition(.numericText(value:))`, `.scrollTargetBehavior(.paging)`,
   `.containerRelativeFrame`, `.scrollPosition(id:)`, `SectorMark`, `.onChange(of:) { old, new in }`,
   `.containerBackground(for: .widget)`, `.presentationDetents`, `.presentationDragIndicator`,
   `ViewThatFits`, `.symbolEffect` (iOS 17), `.scrollClipDisabled`, `.safeAreaPadding`.
8. Date math only with `Calendar.app` and the `MonthKey` / `DayKey` types
   (`Shared/Models/CalendarKeys.swift`). Money is `Won` (= `Int`, KRW, no decimals).
9. No force unwraps on data. No `fatalError` in normal paths. Use `guard` + graceful UI.
10. `#Preview` blocks: only in top-level screen files, only
    `SomeScreen().environment(AppStore.preview).environment(AppRouter())`. Keep them trivial or omit.
11. All user-facing text is Korean, friendly 해요체 in the tone of Toss:
    "저장했어요", "아직 기록이 없어요", "이번 달 예산을 정해 볼까요?". No "Error:" prefixes,
    no English UI copy (except brand names the user typed).
12. Comments: short Korean or English comments on non-obvious logic only.

---------------------------------------------------------------------------------------------------

## 1. Feature summary

- **Calendar tab** — edge-to-edge month grid on `Theme.calendarBackground` (no card, like the iPhone calendar), always in the
  상세형 look: event titles inside day cells (chips; a long one-day title takes up to two lines, then ends in "…"; multi-day
  bars). The menu for the other two looks of design v4.3 (스택형, 목록) was taken out again on 2026-12-29.
  Korean public holidays, daily expense/income amounts; swipe to change month; tap a day → that day's events and records;
  tap an event → event window with what was spent on it.
- **Ledger tab (가계부)** — three pages for the displayed month under one header (user's design v4.3, 2026-12-29; before that it
  was one long page): **요약** (total, budget with the duck, today, per payment method, fixed items), **내역** (every record,
  filters) and **분석** (categories with comparison, cumulative chart, installments, 6-month trend). A sideways swipe moves
  between the three pages, never between months (user request 2026-12-29); months change with ‹ ›, the month picker or "이번 달",
  and the page stays when the month changes.
- **Manage tab (설정; code name `manage`)** — budget, payment methods (credit/debit/cash, custom names & colors,
  reorder, archive), recurring items (fixed expense & income), categories, display options,
  notifications, Face ID lock, widget privacy, backup/restore, sample data, erase.
- **Add / edit** — + menu (빠른 입력 / 지출 입력 / 수입 입력 / 일정 추가) in the header of the Calendar and the Ledger tab, so it
  never covers date cells or amounts; also the day sheet and the widget deep link. Transaction editor with Toss-like amount keypad, category grid,
  payment chips, installment (credit card only, 무이자 default, fee optional), recent-entry
  suggestions. Fixed expenses/income are registered only from 고정 지출·수입 (the editor's
  "고정 지출로 등록" toggle was removed — user request 2026-12-07). Event editor with all-day, color, repeat, alert, memo (no place field — it had to be typed by
  hand, user request 2026-12-30; it still shows when editing an event that already has a place).
- **Recurring items** — monthly rule (day 1–31, clamped to month end). Due items are
  automatically recorded as transactions; not-yet-due ones show as "예정". Missed months
  backfilled; deleting one generated instance skips that month only.
- **Installments** — split total into N monthly portions (remainder added to round 1);
  round 1 in the purchase month, round k on the same day-of-month k-1 months later.
  Budgets/ledger/calendar/widgets count only that month's portion. Early payoff supported.
- **Pending rule** — every ledger entry dated after today is "예정" (pending): excluded from
  "spent" totals, shown separately ("예정 지출"), drawn lighter.
- **Spending of an event** (user's design v4.3, 2026-12-29) — any expense can be linked to one event ("전주 여행"), from the event
  window (many at once) or from the expense. The event shows count, total, category bar and rows. Linking changes no amount
  or date, so day, month and budget totals stay the same; unlinking or deleting the event leaves the expense.
- **Quick entry** ("빠른 입력", first in the + menu) — one line per record: "오늘 점심 12000원 아빠카드". `QuickEntryParser`
  (Foundation only) takes out payment method → installment → day → amount, the rest is the title; category from earlier records
  with the same title, then a category name, then known words, else "기타". `QuickEntryView` shows what was understood while
  typing (kind, day, category, method can be changed by tapping) and saves only on "저장". Several lines → one undo for all.
  The same line also makes fixed expenses and events (user request 2026-12-27, `QuickEntryForms`, `QuickScheduleParser`):
  매달/구독/고정/자동이체 → `RecurringRule` ("매달 5일 넷플릭스 17000"; words that only say it is fixed stay out of the name:
  "아이클라우드 고정 비용" → 아이클라우드); no amount but a time, a coming day, a repeat or an
  event word → `CalendarEvent` ("내일 3시 치과", "매주 월수 10시~11시 반 수업", "1월 3일~5일 여행"). An amount always means money.
  Event days look forward (금요일 = the next one), expense days look at the nearest or latest one.
  A card's short name is enough ("GS25 6000원 아빠" → GS25, 아빠카드; user request 2026-12-28): with a paying particle ("아빠로")
  anywhere, as the last word, or right before a known shop. It stays in the title when it means the person ("아빠 선물", "엄마 아빠",
  income). `ShopName` writes names spelled by sound the usual way (지에스이십오 → GS25, 씨유 → CU); names people write in Korean
  (유튜브, 스타벅스) are not in its list. Only quick entry does this; what is typed in the normal editors is kept as typed.
- **Subscription calendar** — `SubscriptionCalendarView`, its own sheet so nothing is mixed into the main calendar
  (user request 2026-12-27): "구독" pill in the Calendar header line, "달력으로 보기" in the ledger's 고정 지출·수입 card.
  `SubscriptionFinder` decides what counts as a subscription (category 구독 or a known service name).
  Opened from the calendar it shows only subscriptions, from the ledger all fixed expenses (`showsAll`); there is no picker inside.
  Title "12월 구독 달력" ‹ › (user's picture 2026-12-31), gray + and ✕. Cell (70 pt high): day number, exact amount ("-23,200", never
  shortened), then the round `LedgerIcon` — two side by side, from three on one + "+2"; dashed circle when still to come. Below: "이번 달 구독 4건 ⟷
  총 38,390원", rows "아이클라우드 / 1일 · 내 카드 ⟷ -3,300원". Status only when it is worth knowing ("결제 예정", "이번만 건너뜀"), never "나갔어요".
- **Widgets** — Budget (small), Today (small), Month summary (medium), This week (medium), Month calendar (large),
  duck (medium), Lock Screen circular/rectangular/inline. Data shared through App Group JSON file; app reloads
  timelines after every change.
- **Extras** — search, local notifications (event alerts, recurring reminder the day before),
  in-app budget alerts (80% / 100%), Face ID app lock + privacy cover in app switcher, hide
  amounts in widgets, onboarding with optional sample data, undo toast after delete,
  backup export/import (JSON).

---------------------------------------------------------------------------------------------------

## 2. Data model (already written — `Shared/Models/*.swift`)

Read these files; do not change their shapes unless absolutely required (if you must, say so in
your final report). Key points:

- `Won = Int`.
- `MonthKey(year:month:)`, `DayKey(year:month:day:)` — value keys, `Comparable`, `Codable` as
  `"2026-12"` / `"2026-12-04"` strings. Helpers: `MonthKey.current()`, `.adding(months:)`,
  `.previous/.next`, `.firstDay()`, `.numberOfDays()`, `.date(day:)` (clamped), `.day(_:)`,
  `.days()`, `.contains(_:)`, `MonthKey.range(from:through:)`, `DayKey.today()`, `.date()`,
  `.adding(days:)`, `.weekday()` (1 = Sunday … 7 = Saturday), `.monthKey`.
- `PaletteColor` (13 named colors). SwiftUI colors for it live in `Shared/Design`.
- `TransactionKind` (.expense/.income), `PaymentKind` (.cash/.credit/.debit),
  `PaymentMethod` (`PaymentMethod.cashID` is the built-in cash), `LedgerCategory`,
  `Installment`, `TransactionRecord` (the stored expense/income record — named so to avoid clashing with SwiftUI.Transaction), `RecurringRule`, `CalendarEvent` (+ `EventRepeat`,
  `EventAlert`), `AppSettings`, `AppData`.
- `EventLink(eventID:day:)` in `TransactionRecord.eventLink` — the event an expense was spent on. The link lives on the
  expense only, so one expense can never be counted twice. `day` = first day of the occurrence for repeating events, nil
  otherwise. Income never has one. A broken link in a file is dropped, the expense is kept.
- `CalendarStyle` (`.detail` 상세형 / `.stack` 스택형 / `.list` 목록) in `AppSettings.calendarStyle`; missing or unknown → `.detail`.
  Still read and written, but since 2026-12-29 `CalendarScreen` always draws `.detail`, whatever is stored.
- View-model value types used across layers: `LedgerEntry` (one row of the ledger — manual
  transaction, installment portion, or recurring item), `EventOccurrence` (one concrete
  occurrence of a possibly-repeating event), `Holiday`.
- `DefaultData.makeInitial()` seeds cash + default categories; `DefaultData.ensureEssentials(_:)`.
- `App/State/Routes.swift` (already written): `AppTab`, `LedgerPage` (요약 / 내역 / 분석), `QuickAddKind`, `TransactionEditorMode`,
  `EventEditorMode`, `RecurringEditorMode`, `EventEditScope`, `AppSheet`.

All-day event semantics: `start` = start of first day, `end` = start of **last** day (inclusive).
Timed event: `end` is exclusive; an event ending exactly at 00:00 does not cover that day.
`CalendarEvent.firstDay/lastDay` implement this.

---------------------------------------------------------------------------------------------------

## 3. Logic layer — `Shared/Logic` (owner: F1)

Pure, deterministic, Foundation-only. Every function takes `today: Date` / `calendar: Calendar`
parameters (defaulting to `Date()` / `.app`) so tests and widgets can control time.
Must be fully unit-tested (section 12).

Required capabilities (names are suggestions; document the final API with doc comments):

- **InstallmentCalculator**
  - `split(_ total: Won, into n: Int) -> [Won]` — equal split, remainder added to the first
    element (e.g. 359,000 / 3 → 119,668, 119,666, 119,666). n < 2 → `[total]`.
  - `schedule(for tx: TransactionRecord, calendar:) -> [InstallmentPortion]` — round, totalRounds,
    month, date (purchase day-of-month clamped), principal, fee (fee split the same way),
    `amount`, `isPayoff`. Respects `installment.paidOffMonth` (that month's round absorbs all
    remaining rounds; nothing after). Non-installment → empty.
  - remaining amount / rounds after a given month, end month.
- **RecurringEngine**
  - `dueDate(for rule:in month:)` (day clamped to month length).
  - `isScheduled(_ rule:in month:)` — active, startMonth ≤ month ≤ endMonth (if set), not skipped.
  - `missingTransactions(rules:existing:today:)` → `[TransactionRecord]` that must be persisted:
    for each scheduled month from `startMonth` through the current month whose due date ≤ today
    and with no existing transaction having (`recurringRuleID`, `recurringMonth`) equal.
    Generated transactions copy kind/amount/title/category/payment/note, `date` = due date at
    09:00, `recurringRuleID`, `recurringMonth`.
  - Virtual entries for a month: due-but-not-yet-materialized (counted as actual, not pending)
    and future-due ones (pending).
- **LedgerCalculator** → `MonthLedger` for a month (`entries` sorted newest first; totals:
  expense / income actual and pending; daily totals per `DayKey`; by category; by payment
  method; cumulative expense series by day; expense total through day N). Entry building:
  manual transactions dated in the month (non-installment), installment portions falling in the
  month (title = purchase title, `installmentRound/Total` set, `transactionID` = purchase), recurring
  (materialized ones via their transaction with origin `.recurring`, plus virtual ones). An
  entry is pending when its day > today. Stable `id`s: `"t-<uuid>"`, `"i-<uuid>-<round>"`,
  `"r-<ruleUUID>-<yyyy-MM>"`.
- **BudgetCalculator** → `BudgetStatus`: budget for month (`settings` override else default; 0 = none),
  spent (actual), pending expense, remaining, progress (0…, may exceed 1), phase
  (past/current/future), days in month / elapsed / left (incl. today), daily allowance
  `(budget - spent - pendingThisMonth) / daysLeft` (current month only, ≥ 0), expected pace
  (`daysElapsed / daysInMonth`), projected month total, and a `PaceState`
  (`.noBudget, .comfortable, .onTrack, .fast, .over`).
- **InsightsCalculator** → `MonthInsights`: no-spend day count (elapsed days only), biggest
  spending day, average per elapsed day, top category, difference vs last month through the same
  day (negative = spent less), `MonthTotals` trend (expense/income for last N months).
- **Card performance (실적)**: for a payment method & month: sum of non-installment expenses
  + the **full** amount of installment purchases dated in that month (card companies count the
  full purchase), and progress vs `monthlyTarget`.
- **EventExpander**: occurrences of events in `[from, to)` honoring `repeatRule`
  (daily, weekly, biweekly, monthly — skip months without that day like iOS, yearly — Feb 29
  only in leap years), `repeatEnd` (inclusive day), `excludedDays`. `occurrencesByDay(in month:)`
  → `[DayKey: [EventOccurrence]]` where multi-day occurrences appear in every covered day;
  per-day sort: multi-day first (earlier start first, longer first), then all-day, then timed
  by start time, then title. Also `upcoming(after:limit:withinDays:)` (every occurrence not yet
  ended, by start: today's all-day events stay all day, timed ones until they end, multi-day ones
  that started earlier until they end) and `next(after:withinDays:)` (today's remaining timed event,
  in progress included → today's all-day event → the first one from tomorrow on).
- **EventLinks** — `EventSpending(records:)` (records newest first, total, category slices; an installment counts with its full
  price, because that is what the event cost) and what happens to links when an event changes: `follow` (moved by n days,
  became repeating or stopped repeating), `move` (one occurrence or "이후 모든 일정" became a new event), `clear` (deleted; returns
  the links so undo can put them back). An occurrence that no longer exists hands its links to the one before it.
- **CategoryComparisonCalculator** — per category this month vs the month before through the same day (a finished month: whole
  month), biggest first, then categories used only the month before. `hasBasis` is false for future months and when the month
  before has no spending: then no "더 썼어요 / 덜 썼어요" is shown.
- **KoreanHolidays** — ALREADY IMPLEMENTED by the lead in `Shared/Logic/KoreanHolidays.swift`
  (KST astronomical new-moon / solar-term computation, verified for 2025–2028). API:
  `KoreanHolidays.holidays(in year: Int) -> [Holiday]`, `.holidaysByDay(in month: MonthKey) -> [DayKey: [Holiday]]`,
  `.holidays(on day: DayKey) -> [Holiday]`, `.isHoliday(_:)`. Do not modify; write tests only. Expected:
  2025 설날 1/28–1/30, 3/3 대체, 5/5 어린이날+부처님오신날 → 5/6 대체, 추석 10/5–10/7 → 10/8 대체;
  2026 설날 2/16–2/18, 3/2 대체, 부처님오신날 5/24 → 5/25 대체, 8/17 대체, 추석 9/24–9/26, 10/5 대체;
  2027 설날 2/6–2/8 → 2/9 대체, 부처님오신날 5/13, 추석 9/14–9/16, 8/16·10/4·10/11·12/27 대체.
- **SearchEngine**: query over transactions (title, note, category name, payment name, amount
  digits) and events (title, location, note) → grouped results, newest first, max 200.

---------------------------------------------------------------------------------------------------

## 4. Persistence — `Shared/Store` (owner: F1; `DefaultData.swift` already written)

- `DataFileStore`: JSON file `handal-data.json` inside the App Group container. The group is
  found by **`AppGroupResolver`** (Shared/Store): candidates are the Info.plist key
  **`AppGroupIdentifier`** (same key in app and widget), then groups that start with it + `.`
  taken from the bundle's own `embedded.mobileprovision` (Entitlements →
  `com.apple.security.application-groups`) and from Info.plist `ALTAppGroups` (shortest first),
  then — only if none matched — a single provisioned group. The first one whose
  `containerURL(forSecurityApplicationGroupIdentifier:)` is non-nil wins. Reason: SideStore
  re-signs with a free Apple ID and renames the group to `<group>.<TEAMID>`. If no group opens
  (unsigned simulator build) fall back to Application Support/Handal (create dir). The app (not
  the widget) moves a fallback-folder `handal-data.json` into the group container the first time a
  group opens, never overwriting an existing group file (old file renamed
  `handal-data.migrated-<timestamp>.json`). `AppStore.sharesDataWithWidgets` exposes whether the
  group is in use; Manage › 정보 shows it as **위젯 연결**.
  CI (`.github/workflows/ipa.yml`) must fake-sign both binaries with the expanded group in their
  entitlements (ldid), otherwise SideStore registers no group. Base `CFBundleDisplayName` stays
  ASCII (`Handal`) because SideStore names App IDs from it; the Korean name comes from
  `ko.lproj/InfoPlist.strings` in App/ and Widgets/.
  `load() -> AppData` (missing file → `DefaultData.makeInitial()`; corrupt file → keep a copy
  `handal-data.corrupt-<timestamp>.json` and return defaults), `save(_:) throws` (atomic write,
  `JSONEncoder` with `.iso8601` dates, `.sortedKeys`), backup export to a temporary file named
  `한달-백업-yyyy-MM-dd.json`, import (decode, `ensureEssentials`, return `AppData`).
  Must be usable from the widget (read-only) and from tests (init with custom directory URL).
- `SampleData.make(now: Date) -> AppData`: realistic sample month relative to `now` — cards 국민카드
  (신용, orange, 실적 300,000), 신한카드 (체크, blue), 아빠카드 (신용, purple); recurring 넷플릭스 17,000
  (5일), ChatGPT Plus 29,000 (12일), 유튜브 뮤직 11,990 (15일), 통신비 55,000 (25일), 용돈 +500,000 (1일),
  알바비 +420,000 (10일); ~45 transactions spread across the previous 2 months and the current
  month up to today (식비/카페/교통/쇼핑…, realistic Korean titles like 스타벅스, 김밥천국, 쿠팡,
  올리브영, GS25, 지하철); installments 에어팟 359,000 3개월 (this month) and 노트북 1,290,000 6개월
  (started 3 months ago); events (팀 회의, 엄마 생신, 제주 여행 3 days, 동기 모임, 치과, 스터디 weekly,
  송년회 …) around the current month, among them a trip that is already over ("전주 여행", never before the 1st of this month)
  with four linked expenses; default budget 1,000,000. Must not include future-dated
  manual transactions beyond today.

---------------------------------------------------------------------------------------------------

## 5. App state — `App/State` (owner: F1; `Routes.swift` already written)

### `AppStore` (`@MainActor @Observable final class`)
Single source of truth. Holds `private(set) var data: AppData`, `private(set) var now: Date`,
`var toast: Toast?`, `var isLocked: Bool`. Must provide at least:

- Init `init(fileStore: DataFileStore = .shared)` → load, `ensureEssentials`, materialize
  recurring, persist if changed. `static let preview: AppStore` (in-memory, `SampleData`,
  never writes to disk).
- Lookups: `activePaymentMethods` (cash first, then sortOrder), `allPaymentMethods`,
  `paymentMethod(_ id: UUID?)`, `categories(for kind:includeArchived:)`, `category(_ id: UUID?)`,
  `transaction(_:)`, `event(_:)`, `rule(_:)`, `today: DayKey`, `currentMonth: MonthKey`, `settings`.
- Derived (cached per data version; cache is `@ObservationIgnored`): `ledger(for:)`,
  `budgetStatus(for:)`, `insights(for:)`, `monthlyTrend(endingAt:count:)`,
  `occurrencesByDay(in:)`, `occurrences(on:)`, `entries(on:)`, `holidays(on:)`,
  `holidaysByDay(in:)` (empty when `settings.showHolidays == false`),
  `installmentSummaries(in:)` (active installments with paid/remaining info),
  `recurringEntries(in:)`, `cardPerformance(for:in:)`, `suggestions(kind:matching:limit:)`
  (recent distinct title+amount+category+payment templates, most frequent/recent first),
  `search(_:)`, `upcomingOccurrences(limit:)`, `spending(for: EventOccurrence)`, `linkedOccurrence(for: UUID)`,
  `categoryComparisons(for:)`.
- `justAdded: Set<UUID>` — ids of the transactions saved a moment ago (emptied after 2.5 s); lists use it to show where a new
  row landed.
- Mutations (each: update `data`, bump version, save to disk, reload widgets, reschedule
  notifications debounced): `save(_ transaction:)` (insert or replace by id; sets `updatedAt`),
  `deleteTransaction(_ id:)` (materialized recurring → also add `recurringMonth` to the rule's
  `skippedMonths`; shows undo toast that fully restores), `payOffInstallment(_ id:in:)`,
  `save(_ event:)`, `deleteEvent(_:scope:occurrenceDay:)` (`EventEditScope` from Routes.swift:
  `.thisOccurrence` → add to `excludedDays`, `.thisAndFollowing` → set `repeatEnd` to the day
  before, `.all`), `detachOccurrence(eventID:day:edited:)` (exclude day + save edited copy as a new
  non-repeating event), `setLinkedTransactions(_:for:)` (replaces all links of one occurrence, one undo toast),
  `link(_:to:)` (one expense; nil unlinks). Every event edit keeps the links on the right occurrence, and undoing a delete
  restores them. `save(_ method:)`, `setArchived(_:paymentMethod:)`,
  `deletePaymentMethod(_:) -> Bool` (only when unused), `isPaymentMethodInUse(_:)`,
  `movePaymentMethods(fromOffsets:toOffset:)` (cards only), `save(_ category:)`,
  `deleteCategory(_:)` (archive if in use), `moveCategories(kind:fromOffsets:toOffset:)`,
  `save(_ rule:)` (then materialize), `deleteRule(_:removeRecordedTransactions:)`,
  `setRuleActive(_:_:)` (re-activating sets `startMonth` = current month so paused months are not
  backfilled), `skipRecurring(_:month:)`, `setDefaultBudget(_:)`, `setBudget(_:for:)` (nil clears
  override), `updateSettings(_ change: (inout AppSettings) -> Void)` (when only `calendarStyle` or `showEventNamesInCalendar` changed it just saves: caches,
  widgets and notifications stay as they are and only readers of `store.calendarStyle` are told, so the switch does not stutter), `refreshNow()` (date rollover,
  materialize, reload widgets), `exportBackupFile() throws -> URL`, `importBackup(from:) throws`,
  `loadSampleData()`, `eraseAllData()`.
- Toast: `showToast(_ message: String, systemImage: String? = nil, undo: (() -> Void)? = nil)`;
  auto-dismiss after ~3.5 s (cancel previous timer).
- Budget alert: after saving an expense in the current month, if `settings.budgetAlertsEnabled`
  and the month's spending first crosses 80 % or 100 % → toast ("이번 달 예산의 80%를 썼어요" /
  "이번 달 예산을 넘었어요") and remember the level in `settings.budgetAlertMarks`.

### `Toast` (`App/State/Toast.swift`)
`struct Toast: Identifiable, Equatable { let id: UUID; let message: String; let systemImage: String?; let undo: (() -> Void)?; let receipt: ToastReceipt? }`
(`==` compares id). With a `receipt` (a newly saved expense/income) the toast is a paper receipt
(`ReceiptToastView`).

### `AppRouter` (`@MainActor @Observable final class`)
`var tab: AppTab`, `var month: MonthKey` (displayed month, **shared** by Calendar and Ledger),
`var selectedDay: DayKey`, `var sheet: AppSheet?`, `private(set) var ledgerPage: LedgerPage` (change it with
`showLedgerPage(_:)`, without `withAnimation`: `LedgerPagePager` and `LedgerTabs` slide by themselves; the month is not touched;
the `ledger` deep link always opens 요약). An event tap
opens `detailSheet(for:)` = `.eventDetail(id:start:)`, not the editor. Functions: `present(_ sheet: AppSheet)`,
`quickAdd(_ kind: QuickAddKind, now: Date)` (date = selectedDay on Calendar tab; on Ledger tab:
today if month is current else the 1st of the displayed month; creates the proper
`AppSheet`), `showDay(_ day: DayKey)`, `goToToday(now:)`, `goTo(month:)`, `handle(url:)`.

Deep links (scheme **`handal`**): `handal://add/expense`, `handal://add/income`,
`handal://add/event`, `handal://add/quick`, `handal://day/2026-12-04`, `handal://calendar`, `handal://ledger`,
`handal://ledger/2026-12`, `handal://search`.

---------------------------------------------------------------------------------------------------

## 6. Services — `App/Services` (owner: F1)

- `NotificationService` (`@MainActor`): authorization request; `reschedule(using data: AppData, now:)`
  — keeps at most 60 pending, soonest first, and only removes or adds what changed: event alerts for the
  next 90 days (`EventAlert.fireDate`), recurring reminders (rules with `remindDayBefore`, when
  `settings.recurringRemindersEnabled`) at 20:00 the day before the due date
  ("내일 넷플릭스 17,000원이 나가요"). Identifier prefix `handal.`. Foreground presentation via a
  `UNUserNotificationCenterDelegate` returning `[.banner, .sound, .list]`.
- `AppLock` / biometrics helper: `LAContext` `.deviceOwnerAuthentication` (Face ID/Touch ID with
  passcode fallback), `localizedReason` "한달 잠금을 해제해요". `biometryName` ("Face ID"/"Touch ID"/"암호").
- `WidgetRefresher`: `WidgetCenter.shared.reloadAllTimelines()` (debounced ~0.3 s).
- `Haptics`: tiny wrappers (success, warning, selection, light impact) via UIKit generators — or
  prefer SwiftUI `.sensoryFeedback` in views.

---------------------------------------------------------------------------------------------------

## 7. Design system — `Shared/Design` + `App/Components` (owner: F2)

Direction (user decision 2026-12-26): **blend 머니차곡 and 돈업 with the cleanness of iOS and Toss**, in our own colors.
Shared by all four: the date once above the rows of a day (since 2026-12-29 a bold name with a small gray detail, see 8.3), every ledger row starts with a 30 pt icon place (`Theme.rowIconSize`; 40 → 36 → 30, user requests 2026-12-27 and 31; shop logos 15 % smaller than their place, `LedgerIcon.logoShare`), color only in the
icon, descriptions in plain gray text. Plain white canvas, dark blue-gray text, soft yellow as
the lead color (never mostly blue). The user's design v4.3 (2026-12-29) is applied on top: calmer colors, line icons without a
circle, three ledger pages. Where it differs from earlier wishes of the user, the earlier wish stays (section 10). The yellow duck is only the mascot: it appears beside the budget amount in 요약 and, as part of the logo, in the app icon (`ShellBrandMark` shows the same icon), nowhere else.
"iOS / Toss" only means clean and easy to use. The ledger is laid straight on the white page without
boxes (`.plainCards()`); settings and editors use soft gray cards. Nothing may look machine-made: no gradients,
glows, cream tones, landscape pictures or 3D category pictures (user request 2026-12-26). No boxes inside cards. The calendar
grid shows only events, expenses and income (no stickers or characters).

Tokens (`Theme`):
- accent (fill only, dark text on it) `#FFE08A` / `#FFD969`; `accentStrong` `#F3BC42` (lines, bars, rings);
  `accentText` `#7A5B16` / `#FFD969`; `accentDeep` `#B27A0C` (white text on it); `accentSoft` `#FFF3CC` / `#3A311A`.
- No blue in the ledger or calendar chrome (user request 2026-12-31: "파란색으로는 하지마"; the old blue for fixed expenses is gone). Income = red (`dangerText`, everywhere — 2026-12-22);
  expense = primary text; danger `#E5625A`, dangerText `#C9423D`; warning = systemOrange; success `#03B26C`.
- background `#FFFFFF` / `#111113`; card `#F6F7F9` / `#1C1C1E`; elevated `#F0F2F5` / `#2A2A2D`; track and separator `#E8EBEF`;
  text `#2C3440` / `#F2F4F7`, secondary `#656F7D` / `#A9B0BA`, tertiary `#878F9A` / `#7B828D`.
  Grays are cool or neutral, never yellowish: next to pure white warm grays made the page look off-white (user, 2026-12-26).
- Calendar: `weekend` gray `#818993` (Saturday), `holiday` `#B75A57` (Sunday and holidays; `dayNumberColor`, `weekdayLabelColor`), `today` coral circle `#E56B62` with white number
  (`textOnToday`), `selectedDay` pale yellow circle `#FFE394` with dark number (`textOnSelectedDay`).
- Ledger bars and lines: `budgetBar` yellow; over the budget **orange**, never the red of income: `budgetOver`, `overText`, `overSoft`,
  `overStrong` (widgets); `barFill`/`barTrack` yellow for payment methods and installment rounds; `flowLine`, `flowLast`, `flowOver` for the cumulative chart.
- `PaletteColor.line` = color of a line icon, `.slice` = pastel of a donut slice or ratio bar.
- Payment cards are flat printed portrait cards drawn in code (`CardPrint` patterns + colors, picked in `CardStylePicker`).
  Category icons are line drawings. The only pictures are the duck (`Shared/DuckPictures.xcassets`, also used by `DuckWidget`) and `BrandMark` (app only).
- `LineIcon` (user's design v4.3, 2026-12-29) draws a category as a round-ended line, 1.88 pt at 24 pt, no circle behind it. The
  stored category symbol stays an SF Symbol name; `LineIconArt.drawings` holds our own 24×24 drawings for the default
  categories and the most used ones ("M/L/C/Z" steps), every other symbol shows its SF outline version.
- `LedgerIcon(title:category:kind:size:isUpcoming:)` is the icon of every ledger row. When the title contains a known shop or
  service (`Brand.named(in:)`), its real App Store icon as a borderless circle (user requests 2026-12-26 and 27: "take the real
  one, do not redraw it"), otherwise the category's `LineIcon`.
  Still to come (예정) → dashed circle. `BrandMark` fits an app icon to the circle:
  `logo` = plain white or black paper removed, logo on a pale tint of its own color (YouTube, 맥도날드); `wide` = artwork that
  reaches the edges with white around it, only the white removed (쿠팡); `whole` = the paper color is the brand color, icon
  clipped to the full circle (메가커피, CU; also white logos on black such as 무신사). Black logos turn white in dark mode, logos
  with black or navy parts keep white paper there. `Brand.exact` holds short names that only count as a separate word
  ("메가", "배라"). The category lists (분석, category picker, settings) use
  `CategoryIcon`: `.line` = the same line icon, `.selected` = the picked one, with a pale circle behind it.
  `Brand.all` = about 250 places: `apps` (App Store number; `country` is kr, or us/jp when there is no Korean app) and
  `sites` (no app: a logo picture on the shop's own website over https, squared up by `BrandMarkMaker.squared`).
  `BrandIconStore` fetches all of them at once (never only what the user bought; logos of shops found in the records are cut out
  in the background before they show, so a list never stops for it), with a user agent that does not name this
  app, and keeps the pictures in Caches for 30 days. Company pictures are never committed to this public repository. Offline →
  category icon. Never used in the main month calendar (only the subscription calendar shows icons).
- Radius: card 22, inner 14, chip capsule. Spacing scale 4/8/12/16/20/24/32. Card padding 20.
- Typography: system SF Pro (rounded digits only inside calendar cells). **Two amount sizes, 18 for sums and 15 for one record** (user requests 2026-12-23
  and 31: "숫자의 크기를 좀 많이 줄이고"): `heroAmountSize` 18 (수입·지출 of the month, budget, windows of a card or category), `sectionAmountSize` 18
  (sum at the right end of a title, a step larger than the date beside it: user's picture 2026-12-31), `rowAmountSize` 15 (one row). Card title 17, body 15–16, caption 12–13.
- **One layout for every list** (user request 2026-12-31: "정보 배치의 통일성"): title or date bold on the left, a small gray "2건" beside it, the sum at the
  right end as "총 126,000원", bold and **without a sign** (`TotalAmountLabel`, `SectionTotalHeader`, `DaySummaryHeader`). Single records are thin
  (regular), a little paler (`Theme.recordAmount`) and **with** their sign (`RecordAmountLabel`), so a sum is never read as one more record. A sum of a single record is not written at all. Sums per card or category
  are semibold without a sign. 수입 always comes before 지출 (left or above), same size, called just "수입" and "지출".
- Motion (user request 2026-12-29: like an iPhone app, not flat, not too much) — only the constants in `App/Components/Motion.swift`:
  `press` / `bounce` (buttons shrink under the finger and spring back once), `settle` (rows and pages coming in), `grow` (bars and
  charts fill once, on first appearance, through `GrowingIn`; on a ledger page built off screen they wait until the user gets
  there — `\.isPageOnScreen`, set by `LedgerPagePager`). `.pops(on:)` for a newly picked icon or chip, `.sideStep` when
  the ledger goes to another month, `.dropIn` for a new row, which also glows pale yellow for a moment (`store.justAdded`). Nothing loops
  except the duck, nothing overshoots more than once, and with Reduce Motion nothing moves or scales.
  What leaves gets out of the way fast (`.quickFade`) so two pages of text never overlap for long. Editors close first and save
  right after (`EditorClosing.close(dismiss) { … }`): saving recalculates the calendar and the ledger, and doing that first made the
  sheet hang for a beat after the tap.
  `contentTransition(.numericText(value:))` for amounts; sensory feedback on save (success), delete (warning), month change
  (selection).

Files:
- `Shared/Design/Theme.swift` — `Theme` colors/radii/spacing (+ `Color(hex:)`, light/dark dynamic
  color helper via `UIColor { traits in … }`).
- `Shared/Design/PaletteColor+Style.swift` — `PaletteColor.color`, `.softFill` (≈ 16–18 % tint,
  readable in dark mode), `.onSoft` (legible text color on softFill: darker in light mode,
  lighter in dark mode; yellow/mint must stay readable).
- `Shared/Design/Format.swift` — `WonFormat`: `full(_:) "12,000원"`, `number(_:) "12,000"`,
  `signed(_:kind:) "-12,000원" / "+500,000원"`, `compact(_:)` for tight spaces:
  `< 10,000 → "8,000"`; `< 1,000,000 → "1.2만"` (one decimal, trailing ".0" removed);
  `< 100,000,000 → "125만"` (no decimal, grouping, e.g. "1,250만"); `≥ 1억 → "1.2억"`;
  negative values keep the sign. `DateText`: `monthTitle(_ m: MonthKey) "2026년 12월"`,
  `monthShort "12월"`, `dayTitle(_ d: DayKey) "12월 4일 금요일"`, `dayShort "4일 (금)"`,
  `weekdaySymbol(1...7) "일"…"토"`, `time(_ date:) "오후 2:00"`, `relativeDay(_:today:)`
  ("오늘", "내일", "어제", else "12.8 (화)").
- `Shared/Design/Glass.swift` — `View.floatingSurface(in shape:)` style helper: on iOS 26 with the
  Xcode 26 toolchain uses Liquid Glass, otherwise `.regularMaterial` + hairline stroke. Guard with
  `#if compiler(>=6.2)` and `if #available(iOS 26.0, *)`. Use only the canonical forms
  `.glassEffect(.regular.interactive(), in: shape)` / `.glassEffect(.regular.tint(color).interactive(), in: shape)`.
- `App/Components/*` — reusable views, all pure (inputs are plain values/closures; they must NOT
  depend on `AppStore`/`AppRouter`):
  - `Card` container (+ `CardHeader` title/subtitle/trailing action "전체보기 ›").
  - `AmountText` (amount, kind, size/weight, pending style, numeric transition, single line,
    `minimumScaleFactor`).
  - `CategoryIcon` (line icon in the category color, see `LineIcon` above; `.selected` = the picked one in the category grid), `PaymentMethodIcon` (mini
    card-shaped colored rectangle with kind glyph; cash = `CashMark`, two overlapping green bills — user request 2026-12-27).
  - `TransactionRow(entry: LedgerEntry, category: LedgerCategory?, paymentMethod: PaymentMethod?)`
    — icon, title (fallback category name, then "지출"/"수입"), subtitle
    ("카페 · 국민카드 · 할부 1/3" / "고정" / "예정" badge; one paragraph that wraps only after " · "
    (pieces never split) up to 2 lines, then middle-truncates so "할부 1/3 · 고정" stays), right-aligned
    signed amount; pending =
    secondary colors; income amount in red (`Theme.income`). `showsPendingBadge: false` inside an
    "예정" group.
  - `EventRow(occurrence: EventOccurrence, day: DayKey?)` — color bar, title, time range
    ("하루 종일" / "오후 2:00 – 3:00" / multi-day "12.10 – 12.12"). Never the place; a stored place shows only in the event window.
  - `ProgressBar(progress:tint:)`, `RingGauge`.
  - `ChipButton` / selectable chip, `SegmentedPicker` (pill style, 2–3 items).
  - `MonthBar(month:dayTitle:onTitleTap:onAdd:)` — the top line of calendar **and** ledger (user's picture 2026-12-31): the month pill
    (`MonthSwitcher`), search, yellow +. Reads the store for its bounds. `MonthTotalsRow(MonthMoney(ledger))` — 수입 left, 지출 from the
    middle; right under the bar in the calendar, first thing in 요약, and in 고정 지출·수입.
  - `HeaderAddButton(dayTitle:diameter:onSelect:)` — yellow circle with a plus, `Menu` with 빠른 입력 / 지출 입력 / 수입 입력 / 일정 추가
    (`menuOrder(.fixed)`), haptic. **The only add button**: in the calendar it writes on the picked day, and the menu says so ("12월 29일에 추가");
    in the day window it stands beside ✕. No floating button (it covered amounts — 2026-12-22) and no "+ 추가" beside the date (2026-12-31).
    Circles are 34 pt (`GlyphCircleButton.headerDiameter`), 32 in sheets; both draw their own thin round-ended line (`HeaderGlyph`).
  - `SectionTotalHeader(_:count:total:)` / `(_:total:) { detail }` — title, small gray detail, "총 …" at the right end.
  - `SmallSwitchStyle` — 34×20 yellow switch beside other small buttons.
  - `ToastView(message:systemImage:onUndo:)` — capsule, floating surface, "되돌리기" button.
  - `MonthSwitcher(month:bounds:givesFeedback:onTitleTap:)` — the white month pill ‹ 2026년 12월 › (36 high, 44 to touch, fills the width,
    title always in the middle). The same everywhere: both tabs, card and category windows, editors.
  - `View.shrinksOnlyIfNeeded(_:)` — one-line text at full size, scaled down only when it can't fit.
  - `MonthPickerSheet(month: Binding<MonthKey>)` — year/month wheel pickers + "이번 달" + "완료". The calendar passes
    `isAwayFromToday:` and `onCurrentMonth:`, so there "이번 달" also picks today.
  - `MonthPager` — the months of the **calendar**, turned by a sideways swipe. The ledger does not use it any more: there a
    swipe moves between 요약 / 내역 / 분석 (`LedgerPagePager` in `App/Features/Ledger`, user request 2026-12-29).
  - `EmptyStateView(symbol:title:message:)`.
  - `ColorSwatchPicker(selection: Binding<PaletteColor>)`, `SymbolPicker(selection: Binding<String>, tint:)`
    with a curated list of ~48 SF Symbols that exist on iOS 17 (verify names carefully).
  - `SettingsIcon(symbol:color:)` — Settings-app style rounded-square icon for list rows.
  - `PendingBadge`, `TagLabel` (small capsule tag like "할부 1/3", "고정", "예정", "보관됨").

### 7.1 What F2 actually built (read the files for exact signatures)

- **`RingGauge` and `ProgressBar` (+ `RoundStepsBar`) now live in `Shared/Design/`**, so the widget
  extension can use them too.
- Extra tokens: `Theme.successText` / `Theme.warningText` / `Theme.dangerText` (use these for *small
  text*; `success` / `warning` / `danger` are for shapes, icons and big bold numbers), `Theme.rowTextInset` (42, separator inset after a 30 pt icon),
  `PaletteColor.glyph` (icon color on `softFill`), `PaletteColor.solidFill` / `onSolid` (card faces).
- Extra components (adopt them — they are the polish):
  `RowPressButtonStyle` (tap highlight for rows inside cards), `SoftPressButtonStyle`,
  `FilledActionButtonStyle` (50 pt full-width CTA; gray fill + gray text when disabled), `JumpToTodayButton` ("이번 달" capsule in the
  detail screens and month picker; not in the two tab headers — user requests 2026-12-29 and 31),
  `GlyphCircleButton` (round icon button on one gray circle; `.header` = the one in the calendar and ledger headers),
  `InsetHairline(leadingInset:)` (separator between rows in a card), `NoticeCallout` (soft info box,
  5 tones), `KeyFigureTile` (flat metric column for search and fixed-expense totals; lay out with `Grid`; no
  background, because cards do not hold inner boxes), `PaymentCardFace` (card preview),
  `LegendSwatch` (chart legend), `DaySummaryHeader(day:today:total:)` (bold "오늘" + small gray "12월 28일 · 지출 2건"; at the right
  end "총 126,000원" = `DayTotalLabel`; a day with both kinds gets two lines, 수입 and 지출; built on `ListGroupTitle`, user's picture 2026-12-31),
  `EmptyStateView(isCompact: true)` for empty sections in sheets/cards, `MonthSwitcher(bounds:)`.
- `TransactionRow(..., showsDate:, showsCategoryName:)`, `CardHeader(title:subtitle:trailingText:actionTitle:action:)`.

---------------------------------------------------------------------------------------------------

## 8. Screens (owners: WF2 agents)

General: every screen sits on `Theme.background` (the calendar tab: `Theme.calendarBackground`);
cards use `Card`, and do not nest another filled box inside a card just for text (user request
2026-12-23: clean UI). Navigation titles use
inline or custom large headers as specified. Sheets: `.presentationDragIndicator(.visible)`,
rounded corners default. All lists support swipe actions where items are editable.

### 8.0 Integration contract (the six WF2 owners build in parallel — these names are binding)

Every view below is `struct … : View`, `internal`, and reads `AppStore` / `AppRouter` from the
environment itself (`@Environment(AppStore.self) private var store`). Inits take **exactly** these
parameters (extra parameters only with default values):

| Owner | Type | Init | Notes |
|---|---|---|---|
| W0 | `HandalApp` | — | `@main` |
| W0 | `RootView` | `RootView()` | tabs, global sheet, toast, lock, privacy cover, onboarding |
| W0 | `ShellTabBar` | `ShellTabBar(selection: AppTab, bottomGap: CGFloat, onSelect: (AppTab) -> Void)` | our own tab bar (8.1); screens under it use `.clearsTabBar()` |
| W0 | `AppSheetView` | `AppSheetView(sheet: AppSheet)` | **the one switch** from `AppSheet` to a view: `.transaction(m)` → `TransactionEditorView(mode: m)`, `.event(m)` → `EventEditorView(mode: m)`, `.recurring(m)` → `RecurringRuleEditorView(mode: m)`, `.day(d)` → `DayDetailSheet(day: d)`, `.search` → `SearchView()`. Used by RootView **and** by any screen that presents a nested sheet. |
| W0 | `View.toastOverlay()` | `extension View { func toastOverlay(bottomPadding: CGFloat = 12) -> some View }` (+ private modifier) in `App/Features/Shell/` | shows `store.toast` with `ToastView` (undo → `store.performUndo(of:)`, auto-dismiss handled by the store). RootView uses it above the tab bar; **every sheet that can delete or save in place** (DayDetailSheet, SearchView, and any sheet with nested editors) applies `.toastOverlay()` too, because RootView's toast is hidden under a sheet. |
| W0 | `OnboardingView` | `OnboardingView()` | |
| W0 | `SearchView` | `SearchView()` | owns its `NavigationStack` |
| W0 | `LockScreenView` | `LockScreenView()` | |
| W1 | `CalendarScreen` | `CalendarScreen()` | tab root, owns its header (no NavigationStack title) |
| W1 | `DayDetailSheet` | `DayDetailSheet(day: DayKey)` | sets its own detents |
| — | `EventDetailView` | `EventDetailView(eventID: UUID, start: Date)` | `.eventDetail`; when, where and what was spent on it, "수정" → editor |
| — | `EventExpensePickerView` | `EventExpensePickerView(eventID: UUID, start: Date)` | `.linkExpenses`; pick many expenses, saved only by the button at the bottom |
| — | `ExpenseEventPickerView` | `ExpenseEventPickerView(transactionID: UUID)` | `.linkEvent`; pick the event of one expense |
| W2 | `LedgerScreen` | `LedgerScreen()` | tab root, owns its `NavigationStack` |
| W2 | `CategoryDetailView` | `CategoryDetailView(categoryID: UUID?, kind: TransactionKind, month: MonthKey)` | pushed; nil = 미분류 |
| W2 | `PaymentMethodDetailView` | `PaymentMethodDetailView(methodID: UUID, month: MonthKey)` | pushed |
| W3 | `TransactionEditorView` | `TransactionEditorView(mode: TransactionEditorMode)` | |
| W3 | `EventEditorView` | `EventEditorView(mode: EventEditorMode)` | |
| W3 | `RecurringRuleEditorView` | `RecurringRuleEditorView(mode: RecurringEditorMode)` | |
| W3 | `PaymentMethodEditorView` | `PaymentMethodEditorView(methodID: UUID?)` | nil = new card |
| W3 | `CategoryEditorView` | `CategoryEditorView(categoryID: UUID?, kind: TransactionKind)` | nil = new |
| W3 | `AmountKeypad` | `AmountKeypad(amount: Binding<Won>, maxAmount: Won = 999_999_999)` | keypad only (1–9, 00, 0, ⌫; long-press ⌫ clears) |
| W3 | `AmountInputSheet` | `AmountInputSheet(title: String, message: String? = nil, initialAmount: Won = 0, confirmTitle: String = "저장", allowsZero: Bool = true, onSave: @escaping (Won) -> Void)` | small sheet: title, big amount, quick chips, `AmountKeypad`, confirm button; sets its own detents; dismisses itself after `onSave` |
| W4 | `ManageScreen` | `ManageScreen()` | tab root, owns its `NavigationStack` |
| W4 | `BudgetSettingsView`, `PaymentMethodsView`, `RecurringRulesView`, `CategoriesView` | `()` | pushed from ManageScreen |
| W6 | `HandalWidgetsBundle` | — | `@main` in the widget target |

Rules that make the pieces fit:
- **Every editor / sheet view is self-contained**: it wraps its own content in `NavigationStack`,
  puts 취소/저장 (or 닫기) in its own toolbar, sets its own `.presentationDetents` /
  `.presentationDragIndicator(.visible)`, and closes with `@Environment(\.dismiss)`. Callers only write
  `.sheet(item: $x) { AppSheetView(sheet: $0) }` or `.sheet(isPresented:) { SomeEditor(...) }`.
- **Global sheets** go through `router.present(...)` / `router.quickAdd(...)` /
  `router.present(entry:)` / `router.present(occurrence:)` (RootView shows `router.sheet`).
- **From inside a sheet** (day sheet, search, an editor) never touch `router.sheet` — that would
  replace the sheet you are in. Keep `@State private var nestedSheet: AppSheet?` and
  `.sheet(item: $nestedSheet) { AppSheetView(sheet: $0) }`; build the value with
  `AppRouter.editorSheet(for: entry)` / `AppRouter.editorSheet(for: occurrence)` /
  `AppRouter.createSheet(for: kind, date:)`.
- Amount entry outside the transaction editor (budget CTA in Ledger, budget settings, recurring
  amount if wanted) uses `AmountInputSheet`; onboarding's budget page may embed `AmountKeypad`.
- Helper types: prefer `private`. Any non-private helper must start with the owner prefix
  (`Shell…`, `Cal…`, `Ledger…`, `Editor…`, `Manage…`; widget target `Widget…`). Before naming any
  type (private included), grep the project to make sure no other type has that name — a private
  type that shares a name with an internal one causes "ambiguous for type lookup".
- Haptics: `Haptics.success()` after saves, `Haptics.warning()` before destructive confirms,
  `Haptics.selection()` on month/segment changes (or `.sensoryFeedback`). App target only.

### 8.0.1 Deep links vs. open screens (added after verification)

- `HandalApp.handleDeepLink(_:)` is the only entry point for `handal://` links (widgets,
  notification taps, and the Lock Screen / Control Center button through `OpenRequest`). Order: ignore while onboarding is showing → if `router.hasUnsavedEditor`,
  keep the editor and show the toast "작성 중인 내용이 있어요…" → if a tab screen has its own sheet
  or dialog up (`ShellPresentationProbe.hasPresentedScreen` while `router.sheet == nil`), call
  `router.closeLocalSheets()`, poll every 50 ms (at most 1.5 s) until it is gone, re-check for an
  unsaved editor, then `router.handle(url:)`; if a local screen is still up, clear `router.sheet`
  so no unpresentable value stays set. Each link takes a serial (`router.beginDeepLink()`); a
  newer link, or a sheet the user opened during the wait, cancels a pending one. Every editor
  sheet has `.toastOverlay()` so the "작성 중인 내용이 있어요" toast shows on it (not when an
  `AmountInputSheet` is on top of the editor).
- Every view that presents its own `.sheet` / `.confirmationDialog` / `.alert` / `.fileImporter`
  on a tab screen adds `.shellClosesLocalSheets { … }` that resets those states.
- Editors report unsaved changes through `editorDiscardGuard(isDirty:onCancel:)`, which calls
  `router.setEditor(_:isDirty:)`; no editor talks to the router about this directly. The same guard
  asks "작성 중인 내용이 있어요" both for "취소" and for pulling the sheet down
  (`EditorDismissAttemptObserver`; `interactiveDismissDisabled` alone gives no feedback).
- One place for the main action: every editor sheet has "취소" at the top left and one big
  `EditorSaveBar` at the bottom ("저장", or "일정 추가" / "카드 추가" / "카테고리 추가" for new ones); it
  sits right above the keyboard and hides while a field with a keyboard "완료" button is focused.
  Content fades out just above the bar.
  View-only sheets close with ✕ / "닫기" at the top right.
- Amount step: while the keypad is up, the 지출·수입 and 고정 지출·수입 editors show only the amount
  on one plain `Theme.card` page; every other card is hidden, so the keypad never covers anything.
  "다음" (off at 0원) slides the keypad away and the cards rise in (`EditorAmountStep`). Tapping the
  amount (pencil) goes back. The "1만 2,000원" reading line shows only while typing.
- One-line text that shares a row or card with other text uses `.shrinksOnlyIfNeeded(_:)`, not
  `minimumScaleFactor` alone (SwiftUI draws it smaller even when there is room); amounts use `keepsSize`.
  Exception: the first text of a `List` row, because the row separator lines up with it.
- Attach each `.confirmationDialog` to the button or row that opens it (iOS 26 shows it there), never
  to a whole list. Editors pass `isHidden: isClosing` to `.toastOverlay` so the toast is not shown
  twice while the sheet slides down. Saving an unchanged edit just closes.
- `AppStore.payOffInstallment` in the current month folds a newly crossed 80 % / 100 % budget
  alert into its undo toast (`takeBudgetAlert()`), so the undo button is never lost.

### 8.1 Shell — `App/HandalApp.swift`, `App/RootView.swift`, Onboarding, Search, Lock (owner W0)
- `@main struct HandalApp`: creates `AppStore`, `AppRouter`; injects; `onOpenURL` →
  `router.handle(url:)`; `scenePhase` active → `store.refreshNow()`; day change
  (`.NSCalendarDayChanged`) → `refreshNow()`. Sets notification delegate.
- `RootView`: `TabView(selection:)` for 캘린더 / 가계부 / 설정 with the **system tab bar hidden** and `ShellTabBar` drawn over it
  (user's picture, user request 2026-12-29): a white capsule, 58 pt high, 38 pt from both sides, 25 pt above the screen edge
  (10 pt on phones without a home indicator), with a faint shadow; rows that scroll behind it fade into the page color. Line icons drawn on the same 24×24 grid as `LineIcon`
  (calendar, wallet, gear — `ShellTabIconArt`), 11 pt labels; the picked tab sits on a pale yellow pill (`Theme.accentSoft`) in brown
  (`Theme.accentText`) and the pill slides when another tab is tapped. It is always there, also on pushed screens, and does not
  move up with the keyboard.
  Every screen under it needs `.clearsTabBar()` (hides the system bar, leaves room for ours): on `CalendarScreen`, and **inside**
  the `NavigationStack` of the ledger and the settings on the first screen and on every pushed one. The height comes from
  `ShellTabBarLayout.clearance`, passed down as `\.shellTabBarClearance`.
  Taps go through `ShellTabSelection`: tapping the open tab again goes back to today in 캘린더, like the iPhone calendar (2026-12-29,
  in place of the "오늘" capsule), and closes the pushed screens in 가계부 and 설정 (`router.returnToFirstScreen()`).
  Global `.sheet(item: $router.sheet)` (in its own modifier `ShellGlobalSheet`, so opening one does not
  read the tabs again) presenting the editors / day sheet / search per `AppSheet`. Toast overlay (bottom, above tab
  bar). Privacy cover when `scenePhase != .active` and lock enabled (blurred logo screen).
  `LockScreenView` overlay when `store.isLocked`. Onboarding `fullScreenCover` when
  `!settings.hasCompletedOnboarding`.
- Onboarding (3 short pages, skippable): welcome with 3 feature rows + "시작하기" and secondary
  "예시 데이터로 둘러볼게요" (loads sample data, finishes); monthly budget input (quick chips
  50만/100만/150만/200만 + keypad/TextField) with "나중에 할게요"; register cards (suggestion
  chips 국민카드, 신한카드, 삼성카드, 현대카드, 카카오뱅크, 토스뱅크, 아빠카드, 엄마카드; choose
  신용/체크; list of added) → "완료".
- `SearchView`: `NavigationStack` + `.searchable` (prompt "내역이나 일정을 검색해요"), recent-free;
  before typing it shows only example chips and one hint line, so nothing hides under the keyboard;
  results grouped 내역 / 일정 with rows; tap → editor sheet (nested `.sheet`).
- `LockScreenView`: app icon-like symbol, "한달이 잠겨 있어요", button "<biometry>로 잠금 해제".
- Screenshot mode (`App/Features/Shell/ShellScreenshotMode.swift`, **DEBUG only**): launch
  arguments `-HandalScreenshot <scene>` (`ScreenshotMode.Scene` raw values) and
  `-HandalScreenshotPage <n>`. `HandalApp` then uses `AppStore.screenshot(showsOnboarding:)`
  (sample data, preview store: no disk writes, widgets or notifications, lock off), and
  `handalScreenshotStage` sets the tab, presents the scene's `AppSheet`, or scrolls the largest
  vertical scroll view down n screens. `ManageScreen` starts its `NavigationPath` at the scene's
  `ManageRoute`. Ledger scenes choose the page (`Scene.ledgerPage`), `calendarSingle` a day with one entry, `calendarOneLinked` / `dayOneLinked` / `eventDetailSingle` keep one linked expense, and `calendarDay` the day of the sample trip
  (`calendarStack` / `calendarList` are not captured any more: the calendar has one look).
  `.github/workflows/screenshots.yml` drives it on an iPhone simulator (light + dark, TZ Asia/Seoul, ko locale), drops pages identical to the previous one, and force-pushes a
  `README.md` gallery to the `screenshots` branch. Scene names there must match the enum.

### 8.2 Calendar — `App/Features/Calendar/*` (owner W1)
- Header (user's picture, 2026-12-31): `MonthBar`, `MonthTotalsRow` (when `settings.showAmountsInCalendar`), then small buttons: 월 · 주
  (`router.calendarScope`), 구독 (opens the subscription calendar), 일정명 표시 (`settings.showEventNamesInCalendar`, off at first).
- **주** (`CalWeekPage`): one row of the same grid, paged by week, with the same day panel below. Swiping keeps the weekday. `CalWeekRange` holds the range.
- **No "오늘" capsule** (user request 2026-12-29). Back to today: tap the 캘린더 tab again, or "이번 달" in the month picker
  (`CalToday.show`). Both also select today, not only the month.
- Weekday row 일…토 (Sunday red, Saturday gray; honors `settings.weekStartsOnMonday`).
- One look: **상세형**. The menu for 스택형 / 목록 was taken out on 2026-12-29 and must not come back (see the comment on
  `CalendarScreen`); a phone on which one of them was picked shows 상세형 too. `CalMonthPage` can still draw all three.
- Month pager: horizontal paging `ScrollView` + `LazyHStack` inside a `GeometryReader`; each page
  is framed to the measured slot size (not `containerRelativeFrame`, whose vertical size followed
  the tab bar's safe area on iOS 26 and pushed the first week out of view),
  `.scrollTargetBehavior(.paging)`, `.scrollPosition(id:anchor: .center)` bound to a month index
  (range current ± 120 months). Programmatic jumps use `scrollTo(anchor: .top)` so the page top
  always sits under the weekday row; the card's bottom inset is padding outside the pager so the
  scroll view never touches the safe area. Sync with `router.month` both ways. Selection haptic on
  change. Only the calendar uses `MonthPager` (the ledger has `LedgerPagePager`, 8.3). While `router.sheet` is up the pager keeps
  only the month on screen and builds its neighbours again after the sheet has gone (0.65 s after a button, at once after a pull): opening or closing any sheet lays out everything behind it again, so every
  kept month made sheets slower. A neighbour therefore starts at its top again; a month change under a sheet fades in, it does not slide.
- Look: white page, **no lines between weeks**; number and events stacked from the top of each cell, amounts at its bottom. No icons, stickers or duck in
  the calendar: only 일정·지출·수입.
- Each month page scrolls vertically. **Every week has the same height**, whatever is in it (user request 2026-12-31, `CalPageLayout.rowHeight`): with names
  two titles + "외 2건" + one amount (96 pt), without names dots + two amounts (72 pt). Only days of the month are drawn. Under the grid `CalDayPanel`
  shows the picked day: "12월 29일 ›  지출 2건 ⟷ 총 126,000원", its events and entries. The sum is there **only when two or more of a kind were
  recorded** (user request 2026-12-30). Same rule and look as 내역 (`LedgerDayTotal`), but 예정 rows count too, because they are listed right there.
  The same amount is never written twice (user request 2026-12-30): an event whose only linked expense is listed on that page says just "지출 1건",
  without bar or amount (`EventSpending.repeatsOnlyAmount`; also in the day window). No 오늘/내일/D-n beside the date (user request 2026-12-31).
- Sizes follow the iPhone Calendar app, measured from pictures (user request 2026-12-27): there the event chip is
  16 high, 3 apart, 11 pt semibold, the day number 18, the today circle 39. Ours has amount lines at the bottom of the
  cell, and the user found the numbers too large (2026-12-29, again 2026-12-31: "larger than the weekday letters looks odd").
  Now 12 pt, about as tall as the 11 pt weekday letters, in the month grid and in the subscription calendar.
- Day cell: day number (12 pt, regular weight like the iPhone calendar; semibold only for today
  and the selected day — `CalDayBadge`, 2026-12-29) on a 20 pt line, over a 22 pt circle — today = coral + white number;
  selected = pale yellow + dark number (user's design v4.3, 2026-12-29; today and selected at once = coral with a thin yellow
  ring); Saturday gray, Sunday and holidays red. **일정명 표시 off**: up to four 5 pt dots in the event colors. **On**: chips 15 high, 2 apart, 11 pt
  (`PaletteColor.eventFill`/`.eventText`: pale like the iPhone calendar, never solid colors — "너무 진해"), always **one line** (the end fades out),
  at most **two titles** (`titleLimit`), then "외 N건" (user request 2026-12-31, replaces the two-line titles). Multi-day occurrences render as
  continuous bars across the week row: lane assignment per week so the same event keeps the same vertical lane; title only on the first visible
  segment of each week; rounded only at real ends. The widgets still wrap long titles: `CalLayoutBuilder.resolve(titleLimit:wrapsLongTitles:)`.
  At the bottom of the cell: income ("+50만", red), then expense (compact, 11 pt, gray) when `settings.showAmountsInCalendar`.
- Events with the same title and color on consecutive days are joined into one bar, like a multi-day event in
  the iPhone calendar, also across weeks and months (`CalSpanJoining`; drawing only, user request 2026-12-25).
- Tap a day → `router.selectedDay = day`, shown in the panel under the grid; tap the same day again (or the panel header, or long
  press → 이 날 자세히 보기) → the day window (`.day(day)`). Long-press → context menu
  (일정 추가 / 지출 입력 / 수입 입력).
- Add menu in the header (`HeaderAddButton` — not a floating button, so it never covers
  date cells) → `router.quickAdd`.
- An event tap opens `EventDetailView` (`App/Features/Events`): title, time, place, repeat, alert, memo, then "이 일정에 쓴 돈" —
  count, total, a bar split by category and one row per linked expense (with a single one only that row, no total and no bar; tap → its editor; unlink by swipe or long press, the
  expense stays). "수정" → `EventEditorView`. Expenses are linked there with `EventExpensePickerView` (count and total change while
  picking, nothing is saved before the button) or from the expense side with `ExpenseEventPickerView`. A linked total uses only
  linked expenses, a day total only that day's records; the two are never added up.
- `DayDetailSheet(day: DayKey)`: detents `.medium, .large`. Header "12월 4일 금요일" with ‹ › right beside it, then the yellow + and close at the
  right end. Under the date: "지출 2건 ⟷ 총 126,000원" when two or more were recorded (same rule as the panel), the
  year when it is not this year, holiday names. No 오늘/내일/D-n (user request 2026-12-31). The list is just rows, without group pills:
  events (tap → event window), then expenses, then incomes (tap → transaction editor / recurring editor for virtual rows; swipe
  delete with confirmation where needed). An empty day says "이 날은 아직 비어 있어요". No boxes, no duck, no bottom bar. Editors open
  via nested `.sheet`.

### 8.3 Ledger — `App/Features/Ledger/*` (owner W2)
`LedgerScreen`: `NavigationStack`; `MonthBar` (the same line as in the calendar), then `LedgerTabs` (요약 · 내역 · 분석: text only, the picked one
bold brown, no underline — user's picture 2026-12-31).
**A sideways swipe moves between 요약, 내역 and 분석, never to another month** (user request 2026-12-29: "제일 중요한 거").
`LedgerPagePager` holds the three pages of one month side by side; the page follows the finger, a tap on a tab slides
the same way, and at both ends it bounces back. The month changes only with ‹ › and the month picker; tapping the 가계부 tab again goes back to this month: the shown page
of the new month steps in from the side it comes from. Each page is a `LedgerMonthPage` with its own scroll view. Within a month
every page keeps its scroll place (`LedgerScrollMemory`), another month starts at the top; "N건 더 보기" in 요약
always opens 내역 at the top, because it promises today's rows; the page and the 내역 filter stay when
the month changes. Against lag it works like `MonthPager`: the hidden pages are built one by one while the finger rests, and are
dropped while a sheet is up or after a change. Everything lies on the white page without boxes or lines; sections are separated only by
the same space (`Theme.sectionSpacing`).

**요약** (`LedgerSummaryPage`), top to bottom:
1. **수입 · 지출** (`MonthTotalsRow`), as in the calendar. Future month: the amounts already planned, in a pale color, with one line saying so. The
   comparison with last month moved to 누적 지출 in 분석.
2. **예산** (`LedgerBudgetSection`; tap anywhere → budget sheet): share used ("116.7% 사용"), 남은 / 초과 amount, bar, budget
   amount. Over budget the whole bar is what was spent, the 100 % mark sits at budget ÷ spent, and the part after it is orange.
   Exactly 100 % is not over. One status line under the bar, never a month-end projection (user decision 2026-12-05), and **no
   line at all once the budget is passed** ("남은 3일은 꼭 필요한 곳에만 써 봐요" is gone, user request 2026-12-29; `LedgerBudgetNote`
   returns nil, for past and coming months too). No budget → "예산을 정하면 얼마나 남았는지 보여 드려요". This is the only place with
   the duck inside the app (outside: `DuckWidget`, section 9). It walks to the right of the text and stands on a ground line above
   the bar, level with the 남은 / 초과 amount, with a faint shadow; it no longer touches the bar. Size and place are measured from
   the user's picture (user request 2026-12-29, `LedgerDuckSize`): 74 pt tall standing (it was 64), about 120 pt wide lying down. The
   duck does not add to the height of the section, and hops low because the income amount is right above it. With text larger
   than the default size it goes below the text. It has four looks by the share of the budget spent (user's drawings and request
   2026-12-28): 0–49 % calm (blinks, looks around, flaps), 50–79 % round belly (pats it), 80–100 % tired (pants and sweats),
   over 100 % faints: staggers at the end of the bar and falls on its back. It walks through
   the looks on its way (a small squash hides each change). `DuckMotion` works out one pose per frame, `StandingDuck` draws
   the parts cut by `docs/make_duck.py` from `docs/duck-stages.webp`. With Reduce Motion it stands (or lies) still. It also
   stops while it is scrolled away, on another tab, ledger page or month, or behind a full-height sheet (it then walks after the sheet closed).
3. **오늘 지출** (`LedgerTodayCard`, current month only): "오늘 지출 2건 ⟷ 총 10,900원" and up to three rows of today, then "N건 더 보기" → 내역.
4. **결제수단별 지출** (`LedgerSpendingSection`): biggest first, small card picture (cash = the bills), name with its share, amount,
   thin bar without a track. Cards with a 실적 target are shown even at 0원; more than 4 → 3 + "그 외 N곳", which opens in place. Tap →
   `AppSheet.paymentMethod(id:month:)`. Below it, small: 예정 지출 and 예정 수입 ("10일에 알바비 420,000원이 들어올 예정이에요").
5. **고정 지출·수입** (`LedgerRecurringCard`): `MonthTotalsRow` (수입, 지출) with a thin bar split by amount: income red, expense yellow (user
   request 2026-12-31, no blue). 예정 items first, 3 rows then "더 보기". Rows: rule name, "매달 N일", then only what is not simply recorded ("3일 뒤",
   "건너뜀"; a record dated after today is 예정 until that day), signed amount; "관리" link, "달력으로 보기" → the calendar with all fixed expenses (`.subscriptions(month:showsAll: true)`).
   Changing a rule's day ("매달 7일" → "매달 10일") moves this month's (and later) records that still
   follow the rule — never hand-edited, or still on the old due day — to the new day
   (`RecurringEngine.alignRecords`, also run on every load/commit), so the card, the record and the
   rule editor always show the same date. Past months and hand-moved records stay.

**내역** (`LedgerHistoryPage`): chips with counts (전체 / 지출 / 수입) and a payment-method filter. Pending rows first under "예정 N건" (no
total, no tag on each row), then one group per day: on the left "**오늘** 12월 28일 · 지출 2건",
"**어제** 12월 27일" or "**12월 24일** 목요일" (bold name, small gray rest), on the right "총 13,900원". **The total is there only when
the day has two or more of one kind**; a single one already shows its amount in the row below. A day with both kinds gets two lines, 수입 and
지출: they are never added up. 예정 is not counted, and the total follows the filter (`LedgerDayTotal`). **No lines between the days**, only
space. The same list (`LedgerEntryList`) is used in the category and card windows. `TransactionRow`s: icon, title, plain gray "카테고리 · 결제수단 · 할부 1/3 ·
고정", amount. Tap → editor; long press → 수정 / 복사해서 새로 기록 / 일정 연결 / 삭제.

**분석** (`LedgerAnalysisPage`):
1. **카테고리별 지출** (`LedgerCategorySection`): donut in pale category colors without icons (`LedgerCategoryDonut`) and the list beside it
   act as one: 4 categories + "그 외"; picking a slice or a row highlights both and changes the share in the middle and the
   sentence below ("식비 · 지난달 같은 기간보다 42,300원 더 썼어요", only with `hasBasis`). Tapping the picked row again, or the
   middle, opens `CategoryDetailView`. "전체 비교" beside the title → a sheet (`LedgerCategoryCompareView`) with every category: this month,
   the same period of last month and the difference. The button always has this name, also without a basis (user request 2026-12-29;
   it used to say "전체 보기" then); it is hidden only when there is neither a basis nor a "그 외" to open. Without a basis the sheet is
   a plain list of amounts, titled "12월 카테고리별 지출", and its first line says why nothing is compared.
2. **누적 지출** (`LedgerFlowChartCard`, drawn by hand instead of Swift Charts so that the color changes exactly where the budget is
   crossed): this month solid yellow, last month dashed gray, orange only for the part over the budget. Under the title one gray line compares with last month ("지난달 이맘때보다 48,000원 덜
   썼어요"; no line without records the month before — 2026-12-08). Not shown for future months. Y axis compact
   labels (만 단위) at nice steps (`LedgerFlowAxis.ticks`); the budget amount is written on the Y axis ("예산 100만") and a regular
   tick too close to it is dropped, so the legend needs no 예산 entry.
3. **할부** (`LedgerInstallmentCard`, only if any active in month): rows "에어팟 · 1/3회차", segmented round progress (a round that is still
   예정 stays empty), "남은 금액 239,332원 · 2027년 2월에 끝나요"; long press → "남은 할부 한 번에 갚기".
4. **월별 지출** (`LedgerTrendChartCard`): line chart of spending for the 6 months ending at the viewed month (user request 2026-12-05). No
   budget line in it. This month = so far, no projection; months after this month show scheduled installments/fixed expenses as a
   faint dashed line. Compact amount at every point, placed where the line is not and right above the point when the climb is gentle (`LedgerTrendLabelPlacement`), viewed month bold;
   Y axis hidden; months before the first record keep their label but get no point.
   Subtitle: average over completed months ("한 달에 평균 …원 썼어요", ≥ 2 months).

Empty month → friendly empty state with add button (`LedgerEmptyMonthCard`) on all three pages.

### 8.4 Editors — `App/Features/Editors/*` (owner W3)
- `TransactionEditorView(mode: TransactionEditorMode)` — `NavigationStack` sheet,
  `.presentationDetents([.large])`. A new record is filled in `init` so the sheet draws its amount step at once (an empty first
  frame made it come up late). Top segmented 지출/수입 (create only). Amount header: label
  ("얼마를 썼나요?" / "얼마가 들어왔나요?", with the date in front when it is not today), big amount (`+` prefix for income, red), quick add chips
  (+1천 +5천 +1만 +5만), custom `AmountKeypad` (1–9, 00, 0, ⌫; long-press ⌫ clears) shown while
  amount field focused; max 999,999,999. Title `TextField` ("내용" placeholder e.g. "스타벅스") with
  suggestion chips from `store.suggestions` (names only, one per name;
  tap fills title, latest category and payment, never the amount).
  Category grid (4 columns, `CategoryIcon` + name, names never truncated — 1 line,
  `minimumScaleFactor(0.8)`), "편집" link → category management. Payment picture cards (expense only,
  `PaymentCardFace` + name; "카드 추가" opens `PaymentMethodEditorView`).
  Installment section only for credit cards: chips 일시불 / 2 / 3 / 4 / 5 / 6 / 10 / 12 / 직접(stepper
  2–36), 무이자 toggle (default on), fee field when off; live schedule preview (first 3 rounds +
  "…" + last, with months, and "끝전은 1회차에 더해요"). Date (compact `DatePicker`, date only).
  No "고정 지출로 등록" toggle (removed 2026-12-07; its rule day came from the record date and
  confused users) — fixed items are added from 고정 지출·수입 → 관리.
  Memo. Save button pinned at bottom (full width, accent, disabled look until amount > 0).
  Edit mode: delete (confirmation), "복사해서 새로 기록", for installment "남은 할부 한 번에 갚기",
  for materialized recurring a note "고정 지출로 자동 기록됐어요" + "고정 지출 보기" (고정 수입으로 / 고정 수입 보기 for income).
  Saving: haptic success, dismiss, toast "지출을 저장했어요" ("12월 20일 지출을 저장했어요" when it is not
  today, "저장했어요" after an edit).
- `EventEditorView(mode: EventEditorMode)` — title (large text field, autofocus), 장소 (only when the event already has one), one-row color
  strip (a new event starts with the least recently used color, `EventColorRotation`;
  blue events from older versions are recolored once at launch, by title, with an undo toast),
  하루 종일 toggle, start/end `DatePicker`s (end auto-adjusts to keep duration; end ≥ start),
  반복 (menu) + 반복 종료 (optional date), 알림 (options per all-day), 메모. Edit of a repeating
  occurrence: confirmation "이 일정만 / 이후 모든 일정 / 모든 일정" on save and delete.
- `RecurringRuleEditorView(mode: RecurringEditorMode)` — kind (create only), title, amount,
  category, payment (expense), day of month picker (1–31, footnote "31일은 짧은 달엔 말일로"),
  시작 월 (이번 달 / 다음 달 / pick), 종료 월 optional, 하루 전 알림, 사용 중 toggle; footer "이미 기록된
  내역은 바뀌지 않아요". Delete: dialog "기록된 내역도 삭제 / 고정 지출만 삭제" (고정 수입 for income).
- `PaymentMethodEditorView(methodID: UUID?)` — name (max 12 chars, counter), kind segmented
  신용/체크 (cash not creatable), card picture (`CardArtPicker`: 단색 with color swatches first and by default, or 7 pictures; cash is always the two bills), 끝 4자리 (optional), 실적 목표 (optional amount),
  memo; live card preview at top (`PaymentCardFace`). Archive /
  delete (only if unused) in edit mode.
- `CategoryEditorView(categoryID: UUID?, kind: TransactionKind)` — name (max 6 chars), symbol
  picker, color; delete/archive.
- `AmountKeypad` (private or `AmountKeypad` public type in editors folder).

### 8.5 Manage — `App/Features/Manage/*` (owner W4)
All lists here are inset grouped on the white page with `Theme.card` rows (pale gray boxes, like the editors).
`ManageScreen`: `NavigationStack`, `List` `.insetGrouped`, large title "설정". Rows use
`SettingsIcon`. Sections:
- 예산: "매달 예산" (default, value trailing) → `BudgetSettingsView` (default amount, this month override
  toggle + amount, next 6 months overview).
- 결제수단: list summary → `PaymentMethodsView` (sections 신용카드 / 체크카드 / 현금 / 보관함; reorder
  via EditButton, add button, swipe archive/delete).
- 고정 지출·수입: → `RecurringRulesView` (sections 고정 지출 / 고정 수입 with monthly totals, paused rules dimmed).
  Naming (user decision 2026-12-05): the feature is "고정 지출·수입" (`RecurringRule.groupName`); one item is
  "고정 지출" / "고정 수입" (`TransactionKind.fixedName`). Never "반복 내역" — "반복" is for calendar events.
- 카테고리: → `CategoriesView` (segmented 지출/수입, reorder, add).
- 화면: 화면 모드 (밝게 / 어둡게 / 자동 = follows the iPhone; default 밝게, user request 2026-12-23; applied to the
  app windows by `ShellAppearance`, widgets always follow the iPhone), 한 주 시작 (일요일/월요일), 달력에 금액 표시, 공휴일 표시.
- 알림: 알림 받기 (master `notificationsEnabled`; off hides the rows below and stops every
  notification without changing them) → 일정 알림 (`eventAlertsEnabled`; when on, the 새 일정 기본
  알림 picker), 고정 지출·수입 알림 (day before, 8 pm), 예산 알림. Use `settings.sendsEventAlerts`,
  `sendsRecurringReminders`, `showsBudgetAlerts` (master AND the switch) everywhere a decision is
  made: `NotificationPlanner`, `AppStore.takeBudgetAlert`, and the editors' "알림이 오지 않아요"
  captions. Old files without these keys decode as on.
- 보안: Face ID 잠금 (toggle authenticates before enabling), 위젯에서 금액 숨기기.
- 데이터: 백업 내보내기 (`ShareLink`/`fileExporter`), 백업 불러오기 (`fileImporter`, confirmation
  that current data will be replaced), 모든 데이터 지우기
  (destructive confirmation).
- 도움말: 잠금 화면에서 빠른 입력 (앱을 열지 않고 적는 두 자리 = 시계 아래 단축어 위젯과 맨 아래 단축어 버튼, 일정·오리 위젯, 제어 센터에 넣는 방법. iOS 18.2 전에는 앱을 여는 일정·오리·기록 위젯만 보인다. 순서마다 아이폰 화면 사진 `LockGuideShots`, iOS 18용과 26용이 따로 있다. `LockScreenGuideView`).
- 정보: 버전 (CFBundleShortVersionString).

### 8.6 Ledger details — owner W2
`CategoryDetailView(categoryID:kind:month:)` (pushed) — month switcher, total, comparison, 6 months, entries.
`PaymentMethodDetailView(methodID:month:)` — the card window (sheet, ✕): big card with the month's amount, month switcher,
실적 (with "전에 산 할부는 빼고 계산해요" when an older instalment makes it smaller than the amount above), share of the month, comparison, 6 months, card picture picker (saves at once), entries. Editors open on top of it.

---------------------------------------------------------------------------------------------------

## 9. Widgets — `Widgets/*` (owner W6)

- Data: `DataFileStore.shared.load()` + Shared/Logic calculators. Build one snapshot per timeline
  entry date (so "today", pending/actual and due recurring items are correct at that moment).
  Timeline: entry now + entries at each remaining event start/end today + next midnight; policy
  `.after(nextMidnight)`. App also reloads all timelines on every change.
- Respect `settings.hideAmountsInWidgets` → amounts shown as "•••••".
- Every widget: `.containerBackground(for: .widget) { Theme.widgetBackground }` (white / #1C1C1E),
  `widgetURL` deep link, supports `@Environment(\.widgetRenderingMode)` (`.accented`: use
  `.widgetAccentable()` on key shapes/text, no reliance on color alone), cap Dynamic Type with
  `.dynamicTypeSize(...DynamicTypeSize.large)`, every variable text `.lineLimit(1)` +
  `.minimumScaleFactor(0.6–0.8)`. Never let text be cut off: design for the longest realistic
  values ("12,345,678원", 15-character event titles) on the smallest widget size (small = 155×155 pt
  on 375 pt devices; medium 329×155; large 329×345). Placeholder uses sample values.
- Kinds:
  1. `BudgetWidget` — `.systemSmall`: "남은 예산" + gray month tag, `RingGauge` (percent used in center;
     accent → orange ≥ 85 % → danger over), remaining amount (bold), "하루 12,400원" or status.
     No budget → this month's spending + "예산을 정해 보세요". URL `handal://ledger`.
     Also `.accessoryCircular` (own `RingGauge` filling the whole circle over `AccessoryWidgetBackground`,
     ring = share of budget left; center "남음" + compact remaining 16 pt bold, over → "초과 5.8만",
     no budget → "12월 지출 65.2만" without ring) and `.accessoryInline` ("남은 예산 347,700원").
     Hidden amounts on the Lock Screen always show the share left ("남은 예산 35%" / "남음 35%").
  2. `TodayWidget` — `.systemSmall`: weekday (accent) + big day number + holiday name; up to 3 of
     today's occurrences (color bar + title + time) or "오늘 일정이 없어요" + today's spending.
     URL `handal://day/<today>`.
  3. `MonthSummaryWidget` — `.systemMedium`: left: "12월 지출", amount, progress bar
     (no pace tick), "남은 예산 …";
     right: today's remaining and upcoming occurrences within 7 days, 3 at most ("오늘 오후 2:00",
     "내일", "12.8 (화)", a multi-day all-day event that started earlier: "오늘 · 12.20까지");
     top-right `Link` "+" → `handal://add/expense`.
  4. `CalendarWidget` — `.systemLarge`: header "2026년 12월" (same order as the app) + "+" ; 7-column month grid drawn like the
     app's calendar (`WidgetWeekRow`, shared `CalendarGridMetrics`): today = coral pill (rows are too tight for the app's circle), weekend gray, holiday red, event
     names on soft color bands, an event over several days = one joined band, "+2" when more. No amounts and no dots
     (user request 2026-12-26: "dots do not say which event it is"; amounts under dates removed).
  4b. `WeekWidget` — `.systemMedium` "이번 주": the same row for this week only, so more names fit; header month + "일정" add link.
  Lock Screen row (user's drawing, 2026-12-28): 5 + 5b + 6 side by side under the clock. iOS paints Lock Screen widgets in one
  color (vibrant), so the duck is white there; in color it is only on the Home Screen (5b, medium).
  5. `AgendaAccessoryWidget` — `.accessoryRectangular`: `AgendaListView` over `AgendaList` (`Shared/Logic`, tested): "오늘" pill,
     then today's events that are not over ("16:00 팀 회의"), a thin line, "내일" and its events. Four rows: today first, the rest
     for the next day; nothing tomorrow → the nearest day with events ("31일"); left-out events "+2". Timed events first, all-day
     last ("종일"). The text gets bigger when there are fewer rows. Four rows fit the 68 pt height of 375×667 screens. The events
     come straight from the app's calendar; the timeline changes at each start and end and at midnight.
  5b. `DuckWidget` — ring = share of the budget spent, the duck in the look for that share (same four as in the ledger).
     `.accessoryCircular` with `DuckLock…` pictures (gray, strong contrast), `.systemMedium` = agenda + duck + "기록" on a slate
     background with the color duck. When spending goes up a receipt comes out of "기록", flies in an arc into the beak and is
     slurped in like a noodle; the look changes at the bite (only fainting waits until it has eaten) and the ring grows; then a
     small hop with four little lines (copied from the user's animated picture, 2026-12-28). How: `AppStore.commit` leaves a `DuckMeal` (spending before) in the App
     Group folder; while the app is in front the widget keeps the old look; `AppStore.showWidgets()` (app goes to the background,
     or "바로 적기" has saved) serves it and reloads. `coverScreen()` (app turns inactive) already serves it to the Lock
     Screen duck only (`isForLockOnly`), because after a quick lock and wake the app may stay "in front" under the Lock Screen;
     the Home Screen duck waits for the background, or it would eat unseen behind Control Center. The provider then puts four entries at least 1 s apart (`DuckMealStep`) in front
     of the normal timeline. The flight and the bite share one entry and start at their own beat (`DuckMealBeat`, `.delay`), because two
     entries would leave the receipt hanging at the beak for a second. In a widget each picture obeys only its innermost
     `.animation`, and `value:` must be a number or a Bool (an enum silently falls back to the default speed). Hide with a mask, not with
     `.opacity(0)`: a delayed fade to zero on the picture itself is dropped at once. iOS animates between two entries for at most 2 s, compares the same views, and does not animate
     inside `compositingGroup`, so nothing in `DuckRingView` is added or removed between steps. No motion in Always On.
     The provider writes down when it started, so a second reload goes on instead of starting over.
     The receipt comes out a moment after that first reload (`DuckMeal.lead(for:)`): 1.6 s on the Home Screen, 2.6 s on the Lock
     Screen (waking redraws the widget two or three times in a row, and a shorter wait lost the meal in between), and 4.5 s after
     "바로 적기" (`isBehindCard`), because the reply card covers the widget and iOS tells nobody when the card is closed.
  6. `QuickEntryWidget` — `.accessoryCircular`: "+" and "기록", opens the quick entry sheet
     (`handal://add/quick`). iOS allows no text field in a widget, so it opens the app (user request 2026-12-27).
     The user wants the text box to come up at the top instead (2026-12-29). Our own widget cannot do that: on iOS 26.2 four kinds
     of `Button(intent:)` were pressed (required value left empty, `requestValue` in `perform`, `opensIntent`, `LiveActivityIntent`
     in the app process); none showed a prompt, `requestValue` fails with `LNActionExecutorErrorDomain` 2010. Apple's Shortcuts
     widget in the same place does it, see below. This widget stays for those who want the full sheet.
  7. `QuickEntryControl` — iOS 18+ `ControlWidget` for the bottom of the Lock Screen (flashlight / camera places),
     Control Center and the Action button. Controls cannot open a URL: `OpenQuickEntryIntent` (`OpenIntent`, in `Shared/`,
     so in both targets) runs in the app and leaves an `OpenRequest`, which `HandalApp` handles like a deep link.
  - Typing without opening the app (user request 2026-12-28): Apple's own Shortcuts control at the bottom of the Lock Screen, or
    Apple's round Shortcuts widget under the clock next to 5 and 5b (2026-12-29), runs our App Shortcut "바로 적기"
    (`QuickAddIntent`, `App/Services/QuickAddIntent.swift`). The widget is set up by hand: add it, tap it while editing, choose
    한달 → 바로 적기; it always draws Apple's own picture, not our symbol. iOS asks for the line of text, the app runs in
    the background without a window, `QuickEntrySaver.add` reads it with the same parser as the quick entry sheet and saves it
    through the same `AppStore` (`saveFromShortcut`), and iOS shows the reply (`QuickAddReceiptView`): one row like the ledger,
    icon with a yellow check on the left, name and "오늘 · 식비 · 아빠카드", amount on the right, at most three rows. There is no
    dialog text ("지출을 적었어요"): it adds a line on top and makes the window tall (user request 2026-12-28), so Siri reads
    nothing aloud. When nothing was saved the same window says "이번에는 적지 않았어요" and why (a thrown error just closed it).
    A missing amount, name or day is asked for (up to three times), nothing is saved until it is known; an answer that cannot
    be read is dropped, never kept as part of the name. The reply also says what the sheet would have warned about (this
    month's fixed cost was recorded too, no installment without a credit card). A failed write saves nothing and says so.
    With the app lock or "위젯에서 금액 숨기기" on, the reply names the card only when the user typed it.
    Opening the app within three minutes shows the undo toast again. When iOS keeps the prompt open for about a minute it
    sometimes never hands the answer to the app (seen on 26.2 from Control Center, also at the first prompt, before our code
    runs; no way to prevent it). So each time we ask back the text so far is kept (`QuickAddLeftover`), and the next time the
    app opens a toast says "커피, 아직 안 적었어요" with "이어 적기", which opens quick entry with that text, one line per
    leftover, read as on the day it was written ("내일 3시" written yesterday is today). An answer that arrives after that is
    refused, so nothing is saved twice. The prompt stays on top when the app is opened and hides the toast, so the toast is
    shown once more after the prompt is cancelled or on the next open. The intent must stay in the app target: the widget
    process cannot write the data file.
    Tried in simulators (Korean, app closed, screen locked without a passcode): iOS 18.6 and 26.2 work from the Lock Screen button
    and from the widget under the clock. Simulators from
    iOS 26.5 on refuse App Shortcuts of builds without a real signing team ("앱 단축어를 실행할 수 없음"), so test on 26.2 or a phone.
  - Quick entry already open: today's empty sheet stays, a sheet with text stays without the "작성 중인" toast, another
    day's sheet is replaced. With the app lock on, the keyboard comes up only after unlocking.
- `HandalWidgetsBundle` (`@main`) lists all widgets. Configuration display names/descriptions in
  Korean ("남은 예산", "이번 달 예산과 남은 금액을 보여줘요", …).

---------------------------------------------------------------------------------------------------

## 10. UX rules (everyone)

- **No clipped / overlapping text.** Every single-line variable text: `.lineLimit(1)` and either
  `.minimumScaleFactor(0.7)` (amounts, numbers) or `.truncationMode(.tail)` (user titles —
  acceptable only for long user-entered titles). Fixed copy must fit at default Dynamic Type on a
  375 pt-wide screen. Use `ViewThatFits` where a long and a short variant exist (e.g. full amount vs
  compact). Amount columns use `.monospacedDigit()` and `.layoutPriority(1)` so titles shrink first.
  Use `.fixedSize(horizontal: false, vertical: true)` for multi-line explanatory text.
- **Long user titles are shown, not cut, where there is room.** List rows show titles on up to
  2 lines (`EventRow`: 3 lines, time·place 2 lines) with tail "…" after that. Editor title fields
  (event title and place, transaction and recurring title) are `TextField(axis: .vertical)` that
  grow up to 3–4 lines; `editorSingleLineText` keeps newlines out (Return moves on, pasted lines are
  joined with spaces).
- Dynamic Type: screens scale naturally; dense grids (calendar cells, keypad) cap with
  `.dynamicTypeSize(...DynamicTypeSize.xLarge)`.
- Numbers: always grouped ("1,234,567원"); income "+" and red; expense "-" only in lists
  (hero shows plain amount); pending entries in secondary/tertiary with "예정" tag.
- **Wishes of the user that win over any new design** (kept when design v4.3 was applied, 2026-12-29): per-day totals in 내역 only
  on days with two or more expenses, and no lines between the days (user request 2026-12-29, replaces "no per-day totals" of
  2026-12-07); a swipe in the ledger changes 요약 / 내역 / 분석, never the month; no "오늘" button in the calendar header; no advice
  sentence over budget; "전체 비교", never "전체 보기", in 분석 (all four 2026-12-29); income red everywhere, over the budget orange, no blue (2026-12-31); compact amounts; plain white pages without boxes; the duck only on the
  budget; no icons, stickers or subscriptions in the main calendar, amounts at the bottom of the cell; real shop logos as
  borderless circles; + menu order 빠른 입력 / 지출 / 수입 / 일정; suggestions never show prices; no comparison without records the
  month before; no projections or made-up numbers; nothing that looks machine-made.
- Tap targets ≥ 44 pt. Destructive actions confirm (`confirmationDialog`). Deletes show an undo toast.
- Accessibility: meaningful `accessibilityLabel`s on icon-only buttons and chart summaries
  (e.g. "12월 지출 652,300원, 예산의 65%").
- Empty states always explain the next action.
- Dark mode: only `Theme` colors / semantic colors; never hard-coded black/white text.

---------------------------------------------------------------------------------------------------

## 11. File ownership

| Owner | Files |
|---|---|
| Lead (done) | `Shared/Models/*`, `Shared/Store/DefaultData.swift`, `Shared/Logic/KoreanHolidays.swift`, `App/State/Routes.swift`, `HandalTests/LossyDecodingTests.swift`, project/config files |
| F1 | `Shared/Logic/*` (except KoreanHolidays.swift), `Shared/Store/DataFileStore.swift`, `Shared/Store/SampleData.swift`, `App/State/AppStore*.swift`, `App/State/AppRouter.swift`, `App/State/Toast.swift`, `App/Services/*`, `HandalTests/*` (except FormattingTests) |
| F2 | `Shared/Design/*`, `App/Components/*`, `HandalTests/FormattingTests.swift` |
| W0 | `App/HandalApp.swift`, `App/RootView.swift`, `App/Features/Shell/*`, `App/Features/Onboarding/*`, `App/Features/Search/*`, `App/Features/Lock/*` |
| W1 | `App/Features/Calendar/*` |
| W2 | `App/Features/Ledger/*` |
| — | `App/Features/Events/*` (helper prefix `Event…`) |
| W3 | `App/Features/Editors/*` |
| W4 | `App/Features/Manage/*` |
| W6 | `Widgets/*` |

---------------------------------------------------------------------------------------------------

## 12. Tests (F1, F2)

XCTest (`import XCTest`, `@testable import Handal`). Use a fixed `Calendar` (gregorian, Asia/Seoul)
and fixed dates. Cover: installment split/schedule/payoff, recurring materialization
(backfill, clamp to 28/29/30, skip, pause/resume, idempotency), ledger pending rule and totals,
budget status/pace, event expansion (weekly, monthly 31st skip, yearly Feb 29, exclusions,
multi-day spanning, repeatEnd), holidays (section 3 list), MonthKey/DayKey math, formatting
(compact boundaries), Codable round-trip + decoding with missing keys, event links (every way an event
can change, delete + undo, reload from disk), category comparison, line icon drawings, screenshot scene names.
