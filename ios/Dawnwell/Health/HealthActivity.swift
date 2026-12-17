import Foundation
import HealthKit
import Observation

/// Reads steps and strength workouts from Apple Health. Like `HealthWeight`, Dawnwell only reads, and keeps
/// the numbers in memory: they are never saved to the store, so they never reach iCloud or a backup file
/// (App Review Guideline 5.1.3(ii)).
@MainActor
@Observable
final class HealthActivity {
    static let shared = HealthActivity()

    /// A setting, not health data, so it lives in UserDefaults and not in the store.
    static let enabledKey = "healthActivityEnabled"
    /// Two weeks: this week and the one before.
    static let lookBackDays = 14

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }
    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// Steps by day and strength workouts from the last two weeks. In memory only.
    private(set) var steps: [String: Int] = [:]
    private(set) var workouts: [Movement.Workout] = []

    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private let stepType = HKQuantityType(.stepCount)
    @ObservationIgnored private let strengthTypes: Set<HKWorkoutActivityType> = [.traditionalStrengthTraining, .functionalStrengthTraining]

    /// Ask for read access, then read.
    func connect() async {
        guard Self.isAvailable else { return }
        do {
            try await store.requestAuthorization(toShare: [], read: [stepType, HKObjectType.workoutType()])
        } catch {
            return
        }
        Self.isEnabled = true
        await refresh()
    }

    /// Read again from Health, e.g. when the card comes up.
    func refresh(now: Date = Date()) async {
        guard Self.isAvailable, Self.isEnabled else { steps = [:]; workouts = []; return }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -(Self.lookBackDays - 1), to: now) ?? now)
        async let s = readSteps(from: start, now: now, calendar: calendar)
        async let w = readWorkouts(from: start, calendar: calendar)
        steps = (try? await s) ?? [:]
        workouts = (try? await w) ?? []
    }

    private func readSteps(from start: Date, now: Date, calendar: Calendar) async throws -> [String: Int] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil)
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: stepType, predicate: predicate),
            options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(day: 1))
        let collection = try await query.result(for: store)
        var out: [String: Int] = [:]
        collection.enumerateStatistics(from: start, to: now) { stats, _ in
            let count = stats.sumQuantity()?.doubleValue(for: .count()) ?? 0
            if count > 0 { out[DayKey.of(stats.startDate, calendar: calendar)] = Int(count.rounded()) }
        }
        return out
    }

    private func readWorkouts(from start: Date, calendar: Calendar) async throws -> [Movement.Workout] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)], sortDescriptors: [SortDescriptor(\.startDate)])
        return try await descriptor.result(for: store)
            .filter { strengthTypes.contains($0.workoutActivityType) }
            .map { Movement.Workout(day: DayKey.of($0.startDate, calendar: calendar), minutes: Int(($0.duration / 60).rounded())) }
    }
}
