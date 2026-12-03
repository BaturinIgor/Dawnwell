import Foundation
import HealthKit
import SwiftData

/// Sends weight, water and protein the user logged in Dawnwell to Apple Health, when turned on.
/// Writing only: nothing from Health is saved in Dawnwell's store.
@MainActor
enum HealthWriter {
    private static let store = HKHealthStore()
    private static let types: [HealthExport.Kind: HKQuantityType] = [
        .weight: HKQuantityType(.bodyMass), .water: HKQuantityType(.dietaryWater), .protein: HKQuantityType(.dietaryProtein),
    ]
    private static var running = false

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: HealthExport.enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: HealthExport.enabledKey) }
    }

    /// Asks for write access, then writes the recent days. Returns false when Health is not available or access was not given.
    static func turnOn(repo: Repository) async -> Bool {
        guard HealthWeight.isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: Set(types.values), read: [])
        } catch {
            return false
        }
        let any = types.values.contains { store.authorizationStatus(for: $0) == .sharingAuthorized }
        isEnabled = any
        if any {
            UserDefaults.standard.removeObject(forKey: HealthExport.writtenKey)
            await sync(repo: repo)
        }
        return any
    }

    static func turnOff() {
        isEnabled = false
        UserDefaults.standard.removeObject(forKey: HealthExport.writtenKey)
    }

    /// Writes what changed. Safe to call often.
    static func sync(repo: Repository) async {
        guard isEnabled, HealthWeight.isAvailable, !running else { return }
        running = true
        defer { running = false }
        var written = (UserDefaults.standard.dictionary(forKey: HealthExport.writtenKey) as? [String: Double]) ?? [:]
        written = HealthExport.pruned(written)
        for w in HealthExport.writes(from: repo.snapshot(), written: written) {
            guard let type = types[w.kind], store.authorizationStatus(for: type) == .sharingAuthorized else { continue }
            if w.value == 0 {
                if await remove(w, type: type) { written[w.syncID] = nil }
            } else if await save(w, type: type) {
                written[w.syncID] = w.value
            }
        }
        UserDefaults.standard.set(written, forKey: HealthExport.writtenKey)
    }

    private static func save(_ w: HealthExport.Write, type: HKQuantityType) async -> Bool {
        guard let day = DayKey.date(w.day) else { return false }
        let unit: HKUnit = switch w.kind {
        case .weight: .gramUnit(with: .kilo)
        case .water: .literUnit(with: .milli)
        case .protein: .gram()
        }
        // Weight at noon of its day; daily totals span the whole day.
        let start = w.kind == .weight ? (Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day) : day
        let end = w.kind == .weight ? start : (Calendar.current.date(byAdding: .day, value: 1, to: day)?.addingTimeInterval(-1) ?? day)
        let sample = HKQuantitySample(type: type, quantity: HKQuantity(unit: unit, doubleValue: w.value), start: start, end: end,
                                      metadata: [HKMetadataKeySyncIdentifier: w.syncID,
                                                 HKMetadataKeySyncVersion: Int(Date().timeIntervalSince1970)])
        return (try? await store.save(sample)) != nil
    }

    private static func remove(_ w: HealthExport.Write, type: HKQuantityType) async -> Bool {
        let predicate = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [w.syncID])
        return (try? await store.deleteObjects(of: type, predicate: predicate)) != nil
    }
}
