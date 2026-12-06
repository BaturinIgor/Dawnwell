import SwiftData
import SwiftUI

/// A spreadsheet the user picked, read as text.
struct SpreadsheetFile: Identifiable {
    let id = UUID()
    let text: String
}

/// Shows what Dawnwell found in a spreadsheet before anything is written, then imports on "Import".
struct SpreadsheetImportView: View {
    let file: SpreadsheetFile
    /// Called with what was added, after the sheet closes.
    let onImported: (CSVImportSummary) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var order: CSVImport.DateOrder?
    @State private var failed: String?

    private var repo: Repository { Repository(context: context) }
    private var unit: WeightUnit { repo.profile().weightUnit }

    private var parsed: Result<CSVImport.Result, CSVImport.Failure> {
        Result { try CSVImport.parse(file.text, order: order, defaultOrder: CSVImport.localeOrder(), profileUnit: unit) }
            .mapError { $0 as? CSVImport.Failure ?? .empty }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.gap) {
                    switch parsed {
                    case .success(let r): found(r)
                    case .failure(let f): problem(f.text)
                    }
                }
                .padding(Metrics.gutter)
            }
            .background(Palette.bg)
            .navigationTitle("Import a spreadsheet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func problem(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text).font(.subheadline).foregroundStyle(Palette.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button("Close") { dismiss() }.buttonStyle(FilledButtonStyle(kind: .secondary))
        }
        .card()
    }

    private func found(_ r: CSVImport.Result) -> some View {
        let days = r.days.count
        let from = r.first.flatMap { DayKey.date($0) }?.formatted(.dateTime.day().month(.abbreviated).year()) ?? ""
        let to = r.last.flatMap { DayKey.date($0) }?.formatted(.dateTime.day().month(.abbreviated).year()) ?? ""
        return VStack(alignment: .leading, spacing: Metrics.gap) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Days found: \(days)").font(.system(size: 17, weight: .heavy)).foregroundStyle(Palette.ink)
                Text("From \(from) to \(to)").font(.subheadline).foregroundStyle(Palette.inkSoft)
                if r.columns.tablet { row(Text("Tablet days"), r.days.filter { $0.tablet != .none }.count) }
                if r.columns.weight { row(Text("Weights"), r.days.filter { $0.weight != nil }.count) }
                if r.columns.water { row(Text("Water days"), r.days.filter { $0.water != nil }.count) }
                if r.columns.protein { row(Text("Protein days"), r.days.filter { $0.protein != nil }.count) }
            }
            .card()

            if r.orderIsGuess {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Dates like 03/11/2026 can be read two ways. Choose how your sheet writes them.")
                        .font(.footnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    Picker("Date order", selection: Binding(get: { order ?? r.order }, set: { order = $0 })) {
                        Text("Day first").tag(CSVImport.DateOrder.dayFirst)
                        Text("Month first").tag(CSVImport.DateOrder.monthFirst)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("import-date-order")
                }
                .card()
            }

            if r.skippedRows > 0 {
                let count = r.skippedRows
                Text("Rows left out because their date could not be read: \(count)")
                    .font(.footnote).foregroundStyle(Palette.muted)
            }
            if let fileUnit = r.unit, fileUnit != unit {
                let from = fileUnit.rawValue, to = unit.rawValue
                Text("Weights are converted from \(from) to \(to).").font(.footnote).foregroundStyle(Palette.muted)
            }
            Text("Nothing you already logged is replaced. A copy of your data is kept first.")
                .font(.footnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            if let failed { Text(failed).font(.footnote.weight(.semibold)).foregroundStyle(Palette.warmInk) }

            Button("Import") { run(r) }
                .buttonStyle(FilledButtonStyle())
                .accessibilityIdentifier("import-confirm")
        }
    }

    private func row(_ title: Text, _ count: Int) -> some View {
        HStack {
            title.font(.subheadline).foregroundStyle(Palette.ink)
            Spacer()
            Text(verbatim: String(count)).font(.subheadline.weight(.bold)).foregroundStyle(Palette.ink)
        }
        .frame(minHeight: 28)
    }

    private func run(_ r: CSVImport.Result) {
        do {
            let summary = try DataSafety.importSpreadsheet(r.days, repo: repo, copies: .standard)
            dismiss()
            onImported(summary)
        } catch {
            failed = String(localized: "Nothing was changed. Your data could not be copied first, so it was left as it is.")
        }
    }
}
