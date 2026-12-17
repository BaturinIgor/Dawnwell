import SwiftData
import SwiftUI

/// What the tablets cost: the price of a pack and how many tablets it holds, times the tablets logged.
/// The two numbers stay on this phone (a device setting); nothing here is advice.
struct CostView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(MedicationCost.priceKey) private var price = 0.0
    @AppStorage(MedicationCost.tabletsKey) private var tablets = 0
    @Query private var days: [DayLog]
    @State private var priceText = ""
    @State private var tabletsText = ""

    private var summary: MedicationCost.Summary? {
        MedicationCost.summary(price: price, tablets: tablets, takenDays: days.filter { $0.takenAt != nil }.map(\.day), today: DayKey.today())
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Price of a pack", text: $priceText)
                        .keyboardType(.decimalPad)
                        .accessibilityIdentifier("cost-price")
                    TextField("Tablets in a pack", text: $tabletsText)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("cost-tablets")
                } header: {
                    Text("Your pack")
                } footer: {
                    Text("Type what you pay. Dawnwell multiplies it by the tablets you log. It stays on this phone.")
                }
                if let s = summary {
                    let n = s.tabletsLastMonth
                    let total = s.tabletsTotal
                    Section {
                        title("One tablet", MedicationCost.money(s.perTablet))
                        title("Last 30 days", MedicationCost.money(s.lastMonth), detail: Text("Tablets logged: \(n)"))
                        title("In total", MedicationCost.money(s.total), detail: Text("Tablets logged: \(total)"))
                    } header: {
                        Text("What you have spent")
                    }
                    .accessibilityIdentifier("cost-summary")
                } else if price > 0 || tablets > 0 {
                    Section { Text("Add both numbers to see the cost.").foregroundStyle(Palette.muted) }
                }
                if price > 0 || tablets > 0 {
                    Section {
                        Button("Clear", role: .destructive) {
                            price = 0; tablets = 0; priceText = ""; tabletsText = ""
                        }
                    }
                }
            }
            .navigationTitle("Cost of your tablets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onAppear {
                if price > 0 { priceText = price.formatted(.number.grouping(.never).precision(.fractionLength(0...2))) }
                if tablets > 0 { tabletsText = String(tablets) }
            }
            .onChange(of: priceText) { _, new in
                let v = MedicationCost.parse(new) ?? 0
                price = v <= MedicationCost.maxPrice ? v : 0
            }
            .onChange(of: tabletsText) { _, new in
                let v = Int(new.trimmingCharacters(in: .whitespaces)) ?? 0
                tablets = (0...MedicationCost.maxTablets).contains(v) ? v : 0
            }
        }
    }

    private func title(_ name: LocalizedStringKey, _ value: String, detail: Text? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                if let detail { detail.font(.footnote).foregroundStyle(Palette.muted) }
            }
            Spacer()
            Text(value).font(.system(size: 17, weight: .heavy)).foregroundStyle(Palette.ink)
        }
        .accessibilityElement(children: .combine)
    }
}
