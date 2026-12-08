import SwiftUI
import WidgetKit

struct LetterEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct LetterTimeline: TimelineProvider {
    func placeholder(in context: Context) -> LetterEntry {
        LetterEntry(date: .now, snapshot: WidgetSnapshot(count: 10, premium: true))
    }
    func getSnapshot(in context: Context, completion: @escaping (LetterEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : LetterEntry(date: .now, snapshot: WidgetSnapshot.read()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LetterEntry>) -> Void) {
        let entry = LetterEntry(date: .now, snapshot: WidgetSnapshot.read())
        let nextRefresh = entry.date.addingTimeInterval(3600)
        var entries = [entry]
        if let expires = entry.snapshot?.premiumUntil, entry.date < expires, expires < nextRefresh {
            entries.append(LetterEntry(date: expires, snapshot: entry.snapshot))
        }
        completion(Timeline(entries: entries, policy: .after(nextRefresh)))
    }
}

@main
struct GrowthLettersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshot.kind, provider: LetterTimeline()) { entry in
            LetterWidgetBody(entry: entry)
        }
        .configurationDisplayName(L.t("app.title"))
        .description(L.t("widget.description"))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

struct LetterWidgetBody: View {
    let entry: LetterEntry
    @Environment(\.widgetFamily) private var family
    private let accent = Color(red: 0.212, green: 0.271, blue: 0.561)

    private var premium: Bool { entry.snapshot?.hasPremium(at: entry.date) == true }
    private var lockScreen: Bool {
        [.accessoryInline, .accessoryCircular, .accessoryRectangular].contains(family)
    }
    private var unlocked: Bool {
        if premium || family == .systemSmall { return true }
        switch family {
        case .systemMedium: return entry.snapshot?.previewLayout == "wide"
        case .systemLarge: return entry.snapshot?.previewLayout == "album"
        case .accessoryRectangular: return entry.snapshot?.previewLock == true
        default: return false
        }
    }
    private var count: Int? {
        guard let snapshot = entry.snapshot else { return nil }
        return premium ? snapshot.count : snapshot.freeCount ?? snapshot.count
    }
    private var opening: Date? {
        guard let snapshot = entry.snapshot else { return nil }
        return premium || snapshot.freeCount == nil ? snapshot.opening : snapshot.freeOpening
    }

    var body: some View {
        Group {
            if family == .accessoryInline {
                Label(unlocked ? countTitle : L.t("widget.unlock"), systemImage: unlocked ? "envelope" : "lock")
                    .privacySensitive(unlocked)
            } else if family == .accessoryCircular {
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 2) {
                        Image(systemName: unlocked ? "envelope.fill" : "lock.fill")
                        if unlocked, let count { Text(count.formatted()).font(.caption.bold()).privacySensitive() }
                    }
                }
            } else if family == .systemMedium && unlocked {
                HStack(spacing: 12) {
                    Image(systemName: "envelope.fill").font(.largeTitle).foregroundStyle(accent).accessibilityHidden(true)
                    counts
                    Spacer(minLength: 0)
                }
            } else if family == .systemLarge && unlocked {
                VStack(alignment: .leading, spacing: 12) {
                    Image(systemName: "envelope.open.fill").font(.system(size: 62)).foregroundStyle(accent)
                        .accessibilityHidden(true)
                    Text(L.t("app.title")).font(.title2.bold())
                    counts
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: lockScreen ? 2 : 8) {
                    Image(systemName: unlocked ? "envelope" : "lock")
                        .font(lockScreen ? .caption : .title2).foregroundStyle(accent).accessibilityHidden(true)
                    if unlocked { counts }
                    else { Text(L.t("widget.unlock")).font(.headline) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .containerBackground(for: .widget) {
            if !lockScreen { Color(red: 0.984, green: 0.973, blue: 0.949) }
        }
        .widgetURL(URL(string: unlocked ? "growthletters://write" : "growthletters://widgets/\(lockedLayout)"))
    }

    private var lockedLayout: String {
        switch family {
        case .systemMedium: return "wide"
        case .systemLarge: return "album"
        default: return "lock"
        }
    }

    private var countTitle: String {
        count.map { L.f("letters.count", $0) } ?? L.t("widget.write")
    }

    private var counts: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(countTitle).font(lockScreen ? .caption : .headline).privacySensitive(count != nil)
            if let opening, !lockScreen {
                Text(opening, style: .date).font(.caption).privacySensitive()
            }
        }
    }
}
