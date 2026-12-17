import AsBuiltCore
import SwiftUI
import WidgetKit

/// As-Built's widgets (0.3, free): inspections due, on the Home Screen and the Lock Screen. They read the glance the app
/// writes to the App Group (`Glance`); a tap opens the asset (asbuilt://asset/<id>) or the app.
@main
struct AsBuiltWidgets: WidgetBundle {
    var body: some Widget {
        InspectionsWidget()
    }
}

struct GlanceEntry: TimelineEntry {
    let date: Date
    let glance: Glance
}

struct GlanceProvider: TimelineProvider {
    func placeholder(in context: Context) -> GlanceEntry { GlanceEntry(date: Date(), glance: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        completion(GlanceEntry(date: Date(), glance: context.isPreview ? .sample : current))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        // The app reloads the widgets when the archive changes; otherwise look again tomorrow, as "due" moves with the day.
        let tomorrow = Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400))
        completion(Timeline(entries: [GlanceEntry(date: Date(), glance: current)], policy: .after(tomorrow)))
    }

    private var current: Glance { Glance(data: UserDefaults(suiteName: Glance.group)?.data(forKey: Glance.key)) ?? Glance() }
}

struct InspectionsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "inspections", provider: GlanceProvider()) { entry in
            InspectionsView(glance: entry.glance, now: entry.date)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Inspections due")
        .description("Overdue inspections and those due in the next two weeks.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

struct InspectionsView: View {
    @Environment(\.widgetFamily) private var family
    let glance: Glance
    let now: Date

    var body: some View {
        switch family {
        case .accessoryInline:
            Text(glance.overdue > 0 ? "\(glance.overdue) overdue inspections" : "\(glance.dueSoon) inspections due soon")
        case .accessoryCircular:
            Gauge(value: Double(glance.overdue), in: 0...Double(max(glance.overdue + glance.dueSoon, 1))) {
                Image(systemName: "checklist")
            } currentValueLabel: {
                Text("\(glance.overdue + glance.dueSoon)")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetURL(glance.next.first.map { RecordLink(.asset, $0.id).url })
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("Inspections").font(.headline)
                if let first = glance.next.first {
                    Text(first.name).lineLimit(1)
                    Text(dueText(first)).font(.caption)
                } else {
                    Text("Nothing due").font(.caption)
                }
            }
            .widgetURL(glance.next.first.map { RecordLink(.asset, $0.id).url })
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                Label("Inspections", systemImage: "checklist").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(glance.overdue)").font(.system(size: 40, weight: .bold, design: .rounded))
                        .foregroundStyle(glance.overdue > 0 ? Color.red : Color.primary)
                    Text("overdue").font(.caption).foregroundStyle(.secondary)
                }
                Text("\(glance.dueSoon) due in \(Glance.soonDays) days").font(.caption)
                Spacer(minLength: 0)
                if glance.toReview > 0 {
                    Label("\(glance.toReview) to review", systemImage: "tray").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(glance.next.first.map { RecordLink(.asset, $0.id).url })
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Inspections due", systemImage: "checklist").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if glance.toReview > 0 { Text("\(glance.toReview) to review").font(.caption2).foregroundStyle(.secondary) }
                }
                if glance.next.isEmpty {
                    Spacer()
                    Text(glance.assets == 0 ? "Add assets with an inspection interval in As-Built." : "Nothing due in the next \(Glance.soonDays) days.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                } else {
                    ForEach(glance.next.prefix(4)) { d in
                        Link(destination: RecordLink(.asset, d.id).url) {
                            HStack {
                                Image(systemName: d.overdue ? "exclamationmark.circle.fill" : "clock")
                                    .foregroundStyle(d.overdue ? Color.red : Color.orange)
                                Text(d.name).lineLimit(1)
                                Spacer()
                                Text(dueText(d)).font(.caption).foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func dueText(_ d: Glance.Due) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now),
                                                   to: Calendar.current.startOfDay(for: d.dueAt)).day ?? 0
        if days < 0 { return "\(-days) d overdue" }
        if days == 0 { return "due today" }
        return "in \(days) d"
    }
}
