import SwiftData
import SwiftUI

struct LogFoodView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let day: String
    @State private var meal = Meal.at(Date())
    @State private var query = ""
    @State private var picked: Set<String> = []
    @State private var customName = ""
    @State private var customGrams = ""
    @State private var pickedUsual: Set<String> = []
    @Query private var history: [FoodEntry]

    init(day: String) {
        self.day = day
        let since = Calendar.current.date(byAdding: .day, value: -FoodHistory.windowDays, to: Date()) ?? .distantPast
        _history = Query(filter: #Predicate<FoodEntry> { $0.at >= since }, sort: \.at, order: .reverse)
    }

    /// Meals this person logs again and again. Left out while searching, so a search shows only what matches.
    private var usuals: [FoodHistory.Usual] {
        query.trimmingCharacters(in: .whitespaces).isEmpty
            ? FoodHistory.usuals(history.map { FoodHistory.Row(name: $0.name, protein: $0.protein, at: $0.at) })
            : []
    }
    private var chosenUsual: [FoodHistory.Usual] { usuals.filter { pickedUsual.contains($0.id) } }

    private var list: [Food] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return Catalog.foods
            .filter { q.isEmpty || $0.displayName.lowercased().contains(q) || $0.name.lowercased().contains(q) }
            .sorted { $0.protein > $1.protein }
    }

    private var chosen: [Food] { Catalog.foods.filter { picked.contains($0.name) } }
    private var custom: (name: String, protein: Int)? {
        let name = customName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return nil }
        // Protein is optional: many people just write down what they ate.
        return (name, max(0, Int(customGrams.trimmingCharacters(in: .whitespaces)) ?? 0))
    }
    private var total: Int { chosen.reduce(0) { $0 + $1.protein } + chosenUsual.reduce(0) { $0 + $1.protein } + (custom?.protein ?? 0) }
    private var count: Int { chosen.count + chosenUsual.count + (custom == nil ? 0 : 1) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Meal", selection: $meal) {
                        ForEach(Meal.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    Text("Smaller, protein-first meals are often easier on your stomach.")
                        .font(.footnote)
                        .foregroundStyle(Palette.warmInk)
                        .listRowBackground(Palette.warmSoft)
                }
                Section {
                    TextField("e.g. Oatmeal with yogurt and berries", text: $customName, axis: .vertical)
                        .lineLimit(1...4)
                        .accessibilityIdentifier("food-text")
                    TextField("Protein in grams, if you know it", text: $customGrams).keyboardType(.numberPad)
                } header: {
                    Text("What did you eat?")
                } footer: {
                    Text("Write it in your own words. Or pick foods below to count protein.")
                }
                if !usuals.isEmpty {
                    Section {
                        ForEach(usuals) { u in
                            let on = pickedUsual.contains(u.id)
                            Button {
                                if on { pickedUsual.remove(u.id) } else { pickedUsual.insert(u.id) }
                            } label: {
                                HStack(spacing: 12) {
                                    Text(Loc.text(u.name)).font(.system(size: 15, weight: .bold)).foregroundStyle(Palette.ink)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    if u.protein > 0 {
                                        let protein = u.protein
                                        Text("\(protein) g").font(.system(size: 15, weight: .heavy)).foregroundStyle(Palette.warmDark)
                                    }
                                    Image(systemName: on ? "checkmark.circle.fill" : "plus.circle")
                                        .font(.system(size: 26))
                                        .foregroundStyle(Palette.accentText)
                                }
                                .frame(minHeight: 52)
                            }
                            .accessibilityLabel(on ? Text("Remove \(Loc.text(u.name))") : Text("Add \(Loc.text(u.name))"))
                            .accessibilityIdentifier("usual-food")
                        }
                    } header: {
                        Text("Your usual")
                    }
                }
                Section {
                    ForEach(list) { f in
                        let on = picked.contains(f.name)
                        Button {
                            if on { picked.remove(f.name) } else { picked.insert(f.name) }
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f.displayName).font(.system(size: 15, weight: .bold)).foregroundStyle(Palette.ink)
                                    Text(f.displayPortion).font(.footnote).foregroundStyle(Palette.muted)
                                }
                                Spacer()
                                Text("\(f.protein) g").font(.system(size: 15, weight: .heavy)).foregroundStyle(Palette.warmDark)
                                Image(systemName: on ? "checkmark.circle.fill" : "plus.circle")
                                    .font(.system(size: 26))
                                    .foregroundStyle(Palette.accentText)
                            }
                            .frame(minHeight: 52)
                        }
                        .accessibilityLabel(on ? Text("Remove \(f.displayName), \(f.protein) grams protein") : Text("Add \(f.displayName), \(f.protein) grams protein"))
                    }
                }
            }
            .searchable(text: $query, prompt: "Search foods")
            .navigationTitle("Add food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(count) items · \(meal.label)").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
                        Text("+\(total) g protein").font(.system(size: 20, weight: .heavy)).foregroundStyle(Palette.ink)
                    }
                    Spacer()
                    Button("Add") {
                        // A past day's food is placed at that meal's usual time on that day.
                        let at = day == DayKey.today() ? Date() : (PastDays.time(on: day, meal: meal) ?? Date())
                        Repository(context: context).addFoods(chosen, usual: chosenUsual, custom: custom, meal: meal, day: day, at: at)
                        Analytics.send(.entryAdded, day == DayKey.today() ? ["section": "meals"] : ["section": "meals", "from": "past"])
                        dismiss()
                    }
                    .buttonStyle(FilledButtonStyle())
                    .frame(width: 120)
                    .disabled(count == 0)
                    .opacity(count == 0 ? 0.5 : 1)
                }
                .padding(Metrics.gutter)
                .background(.bar)
            }
        }
    }
}
