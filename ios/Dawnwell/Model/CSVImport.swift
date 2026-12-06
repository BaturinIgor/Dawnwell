import Foundation
import SwiftData

/// Bringing in a spreadsheet the user kept before Dawnwell (Excel, Numbers or Google Sheets saved as CSV).
///
/// Pure parsing lives here and is tested; the screen only shows the preview and asks to import.
/// Rules, in the same spirit as `PastDays`:
/// - Nothing already logged is ever replaced: a day that has a tablet answer, a weight, water or food keeps it.
/// - Only past days and today are read, never the future.
/// - A cell that cannot be read is left out, and the row is counted, so the preview can say what was skipped.
/// - The file is only read. Nothing in it is run or sent anywhere.
enum CSVImport {
    static let maxBytes = 2_000_000
    static let maxRows = 5_000
    /// Dates before this are almost certainly a typo (a spreadsheet's "1900" default).
    static let earliestYear = 2000
    /// The name of the food row that carries a day's imported protein. Stored in English, shown with `Loc.text`.
    static let proteinName = "Imported from a spreadsheet"

    enum DateOrder: String, Equatable { case dayFirst, monthFirst }

    enum Failure: Error, Equatable {
        case tooBig
        case empty
        /// No column that looks like a date.
        case noDateColumn
        /// A date column, but nothing Dawnwell keeps next to it.
        case noKnownColumns
        /// A date column and columns we know, but no row had a usable date.
        case noUsableRows
    }

    /// What one day of the file says.
    struct Day: Equatable {
        var day: String
        var tablet: PastDays.Tablet = .none
        var weight: Double?
        var water: Int?
        var protein: Int?
    }

    struct Columns: Equatable {
        var tablet = false
        var weight = false
        var water = false
        var protein = false
    }

    struct Result: Equatable {
        var days: [Day]
        /// Rows with no readable date, or past the limits.
        var skippedRows: Int
        var order: DateOrder
        /// True when the file has no date that settles day-first or month-first (every date is ≤ 12 on both sides).
        var orderIsGuess: Bool
        var columns: Columns
        /// The weight unit named in the header ("kg", "lb"), when there is one.
        var unit: WeightUnit?

        var first: String? { days.map(\.day).min() }
        var last: String? { days.map(\.day).max() }
    }

    // MARK: Reading

    /// How the user's region writes a short date: "11/25" starts with the month, "25.11" with the day.
    static func localeOrder(_ locale: Locale = .current) -> DateOrder {
        let pattern = DateFormatter.dateFormat(fromTemplate: "dMy", options: 0, locale: locale) ?? "dd/MM/yyyy"
        let m = pattern.firstIndex(where: { $0 == "M" || $0 == "L" })
        let d = pattern.firstIndex(where: { $0 == "d" })
        if let m, let d { return m < d ? .monthFirst : .dayFirst }
        return .dayFirst
    }

    /// File bytes as text. Spreadsheets save UTF-8, UTF-16 (a BOM first) or a Windows code page, so those are tried in turn.
    static func decode(_ data: Data) -> String? {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) { return String(data: data, encoding: .utf16) }
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        return String(data: data, encoding: .windowsCP1251) ?? String(data: data, encoding: .isoLatin1)
    }

    static func parse(_ text: String, order requested: DateOrder? = nil, defaultOrder: DateOrder = .dayFirst,
                      profileUnit: WeightUnit, today: String = DayKey.today(), calendar: Calendar = .current) throws -> Result {
        guard text.utf8.count <= maxBytes else { throw Failure.tooBig }
        let table = rows(text)
        guard table.count >= 2 else { throw Failure.empty }
        let header = table[0].map(normalise)
        guard let dateCol = header.firstIndex(where: { isDate($0) }) else { throw Failure.noDateColumn }

        var used: Set<Int> = [dateCol]
        func find(_ words: [String]) -> Int? {
            for i in header.indices where !used.contains(i) {
                if words.contains(where: { !$0.isEmpty && header[i].contains($0) }) { used.insert(i); return i }
            }
            return nil
        }
        let skippedCol = find(skipWords)
        let tabletCol = find(tabletWords)
        let weightCol = find(weightWords)
        let waterCol = find(waterWords)
        let proteinCol = find(proteinWords)
        guard tabletCol != nil || skippedCol != nil || weightCol != nil || waterCol != nil || proteinCol != nil else {
            throw Failure.noKnownColumns
        }
        let unit = weightCol.flatMap { unitIn(header[$0]) }

        let body = Array(table.dropFirst().prefix(maxRows))
        // One pass for the date order: a part above 12 settles it.
        let dates = body.map { cell($0, dateCol) }
        let (order, isGuess) = settle(dates, requested: requested, defaultOrder: defaultOrder)

        var byDay: [String: Day] = [:]
        var skipped = 0
        for row in body {
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) { continue }
            guard let key = dayKey(cell(row, dateCol), order: order, today: today, calendar: calendar) else { skipped += 1; continue }
            var d = byDay[key] ?? Day(day: key)
            if let c = tabletCol, let t = tablet(cell(row, c)) { d.tablet = merge(d.tablet, t) }
            if let c = skippedCol, isYes(cell(row, c)), d.tablet == .none { d.tablet = .skipped }
            if let c = weightCol, let w = weight(cell(row, c), from: unit, to: profileUnit) { d.weight = w }
            if let c = waterCol, let w = whole(cell(row, c), max: 40) { d.water = max(d.water ?? 0, w) }
            if let c = proteinCol, let p = whole(cell(row, c), max: 500) { d.protein = max(d.protein ?? 0, p) }
            byDay[key] = d
        }
        // A skipped-column "yes" on a day that also has a tablet time never overrides the tablet.
        let days = byDay.values.filter { $0.tablet != .none || $0.weight != nil || $0.water != nil || $0.protein != nil }
            .sorted { $0.day < $1.day }
        guard !days.isEmpty else { throw Failure.noUsableRows }
        return Result(days: days, skippedRows: skipped, order: order, orderIsGuess: isGuess,
                      columns: Columns(tablet: tabletCol != nil || skippedCol != nil, weight: weightCol != nil,
                                       water: waterCol != nil, protein: proteinCol != nil), unit: unit)
    }

    /// Taken beats skipped when a day appears twice.
    private static func merge(_ a: PastDays.Tablet, _ b: PastDays.Tablet) -> PastDays.Tablet {
        if a == .taken || b == .taken { return .taken }
        if a == .skipped || b == .skipped { return .skipped }
        return .none
    }

    // MARK: CSV text

    /// Splits CSV text into rows of fields: quotes, doubled quotes, line breaks inside quotes, a BOM,
    /// and a comma, semicolon or tab between fields (Excel writes semicolons in many countries).
    static func rows(_ raw: String) -> [[String]] {
        var text = raw
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        let delimiter = delimiterOf(text)
        var out: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var chars = text.makeIterator()
        var pending = chars.next()
        while let c = pending {
            pending = chars.next()
            if quoted {
                if c == "\"" {
                    if pending == "\"" { field.append("\""); pending = chars.next() } else { quoted = false }
                } else { field.append(c) }
            } else if c == "\"" {
                quoted = true
            } else if c == delimiter {
                row.append(field); field = ""
            } else if c == "\n" || c == "\r\n" || c == "\r" {
                row.append(field); field = ""
                out.append(row); row = []
            } else {
                field.append(c)
            }
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); out.append(row) }
        return out.filter { !($0.count == 1 && $0[0].trimmingCharacters(in: .whitespaces).isEmpty) }
    }

    /// The delimiter that appears most often in the first line, outside quotes.
    static func delimiterOf(_ text: String) -> Character {
        var counts: [Character: Int] = [",": 0, ";": 0, "\t": 0]
        var quoted = false
        for c in text {
            if c == "\"" { quoted.toggle() }
            else if !quoted, c == "\n" || c == "\r" || c == "\r\n" { break }
            else if !quoted, counts[c] != nil { counts[c]! += 1 }
        }
        let best = counts.max { $0.value < $1.value }
        return (best?.value ?? 0) > 0 ? best!.key : ","
    }

    private static func cell(_ row: [String], _ i: Int) -> String {
        i < row.count ? row[i].trimmingCharacters(in: .whitespacesAndNewlines) : ""
    }

    // MARK: Headers

    static func normalise(_ s: String) -> String {
        let lowered = s.lowercased().folding(options: [.diacriticInsensitive], locale: nil)
        let spaced = lowered.map { $0.isLetter || $0.isNumber ? $0 : " " }
        return String(spaced).split(separator: " ").joined(separator: " ")
    }

    private static let dateWords = ["date", "day", "datum", "fecha", "data", "jour", "dag", "pvm", "tarih", "dato", "дата", "день", "日付", "날짜", "日期", "日"]
    private static let skipWords = ["skip", "пропуск", "pasad", "ausgelassen", "saut"]
    private static let tabletWords = ["tablet", "pill", "taken", "took", "medication", "rybelsus", "wegovy", "таблет", "принял", "прием", "приём",
                                      "tablette", "comprim", "compress", "pille", "pastilla", "錠剤", "복용", "药"]
    private static let weightWords = ["weight", "вес", "peso", "gewicht", "poids", "paino", "vekt", "vikt", "ağırlık", "kilo", "体重", "체중"]
    private static let waterWords = ["water", "вода", "воды", "wasser", "agua", "eau", "acqua", "agua", "água", "vesi", "vann", "vatten", "水", "물", "glass"]
    private static let proteinWords = ["protein", "белок", "белка", "proteina", "proteine", "eiweiss", "eiwit", "proteiini", "タンパク", "단백질", "蛋白"]

    private static func isDate(_ h: String) -> Bool {
        dateWords.contains { h == $0 || h.hasPrefix($0 + " ") || h.hasSuffix(" " + $0) } || h.contains("date")
    }

    private static func unitIn(_ header: String) -> WeightUnit? {
        let words = header.split(separator: " ").map(String.init)
        if words.contains(where: { ["kg", "kgs", "кг", "kilo", "kilos"].contains($0) }) { return .kg }
        if words.contains(where: { ["lb", "lbs", "pound", "pounds", "фунт", "фунтов"].contains($0) }) { return .lb }
        return nil
    }

    // MARK: Dates

    /// Day-first or month-first from the file itself, else from the request, else the phone's habit.
    static func settle(_ cells: [String], requested: DateOrder?, defaultOrder: DateOrder) -> (DateOrder, Bool) {
        var dayFirst = 0, monthFirst = 0, ambiguous = 0
        for c in cells {
            guard let p = parts(c), !p.yearFirst else { continue }
            if p.a > 12, p.b <= 12 { dayFirst += 1 }
            else if p.b > 12, p.a <= 12 { monthFirst += 1 }
            else if p.a != p.b { ambiguous += 1 }
        }
        if let requested { return (requested, false) }
        if dayFirst > 0, monthFirst == 0 { return (.dayFirst, false) }
        if monthFirst > 0, dayFirst == 0 { return (.monthFirst, false) }
        return (defaultOrder, ambiguous > 0)
    }

    private struct Parts { var a: Int; var b: Int; var c: Int; var yearFirst: Bool }

    /// Three numbers of a date, split on . / - or spaces; a time after "T" or a space is dropped.
    private static func parts(_ s: String) -> Parts? {
        let datePart = s.split(whereSeparator: { $0 == "T" || $0 == " " || $0 == "\u{00A0}" }).first.map(String.init) ?? s
        let pieces = datePart.split(whereSeparator: { $0 == "." || $0 == "/" || $0 == "-" }).map(String.init)
        guard pieces.count == 3, pieces.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) && $0.count <= 4 }),
              let x = Int(pieces[0]), let y = Int(pieces[1]), let z = Int(pieces[2]) else { return nil }
        return Parts(a: x, b: y, c: z, yearFirst: pieces[0].count == 4)
    }

    static func dayKey(_ s: String, order: DateOrder, today: String, calendar: Calendar = .current) -> String? {
        guard let p = parts(s) else { return nil }
        let year: Int, month: Int, day: Int
        if p.yearFirst { year = p.a; month = p.b; day = p.c }
        else {
            year = p.c < 100 ? 2000 + p.c : p.c
            if order == .dayFirst { day = p.a; month = p.b } else { month = p.a; day = p.b }
        }
        guard year >= earliestYear, (1...12).contains(month), (1...31).contains(day) else { return nil }
        let key = String(format: "%04d-%02d-%02d", year, month, day)
        // A date like 31 February is not a day: the round trip through the calendar catches it.
        guard let date = DayKey.date(key, calendar: calendar), DayKey.of(date, calendar: calendar) == key, key <= today else { return nil }
        return key
    }

    // MARK: Cells

    private static let yes: Set<String> = ["1", "yes", "y", "x", "✓", "✔", "✔︎", "☑", "☑︎", "true", "taken", "took", "done", "да", "+", "ja", "oui", "si", "sim", "はい", "예", "ok", "принял", "принята"]
    private static let skippedWords: Set<String> = ["skipped", "skip", "missed", "пропуск", "пропущено", "пропустил", "übersprungen", "saltada", "sautée", "saltato"]

    private static func isYes(_ s: String) -> Bool { yes.contains(normaliseCell(s)) }

    private static func normaliseCell(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().folding(options: [.diacriticInsensitive], locale: nil)
    }

    /// A tablet cell: a tick or yes means taken, a time or timestamp means taken, "skipped" means skipped,
    /// "no", "0" and empty mean nothing was said.
    static func tablet(_ raw: String) -> PastDays.Tablet? {
        let s = normaliseCell(raw)
        if s.isEmpty { return nil }
        if skippedWords.contains(s) { return .skipped }
        if yes.contains(s) { return .taken }
        // "08:00" or "2026-11-20T08:00:00Z" is when the tablet was taken.
        if s.contains(":"), s.first?.isNumber == true { return .taken }
        if parts(s) != nil, s.contains("t") { return .taken }
        return nil
    }

    /// A weight in the profile's unit. A kg/lb in the header converts; a value outside a person's range is dropped.
    static func weight(_ raw: String, from file: WeightUnit?, to unit: WeightUnit) -> Double? {
        let cleaned = raw.lowercased().replacingOccurrences(of: "kg", with: "").replacingOccurrences(of: "lbs", with: "")
            .replacingOccurrences(of: "lb", with: "").replacingOccurrences(of: "кг", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: "").replacingOccurrences(of: " ", with: "")
        guard var v = Logic.parsePositive(cleaned) else { return nil }
        if let file, file != unit { v = file == .lb ? v / 2.2046226218 : v * 2.2046226218 }
        let range: ClosedRange<Double> = unit == .kg ? 20...400 : 44...880
        guard range.contains(v) else { return nil }
        return (v * 10).rounded() / 10
    }

    /// A whole number of glasses or grams, rounded; zero and anything above `max` are dropped.
    static func whole(_ raw: String, max limit: Int) -> Int? {
        let digits = raw.replacingOccurrences(of: "g", with: "").replacingOccurrences(of: "г", with: "")
        guard let v = Logic.parsePositive(digits.trimmingCharacters(in: .whitespaces)) else { return nil }
        let n = Int(v.rounded())
        return (1...limit).contains(n) ? n : nil
    }
}

extension CSVImport.Failure {
    /// One plain sentence for the person, in their language.
    var text: String {
        switch self {
        case .tooBig: String(localized: "That file is too large. Dawnwell reads files up to 2 MB.")
        case .empty: String(localized: "That file has no rows to read.")
        case .noDateColumn: String(localized: "Add a first row with a Date column, for example: Date, Weight, Tablet.")
        case .noKnownColumns: String(localized: "Dawnwell found dates but no Tablet, Weight, Water or Protein column.")
        case .noUsableRows: String(localized: "None of the rows had a date up to today that Dawnwell could read.")
        }
    }
}

/// What importing did, for the message after.
struct CSVImportSummary: Equatable {
    var tablets = 0
    var weights = 0
    var water = 0
    var protein = 0
    /// Cells left alone because the day already had that answer.
    var kept = 0

    var total: Int { tablets + weights + water + protein }
}

extension Repository {
    /// Adds what the file says to days that have nothing there yet. Never replaces or deletes. One save at the end.
    @discardableResult
    func importDays(_ days: [CSVImport.Day], profile p: Profile) -> CSVImportSummary {
        var summary = CSVImportSummary()
        let status = PastDays.status(of: days.map(\.day), in: snapshot())
        for d in days {
            let st = status[d.day] ?? PastDays.Status()
            if d.tablet != .none {
                if st.tablet == .none {
                    let log = day(d.day)
                    switch d.tablet {
                    case .taken: log.takenAt = PastDays.takenAt(d.day, hour: p.doseHour, minute: p.doseMinute); log.skipped = false
                    case .skipped: log.skipped = true
                    case .none: break
                    }
                    log.updatedAt = Date()
                    summary.tablets += 1
                } else { summary.kept += 1 }
            }
            if let w = d.weight {
                if st.weight == nil {
                    context.insert(WeightEntry(day: d.day, value: w, at: PastDays.time(on: d.day) ?? Date()))
                    summary.weights += 1
                } else { summary.kept += 1 }
            }
            if let glasses = d.water {
                if st.water == 0 { let log = day(d.day); log.water = glasses; log.updatedAt = Date(); summary.water += 1 }
                else { summary.kept += 1 }
            }
            if let grams = d.protein {
                if st.foods == 0 {
                    context.insert(FoodEntry(day: d.day, name: CSVImport.proteinName, protein: grams, meal: .snack,
                                             at: PastDays.time(on: d.day) ?? Date()))
                    summary.protein += 1
                } else { summary.kept += 1 }
            }
        }
        if summary.total > 0 { save() }
        return summary
    }
}
