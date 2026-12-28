import SwiftUI

enum ListenTime {
    private static let key = "listened"

    static var days: [(day: Date, seconds: Double)] {
        let saved = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
        return saved.compactMap { day, seconds in
            Double(day).map { (Date(timeIntervalSince1970: $0), seconds) }
        }
    }

    static func add(_ seconds: Double, at date: Date = Date()) {
        var saved = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
        saved[String(Int(Calendar.current.startOfDay(for: date).timeIntervalSince1970)), default: 0] += seconds
        UserDefaults.standard.set(saved, forKey: key)
    }
}

struct RecapView: View {
    private enum Span: String, CaseIterable {
        case week = "7 days"
        case recent = "30 days"
        case month = "Month"
        case year = "Year"
        case all = "All"

        var step: Calendar.Component? {
            switch self {
            case .month: .month
            case .year: .year
            default: nil
            }
        }

        func holds(_ date: Date, now: Date, shown: Date) -> Bool {
            switch self {
            case .week: now.timeIntervalSince(date) < 7 * 86_400
            case .recent: now.timeIntervalSince(date) < 30 * 86_400
            case .month: Calendar.current.isDate(date, equalTo: shown, toGranularity: .month)
            case .year: Calendar.current.isDate(date, equalTo: shown, toGranularity: .year)
            case .all: true
            }
        }
    }

    private struct Ranked: Identifiable {
        let id: String
        let title: String
        let note: String
        let art: Data?
        let count: Int
    }

    private struct Summary {
        var plays = 0
        var different = 0
        var days = 0
        var time = ""
        var listened = 0.0
        var since: Date?
        var first: Date?
        var songs: [Ranked] = []
        var artists: [Ranked] = []
    }

    let player: SongPlayer
    @State private var span = Span.week
    @State private var shown = Date()
    @State private var summary = Summary()

    var body: some View {
        VStack(spacing: 18) {
            Text("Recap")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity, alignment: .leading)
            Picker("Period", selection: $span) {
                ForEach(Span.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            if let step = span.step {
                stepper(step)
            }
            ScrollView {
                VStack(spacing: 18) {
                    if summary.listened > 0 {
                        listening
                    }
                    if summary.plays == 0 {
                        Text("Nothing played in this period yet. A song counts after 30 seconds.")
                            .foregroundStyle(Theme.soft)
                            .multilineTextAlignment(.center)
                            .padding(.top, 30)
                    } else {
                        numbers
                        ranking("Top songs", summary.songs)
                        ranking("Top artists", summary.artists)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .task {
            await player.tracks()
            count()
        }
        .onChange(of: span) {
            shown = Date()
            count()
        }
        .onChange(of: shown) { count() }
        .onChange(of: player.fileName) { count() }
    }

    private func stepper(_ step: Calendar.Component) -> some View {
        let calendar = Calendar.current
        let atStart = summary.first.map { calendar.compare(shown, to: $0, toGranularity: step) != .orderedDescending } ?? true
        let atEnd = calendar.compare(shown, to: Date(), toGranularity: step) != .orderedAscending
        return HStack {
            SquareButton(symbol: "chevron.left", label: "Earlier") {
                shown = calendar.date(byAdding: step, value: -1, to: shown) ?? shown
            }
            .disabled(atStart)
            .opacity(atStart ? 0.4 : 1)
            Spacer()
            Text(step == .month ? shown.formatted(.dateTime.month(.wide).year()) : shown.formatted(.dateTime.year()))
                .font(.system(size: 18, weight: .bold, design: .rounded))
            Spacer()
            SquareButton(symbol: "chevron.right", label: "Later") {
                shown = calendar.date(byAdding: step, value: 1, to: shown) ?? shown
            }
            .disabled(atEnd)
            .opacity(atEnd ? 0.4 : 1)
        }
    }

    private var listening: some View {
        VStack(spacing: 2) {
            number(duration(summary.listened), "listening time")
            if let since = summary.since {
                Text("Time is counted from \(since.formatted(date: .abbreviated, time: .omitted)).")
                    .font(.caption)
                    .foregroundStyle(Theme.soft)
            }
        }
    }

    private func duration(_ seconds: Double) -> String {
        let minutes = Int(seconds) / 60
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
    }

    private var numbers: some View {
        LazyVGrid(columns: [GridItem(spacing: 12), GridItem()], spacing: 12) {
            number("\(summary.plays)", "plays")
            number("\(summary.different)", "different songs")
            number("\(summary.days)", "days with music")
            number(summary.time, "favourite time")
        }
    }

    private func number(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 28, weight: .bold, design: .rounded)).foregroundStyle(Theme.accent)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.footnote).foregroundStyle(Theme.soft)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .glassEffect(in: .rect(cornerRadius: 22))
    }

    @ViewBuilder private func ranking(_ title: String, _ rows: [Ranked]) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.system(size: 20, weight: .bold, design: .rounded))
                ForEach(Array(rows.enumerated()), id: \.element.id) { place, row in
                    HStack(spacing: 12) {
                        Text("\(place + 1)").font(.headline).foregroundStyle(Theme.soft).frame(width: 22)
                        Sleeve(data: row.art, progress: 0, size: 46)
                        VStack(alignment: .leading) {
                            Text(row.title).lineLimit(1)
                            if !row.note.isEmpty {
                                Text(row.note).font(.caption).foregroundStyle(Theme.soft).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                        Text("\(row.count)×").font(.footnote).foregroundStyle(Theme.soft)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(in: .rect(cornerRadius: 22))
        }
    }

    private func count() {
        let now = Date()
        let history = PlayHistory.all
        let days = ListenTime.days
        let plays = history.filter { span.holds($0.at, now: now, shown: shown) }
        let known = Dictionary(player.library.map { ($0.id.lastPathComponent, $0) }) { first, _ in first }
        let counts = Dictionary(grouping: plays, by: \.song).mapValues(\.count)
        let songs = counts.map { name, count in
            Ranked(id: name, title: known[name]?.title ?? (name as NSString).deletingPathExtension,
                   note: known[name]?.artist ?? "", art: known[name]?.art, count: count)
        }
        var artists: [String: (count: Int, art: Data?)] = [:]
        for song in songs {
            for name in Credit.names(song.note) {
                let before = artists[name]
                artists[name] = ((before?.count ?? 0) + song.count, before?.art ?? song.art)
            }
        }
        let hours = plays.map { play -> String in
            switch Calendar.current.component(.hour, from: play.at) {
            case 5..<12: "Morning"
            case 12..<17: "Afternoon"
            case 17..<21: "Evening"
            default: "Night"
            }
        }
        let busiest = Dictionary(grouping: hours, by: { $0 }).max { $0.value.count < $1.value.count }?.key
        summary = Summary(
            plays: plays.count,
            different: counts.count,
            days: Set(plays.map { Calendar.current.startOfDay(for: $0.at) }).count,
            time: busiest ?? "",
            listened: days.filter { span.holds($0.day, now: now, shown: shown) }.reduce(0) { $0 + $1.seconds },
            since: days.map(\.day).min(),
            first: (history.map(\.at) + days.map(\.day)).min(),
            songs: ranked(songs),
            artists: ranked(artists.map { Ranked(id: $0.key, title: $0.key, note: "", art: $0.value.art, count: $0.value.count) }))
    }

    private func ranked(_ rows: [Ranked]) -> [Ranked] {
        Array(rows.sorted { $0.count == $1.count ? $0.title < $1.title : $0.count > $1.count }.prefix(span.step == nil ? 5 : 10))
    }
}
