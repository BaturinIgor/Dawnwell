import Foundation
import SwiftData

/// Second stored shape (1.3): bowel movements on the day, body measurements and progress photos.
/// A copy of SchemaV1 plus additions only, so the move from V1 is a lightweight migration that keeps every row.
/// The same rules as V1: every property has a default, nothing is unique, no relationships.
enum SchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [Profile.self, DayLog.self, FoodEntry.self, SymptomEntry.self, WeightEntry.self, DoseChange.self,
         BodyMeasure.self, ProgressPhoto.self]
    }

    @Model
    final class Profile {
        var createdAt: Date = Date()
        var onboarded: Bool = false
        var medicationRaw: String = Medication.oralSemaglutide.rawValue
        var doseLabel: String = ""
        var doseHour: Int = 7
        var doseMinute: Int = 0
        var waitMinutes: Int = 30
        var proteinTarget: Int = 100
        var fiberTarget: Int = 25
        var waterTarget: Int = 8
        var weightUnitRaw: String = WeightUnit.lb.rawValue
        var startWeight: Double? = nil
        var goalWeight: Double? = nil
        var tabletsLeft: Int? = nil
        var remindTablet: Bool = true
        var remindWaitOver: Bool = true
        var remindProtein: Bool = true
        var remindRefill: Bool = false
        var questions: String = ""

        init() {}

        var medication: Medication {
            get { Medication(rawValue: medicationRaw) ?? .other }
            set { medicationRaw = newValue.rawValue }
        }

        var weightUnit: WeightUnit {
            get { WeightUnit(rawValue: weightUnitRaw) ?? .lb }
            set { weightUnitRaw = newValue.rawValue }
        }
    }

    @Model
    final class DayLog {
        var day: String = ""
        var takenAt: Date? = nil
        var skipped: Bool = false
        var water: Int = 0
        var fiber: Int = 0
        var foodNoise: Int? = nil
        var strength: Int = 0
        var updatedAt: Date = Date()
        /// Bowel movements that day. Nil when nothing was logged, so "none" and "not logged" differ.
        var bowel: Int? = nil

        init(day: String) { self.day = day }
    }

    @Model
    final class FoodEntry {
        var entryID: UUID = UUID()
        var day: String = ""
        var name: String = ""
        var protein: Int = 0
        var mealRaw: String = Meal.snack.rawValue
        var at: Date = Date()

        init(day: String, name: String, protein: Int, meal: Meal, at: Date = Date()) {
            self.day = day
            self.name = name
            self.protein = protein
            self.mealRaw = meal.rawValue
            self.at = at
        }

        var meal: Meal { Meal(rawValue: mealRaw) ?? .snack }
    }

    @Model
    final class SymptomEntry {
        var day: String = ""
        var kindRaw: String = SymptomKind.nausea.rawValue
        var severity: Int = 2
        var triggers: [String] = []
        var note: String = ""
        var at: Date = Date()

        init(day: String, kind: SymptomKind, severity: Int = 2, triggers: [String] = [], note: String = "", at: Date = Date()) {
            self.day = day
            self.kindRaw = kind.rawValue
            self.severity = severity
            self.triggers = triggers
            self.note = note
            self.at = at
        }

        var kind: SymptomKind { SymptomKind(rawValue: kindRaw) ?? .nausea }
    }

    @Model
    final class WeightEntry {
        var day: String = ""
        var value: Double = 0
        var at: Date = Date()

        init(day: String, value: Double, at: Date = Date()) {
            self.day = day
            self.value = value
            self.at = at
        }
    }

    @Model
    final class DoseChange {
        var label: String = ""
        var from: String = ""
        var at: Date = Date()

        init(label: String, from: String, at: Date = Date()) {
            self.label = label
            self.from = from
            self.at = at
        }
    }

    /// A tape measurement (waist, hips…), always stored in centimetres; shown in inches for pound users.
    @Model
    final class BodyMeasure {
        var day: String = ""
        var kindRaw: String = BodyPart.waist.rawValue
        var value: Double = 0
        var at: Date = Date()

        init(day: String, kind: BodyPart, centimetres: Double, at: Date = Date()) {
            self.day = day
            self.kindRaw = kind.rawValue
            self.value = centimetres
            self.at = at
        }

        var kind: BodyPart { BodyPart(rawValue: kindRaw) ?? .waist }
    }

    /// A progress photo. The picture is kept outside the database file and syncs to the user's own iCloud.
    @Model
    final class ProgressPhoto {
        var photoID: UUID = UUID()
        var day: String = ""
        var at: Date = Date()
        @Attribute(.externalStorage) var image: Data = Data()
        var note: String = ""

        init(day: String, image: Data, at: Date = Date()) {
            self.day = day
            self.image = image
            self.at = at
        }
    }
}

typealias Profile = SchemaV2.Profile
typealias DayLog = SchemaV2.DayLog
typealias FoodEntry = SchemaV2.FoodEntry
typealias SymptomEntry = SchemaV2.SymptomEntry
typealias WeightEntry = SchemaV2.WeightEntry
typealias DoseChange = SchemaV2.DoseChange
typealias BodyMeasure = SchemaV2.BodyMeasure
typealias ProgressPhoto = SchemaV2.ProgressPhoto

/// The store the app opens now.
typealias CurrentSchema = SchemaV2

enum DawnwellMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self] }
    /// V2 only adds: lightweight, every V1 row is kept as it is.
    static var stages: [MigrationStage] { [.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)] }
}
