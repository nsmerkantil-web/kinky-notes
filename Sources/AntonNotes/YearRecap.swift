import SwiftUI

/// A snapshot of this year's saved library; no generated claims or network requests.
struct YearRecap {
    let year: Int
    let notes: Int
    let recordings: Int
    let minutes: Int
    let activeDays: Int
    let firstDate: Date?
    let lastDate: Date?
    let busiestDate: Date?
    let busiestMinutes: Int
    let longestTitle: String?
    let longestMinutes: Int
    let weekdays: [Int]
    let folders: [(name: String, count: Int)]

    init(meetings: [Meeting], now: Date = Date(), calendar: Calendar = .current) {
        let currentYear = calendar.component(.year, from: now)
        year = currentYear
        let saved = meetings.filter { calendar.component(.year, from: $0.date) == currentYear && $0.date <= now }
        notes = saved.count
        firstDate = saved.map(\.date).min()
        lastDate = saved.map(\.date).max()
        func duration(_ meeting: Meeting) -> Double {
            guard let value = meeting.job?.duration, value.isFinite, value > 0 else { return 0 }
            return value
        }
        var dayDurations: [Date: Double] = [:]
        for meeting in saved {
            dayDurations[calendar.startOfDay(for: meeting.date), default: 0] += duration(meeting)
        }
        let rankedDays = dayDurations.sorted { left, right in
            left.value == right.value ? left.key < right.key : left.value > right.value
        }
        busiestDate = rankedDays.first.flatMap { $0.value > 0 ? $0.key : nil }
        busiestMinutes = Int((rankedDays.first?.value ?? 0) / 60)
        let longest = saved.filter { duration($0) > 0 }.sorted {
            duration($0) == duration($1) ? $0.date < $1.date : duration($0) > duration($1)
        }.first
        longestTitle = longest?.title
        longestMinutes = Int(longest.map(duration) ?? 0) / 60
        let durations = saved.compactMap { meeting -> Double? in
            guard let duration = meeting.job?.duration, duration.isFinite, duration > 0 else { return nil }
            return duration
        }
        recordings = durations.count
        minutes = Int(durations.reduce(0, +) / 60)
        activeDays = Set(saved.map { calendar.startOfDay(for: $0.date) }).count
        // Monday first, regardless of the system calendar's first weekday.
        weekdays = (0..<7).map { index in
            saved.filter { (calendar.component(.weekday, from: $0.date) + 5) % 7 == index }.count
        }
        folders = Dictionary(grouping: saved, by: \.folder)
            .map { (name: $0.key, count: $0.value.count) }
            .sorted { $0.count == $1.count ? $0.name < $1.name : $0.count > $1.count }
    }
}

private enum RecapInk {
    static let forest = Color(red: 0.16, green: 0.27, blue: 0.21)
    static let mint = Color(red: 0.76, green: 0.86, blue: 0.65)
    static let paper = Color(red: 0.96, green: 0.96, blue: 0.92)
}

/// Sound-wave ribbons echo the recording controls without using external artwork.
private struct RecapWave: View {
    var body: some View {
        GeometryReader { geometry in
            HStack(alignment: .center, spacing: 9) {
                ForEach(0..<19) { index in
                    Capsule().frame(width: 13, height: geometry.size.height * (0.22 + abs(sin(Double(index) * 0.67)) * 0.78))
                }
            }.rotationEffect(.degrees(-18)).frame(maxWidth: .infinity, maxHeight: .infinity)
        }.accessibilityHidden(true)
    }
}

struct RecapBanner: View {
    let year: Int
    let english: Bool
    let open: () -> Void
    let hide: () -> Void
    var body: some View {
        HStack(spacing: 20) {
            Button(action: open) {
                HStack(spacing: 24) {
                    ZStack {
                        RecapWave().foregroundStyle(RecapInk.mint.opacity(0.5))
                        Text(String(year)).font(.system(size: 30, weight: .black, design: .rounded)).foregroundStyle(RecapInk.paper)
                    }.frame(width: 115, height: 90).clipped().accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(english ? "Your year, noted." : "Ваш год. В заметках.").font(.system(size: 22, weight: .semibold))
                        Text(english ? "A little rewind of everything you captured" : "Всё, что вы сохранили — в одной истории")
                            .font(.system(size: 13)).foregroundStyle(RecapInk.paper.opacity(0.8))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right").font(.system(size: 19)).padding(12)
                        .background(RecapInk.paper.opacity(0.12), in: Circle())
                }.foregroundStyle(RecapInk.paper).contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button(action: hide) { Image(systemName: "xmark").padding(8) }
                .buttonStyle(.plain).foregroundStyle(RecapInk.paper.opacity(0.8))
                .help(english ? "Hide banner" : "Скрыть баннер")
                .accessibilityLabel(english ? "Hide recap banner" : "Скрыть баннер итогов года")
        }.padding(.trailing, 14).padding(.leading, 8).padding(.vertical, 12)
            .background(RecapInk.forest, in: RoundedRectangle(cornerRadius: 18))
    }
}

@MainActor final class RecapWindow: ObservableObject {
    private var window: NSWindow?
    func open(_ recap: YearRecap, language: InterfaceLanguage, dark: Bool) {
        if let window, window.isVisible { window.makeKeyAndOrderFront(nil); return }
        let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        panel.title = "Kinky Notes · \(recap.year)"
        panel.minSize = NSSize(width: 780, height: 620)
        panel.collectionBehavior = [.fullScreenPrimary]
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: RecapStory(recap: recap, language: language,
            close: { [weak panel] in panel?.close() },
            fullscreen: { [weak panel] in panel?.toggleFullScreen(nil) })
            .preferredColorScheme(dark ? .dark : .light))
        window = panel
        panel.center(); panel.makeKeyAndOrderFront(nil)
    }
}

private struct RecapStory: View {
    let recap: YearRecap
    let language: InterfaceLanguage
    let close: () -> Void
    let fullscreen: () -> Void
    @State private var page = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var english: Bool { language == .english }
    private func t(_ ru: String, _ en: String) -> String { english ? en : ru }
    private var titles: [String] { [t("Ваш год. В заметках.", "Your year, noted."), t("Многое осталось с вами.", "You kept so much."), t("У каждого года свой ритм.", "Every year has a rhythm.")] }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Kinky Notes").font(.system(size: 17, weight: .semibold))
                Spacer()
                Text("\(String(recap.year)) / \(t("Итоги года", "Year in notes"))").font(.system(size: 14))
                Spacer()
                Button(action: fullscreen) { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                    .help(t("На весь экран / выйти", "Toggle full screen"))
                    .accessibilityLabel(t("Переключить полный экран", "Toggle full screen"))
                Button(action: close) { Image(systemName: "xmark") }.keyboardShortcut(.escape, modifiers: [])
                    .accessibilityLabel(t("Закрыть рекап", "Close recap"))
            }.buttonStyle(NoteButtonStyle()).padding(28)
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    Text(titles[page]).font(.system(size: 44, weight: .semibold, design: .rounded))
                        .fixedSize(horizontal: false, vertical: true)
                    Group {
                        if page == 0 { introduction }
                        else if page == 1 { numbers }
                        else { rhythm }
                    }
                }.frame(maxWidth: 850, alignment: .leading).padding(32)
                    .id(page).transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 0.98)))
                    .frame(maxWidth: .infinity)
            }
            HStack(spacing: 18) {
                Button { step(-1) } label: { Image(systemName: "arrow.left").frame(width: 28, height: 28) }
                    .disabled(page == 0).keyboardShortcut(.leftArrow, modifiers: [])
                    .accessibilityLabel(t("Предыдущая страница", "Previous page"))
                ForEach(0..<3) { index in
                    Button { navigate(index) } label: {
                        Capsule().fill(index == page ? NotePalette.accent : NotePalette.accent.opacity(0.2)).frame(width: index == page ? 32 : 8, height: 8).padding(.vertical, 12)
                    }.buttonStyle(.plain).accessibilityLabel(t("Страница", "Page") + " \(index + 1): " + titles[index])
                        .accessibilityAddTraits(index == page ? .isSelected : [])
                }
                Button { if page == 2 { close() } else { step(1) } } label: {
                    Label(page == 2 ? t("Готово", "Done") : t("Дальше", "Next"), systemImage: page == 2 ? "checkmark" : "arrow.right")
                }.keyboardShortcut(.rightArrow, modifiers: [])
            }.buttonStyle(NoteButtonStyle(selected: true, capsule: true)).padding(24)
        }.background(NotePalette.paper).foregroundStyle(Color.primary)
    }
    private func navigate(_ index: Int) { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) { page = index } }
    private func step(_ delta: Int) { navigate(min(2, max(0, page + delta))) }
    private var introduction: some View {
        ZStack(alignment: .leading) {
            RecapWave().foregroundStyle(RecapInk.mint.opacity(0.22)).frame(width: 340).frame(maxWidth: .infinity, alignment: .trailing).clipped()
            VStack(alignment: .leading, spacing: 24) {
                Text(String(recap.year)).font(.system(size: 110, weight: .black, design: .rounded)).tracking(-6)
                Text(recap.notes == 0 ? t("История только начинается.", "Your story starts here.") : t("Разговоры закончились.\nИдеи остались.", "The calls ended.\nThe ideas stayed."))
                    .font(.system(size: 30, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                Text(coverage + "\n" + t("Итоги остаются на вашем Mac.", "Your recap stays on your Mac."))
                    .font(.system(size: 15)).foregroundStyle(RecapInk.paper.opacity(0.8))
            }.padding(36)
        }.foregroundStyle(RecapInk.paper).background(RecapInk.forest, in: RoundedRectangle(cornerRadius: 24))
    }
    private var coverage: String {
        guard let first = recap.firstDate, let last = recap.lastDate else {
            return t("В этом году ещё нет сохранённых заметок.", "No saved notes this year yet.")
        }
        let range = first.formatted(.dateTime.day().month(.abbreviated).locale(language.locale)) + " – " + last.formatted(.dateTime.day().month(.abbreviated).locale(language.locale))
        return t("В вашей библиотеке: ", "In your library: ") + range + ". " + t("Часть ", "Part of ") + String(recap.year) + "."
    }
    private var numbers: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .firstTextBaseline, spacing: 18) {
                Text("\(recap.notes)").font(.system(size: 108, weight: .bold, design: .rounded)).foregroundStyle(NotePalette.accent)
                Text(t("сохранённых заметок", "saved notes")).font(.system(size: 24))
            }
            Divider()
            HStack(alignment: .top, spacing: 40) {
                metric("\(recap.minutes)", t("минут записи", "recorded minutes"))
                metric("\(recap.recordings)", t("аудиозаписей", "audio recordings"))
                metric("\(recap.activeDays)", t("дней с заметками", "days with notes"))
            }
            if let longest = recap.longestTitle {
                VStack(alignment: .leading, spacing: 6) {
                    Text(t("Самая длинная запись: ", "Longest recording: ") + "\(recap.longestMinutes) " + t("мин", "min")).font(.system(size: 16, weight: .semibold))
                    Text(longest).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
                }
            }
            Text(coverage).font(.system(size: 13)).foregroundStyle(.secondary)
            Text(t("Минуты посчитаны по сохранённой длительности аудио. Удалённые заметки и встречи из других приложений не учитываются.", "Minutes use saved audio durations. Deleted notes and meetings in other apps are not included."))
                .font(.system(size: 13)).foregroundStyle(.secondary).padding(.top, 20)
        }.padding(30).background(NotePalette.surface, in: RoundedRectangle(cornerRadius: 24))
    }
    private func metric(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(value).font(.system(size: 40, weight: .semibold, design: .rounded)).monospacedDigit()
            Text(label).font(.system(size: 14)).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var rhythm: some View {
        VStack(alignment: .leading, spacing: 24) {
            if recap.notes == 0 {
                Text(t("Создайте первую заметку — здесь появятся ваши активные дни и папки.", "Create your first note to see your active days and folders here."))
            } else {
                HStack(alignment: .bottom, spacing: 20) {
                    ForEach(0..<7) { index in
                        VStack(spacing: 10) {
                            Text("\(recap.weekdays[index])").font(.system(size: 13, weight: .medium))
                            Capsule().fill(NotePalette.accent.opacity(recap.weekdays[index] == 0 ? 0.15 : 1))
                                .frame(height: max(5, 135 * CGFloat(recap.weekdays[index]) / CGFloat(max(1, recap.weekdays.max() ?? 1))))
                            Text((english ? ["M", "T", "W", "T", "F", "S", "S"] : ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"])[index]).font(.system(size: 13))
                        }.frame(maxWidth: .infinity)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel((english ? ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"] : ["Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота", "Воскресенье"])[index] + ": \(recap.weekdays[index])")
                    }
                }.frame(height: 190, alignment: .bottom)
                Divider()
                if let day = recap.busiestDate {
                    Text(t("Самый насыщенный день: ", "Most recorded day: ") + day.formatted(.dateTime.day().month(.wide).locale(language.locale)) + " · \(recap.busiestMinutes) " + t("мин аудио", "audio min"))
                        .font(.system(size: 16, weight: .medium))
                }
                Text(t("Где остались ваши идеи", "Where your ideas live")).font(.system(size: 22, weight: .medium))
                ForEach(Array(recap.folders.prefix(3).enumerated()), id: \.offset) { _, folder in
                    HStack { Label(language.folder(folder.name), systemImage: "folder"); Spacer(); Text("\(folder.count)").monospacedDigit() }.font(.system(size: 17))
                }
                Text(t("Количество заметок по дням недели и трём самым активным папкам.", "Notes by weekday and your three most active folders."))
                    .font(.system(size: 13)).foregroundStyle(.secondary)
            }
        }.padding(30).background(NotePalette.surface, in: RoundedRectangle(cornerRadius: 24))
    }
}
