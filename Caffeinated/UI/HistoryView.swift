import SwiftUI

/// Session history and totals (extra G).
struct HistoryView: View {
    @ObservedObject private var history = HistoryStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 24) {
                stat("Today", history.totalToday)
                stat("This week", history.totalThisWeek)
                stat("All time", history.totalAllTime)
                stat("Sessions", nil, count: history.records.count)
                Spacer()
                Button("Clear History", role: .destructive) {
                    history.clear()
                }
                .disabled(history.records.isEmpty)
            }

            if history.records.isEmpty {
                Spacer()
                Text("No sessions recorded yet. Sessions of 5 seconds "
                     + "or longer are recorded when they end.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            } else {
                List(history.records.reversed()) { record in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.startedAt,
                                 format: .dateTime.month().day()
                                    .hour().minute())
                            Text("\(record.mode.label) · \(record.source.label)"
                                 + (record.closedLid ? " · closed-lid" : "")
                                 + (record.endReason.map {
                                     " · \($0.label)" } ?? ""))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(formatDuration(record.duration))
                            .font(.body.monospacedDigit())
                    }
                }
                .listStyle(.inset)
            }
        }
        .padding()
        .frame(width: 560, height: 440)
    }

    private func stat(_ label: String, _ duration: TimeInterval?,
                      count: Int? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(count.map { "\($0)" }
                 ?? formatDuration(duration ?? 0))
                .font(.title3.monospacedDigit())
        }
    }
}
