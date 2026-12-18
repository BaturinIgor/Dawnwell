# Graph Report - ios  (2026-12-18)

## Corpus Check
- 166 files · ~259,912 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 83 file(s) not represented in the graph (top: .strings 57, .stringsdict 19, .entitlements 2)

## Summary
- 2225 nodes · 5271 edges · 113 communities (84 shown, 29 thin omitted)
- Extraction: 92% EXTRACTED · 8% INFERRED · 0% AMBIGUOUS · INFERRED: 441 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `eda444ff`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- XCTestCase
- VisitSummary
- DesignScreen
- .writes
- Analytics
- SymptomKind
- .make
- Identifiable
- .start
- FilledButtonStyle
- PastDays
- MovementTests
- TravelTimeTests
- PastDaysView
- appstore.py
- PaletteTests
- .summary
- Plus
- String
- LocalCopies
- HealthImport
- .of
- LocalizationTests
- .make
- TodayView
- Repository
- Snapshot
- RoughDayTests
- ProgressStats
- XCTest
- DataView
- View
- .tablet
- CSVImportTests
- localize.py
- EarlierMedicineTests
- Foundation
- SnapshotEntry
- Event
- Group
- Failure
- LearnContent
- profile
- MiniCounter
- .streak
- .testIntentsWriteToTheStore
- TakeTabletIntent
- SwiftData
- Source
- .make
- PlusTests
- WidgetSnapshot
- ReportView
- release.py
- SpreadsheetImportView
- FoodHistoryTests
- ReminderPlanTests
- .protein
- .profile
- FoodHistory
- NotificationActions
- String
- Food
- .birthControlNote
- RestoreTests
- WeightUnit
- SchemaV2
- OnboardingView
- DesignCatalogUITests
- ScreenshotTests
- TabletState
- .makeContainer
- BodyCard
- .snapshot
- .mailURL
- ASC
- .load
- .decode
- PastDaysRepositoryTests
- LogFoodView
- Plan
- BodyPart
- String
- Kind
- PlusTests.swift
- date
- .state
- .reason
- Meal
- ProgressPhoto
- Medication
- .parsePositive
- ZeroWaitTests
- RepositoryTests
- ZeroWaitTests.swift
- BodyMeasure
- Thumb
- CSVImportSummary
- Profile
- Feature
- DawnwellApp
- Stage
- .sync
- PromoVideoTests
- check
- Run
- CloudSchema.swift
- add_firebase_config.sh
- sync_age_rating
- boot_morning.sh

## God Nodes (most connected - your core abstractions)
1. `Repository` - 87 edges
2. `Snapshot` - 69 edges
3. `PastDaysView` - 57 edges
4. `TodayView` - 44 edges
5. `SwiftData` - 43 edges
6. `CSVImport` - 43 edges
7. `SymptomKind` - 38 edges
8. `main()` - 37 edges
9. `FilledButtonStyle` - 36 edges
10. `XCTest` - 36 edges

## Surprising Connections (you probably didn't know these)
- `snapshot()` --calls--> `Snapshot`  [INFERRED]
  DawnwellTests/WidgetSnapshotTests.swift → Dawnwell/Data/Backup.swift
- `.body` --calls--> `Group`  [INFERRED]
  DawnwellWidgets/TodayWidgets.swift → Dawnwell/Model/Plus.swift
- `.body` --calls--> `Group`  [INFERRED]
  DawnwellWidgets/TodayWidgets.swift → Dawnwell/Model/Plus.swift
- `.body` --references--> `WaitAttributes`  [INFERRED]
  DawnwellWidgets/WaitLiveActivity.swift → Shared/WaitActivity.swift
- `sampleSnapshot()` --references--> `Snapshot`  [EXTRACTED]
  DawnwellTests/DataSafetyTests.swift → Dawnwell/Data/Backup.swift

## Import Cycles
- None detected.

## Communities (113 total, 29 thin omitted)

### Community 0 - "XCTestCase"
Cohesion: 0.05
Nodes (27): ProgressScreen, .body, .repo, CSVExport, DoseHistory, .currentDay, File, Numbers (+19 more)

### Community 1 - "VisitSummary"
Cohesion: 0.05
Nodes (22): CoreImage.CIFilterBuiltins, .body, ReportCharts, .hasAnything, Tablet, none, skipped, taken (+14 more)

### Community 2 - "DesignScreen"
Cohesion: 0.05
Nodes (31): DesignFlags, .alert, .initialTab, .onboardingStep, .plus, DesignPresenter, DesignScreen, .content (+23 more)

### Community 3 - ".writes"
Cohesion: 0.07
Nodes (22): HealthWriter, .isEnabled, BodyStats, Bowel, Length, Part, .change, .latest (+14 more)

### Community 4 - "Analytics"
Cohesion: 0.06
Nodes (11): Analytics, .configPath, .isAvailable, .isDebugOrSimulator, BuildType, appstore, debug, testflight (+3 more)

### Community 5 - "SymptomKind"
Cohesion: 0.07
Nodes (28): DayLog, DoseChange, FoodEntry, .meal, Profile, .medication, .weightUnit, SchemaV1 (+20 more)

### Community 6 - ".make"
Cohesion: 0.09
Nodes (18): Finding, ateEarly, food, lateMeal, noiseAfterChange, protein, .text, trigger (+10 more)

### Community 7 - "Identifiable"
Cohesion: 0.05
Nodes (30): Charts, PastDayRoute, CustomRemindersView, .body, Source, appStore, bluesky, clinician (+22 more)

### Community 8 - ".start"
Cohesion: 0.07
Nodes (14): ActivityKit, WaitActivityController, WaitTimerTests, TodayWidget, WeekWidget, DawnwellWidgets, .body, LockScreenWait (+6 more)

### Community 9 - "FilledButtonStyle"
Cohesion: 0.08
Nodes (20): .editor, .earlierMedicineCard, .feelingsCard, .body, .acquisitionCard, .pastDaysCard, ChipView, .body (+12 more)

### Community 10 - "PastDays"
Cohesion: 0.09
Nodes (11): .body, .dayHeading, .daysStage, .range, PastDays, Status, .isEmpty, Tablet (+3 more)

### Community 11 - "MovementTests"
Cohesion: 0.09
Nodes (9): HealthActivity, .isAvailable, .isEnabled, Movement, Period, Summary, Workout, MovementTests (+1 more)

### Community 13 - "PastDaysView"
Cohesion: 0.09
Nodes (12): PastDaysView, .body, .doseLines, .dosesStage, .earliestAllowed, .everyDayQuestion, .pager, .profile (+4 more)

### Community 14 - "appstore.py"
Cohesion: 0.14
Nodes (29): all_territories(), editable_app_info(), editable_version(), main(), ref(), sync_app_availability(), sync_app_flags(), sync_app_info_texts() (+21 more)

### Community 15 - "PaletteTests"
Cohesion: 0.08
Nodes (9): CardModifier, Color, Contrast, Metrics, Pair, PaletteHex, PaletteTests, .onAccent (+1 more)

### Community 16 - ".summary"
Cohesion: 0.10
Nodes (7): CostView, .body, .summary, MedicationCost, Summary, MedicationCostTests, .cal

### Community 17 - "Plus"
Cohesion: 0.10
Nodes (10): PaywallView, .body, .selected, .trialOffered, DoseStep, Plus, PlusStore, .lifetime (+2 more)

### Community 18 - "String"
Cohesion: 0.16
Nodes (10): Columns, CSVImport, DateOrder, dayFirst, monthFirst, Day, Parts, Result (+2 more)

### Community 19 - "LocalCopies"
Cohesion: 0.14
Nodes (10): DataSafety, Copy, .id, LocalCopies, .standard, Reason, beforeImport, beforeRestore (+2 more)

### Community 20 - "HealthImport"
Cohesion: 0.12
Nodes (7): HealthWeight, .isAvailable, .isEnabled, Entry, HealthImport, Sample, HealthImportTests

### Community 21 - ".of"
Cohesion: 0.14
Nodes (10): .doseHistory, .nextStep, .latestAllowed, .start, .yesterday, .body, Palette, DayKeyTests (+2 more)

### Community 22 - "LocalizationTests"
Cohesion: 0.12
Nodes (3): LocalizationTests, ReleaseReadinessTests, .info

### Community 23 - ".make"
Cohesion: 0.15
Nodes (6): WidgetSync, at(), day(), key(), snapshot(), WidgetSnapshotTests

### Community 24 - "TodayView"
Cohesion: 0.11
Nodes (16): .body, PhotoView, .body, TodayView, .noiseCard, .offerPastDays, .profile, .protein (+8 more)

### Community 25 - "Repository"
Cohesion: 0.17
Nodes (3): Repository, .content, BodyStoreTests

### Community 26 - "Snapshot"
Cohesion: 0.21
Nodes (16): BackupFile, DayData, DoseData, FoodData, MeasureData, ProfileData, ReadError, damaged (+8 more)

### Community 27 - "RoughDayTests"
Cohesion: 0.14
Nodes (4): .offerRough, .rough, RoughDay, RoughDayTests

### Community 28 - "ProgressStats"
Cohesion: 0.14
Nodes (13): ProgressStats, .latest, .proteinHitDays, .takenCount, ProteinDay, TabletDay, TabletMark, none (+5 more)

### Community 29 - "XCTest"
Cohesion: 0.15
Nodes (3): Dawnwell, CloudStatusTests, XCTest

### Community 30 - "DataView"
Cohesion: 0.13
Nodes (11): Account, available, noAccount, restricted, unavailable, unknown, CloudStatus, DataView (+3 more)

### Community 31 - "View"
Cohesion: 0.20
Nodes (4): MedicationView, .body, .repo, .supportMail

### Community 32 - ".tablet"
Cohesion: 0.11
Nodes (11): From, control, notification, siri, widget, QuickLog, Tablet, alreadyLogged (+3 more)

### Community 34 - "localize.py"
Cohesion: 0.16
Nodes (13): keys(), literals(), to_key(), escape(), flat_specs(), load(), main(), outputs() (+5 more)

### Community 35 - "EarlierMedicineTests"
Cohesion: 0.15
Nodes (3): .tabletRange, EarlierMedicine, EarlierMedicineTests

### Community 36 - "Foundation"
Cohesion: 0.12
Nodes (7): CloudKit, Foundation, HealthKit, Observation, Security, Loc, UserNotifications

### Community 37 - "SnapshotEntry"
Cohesion: 0.14
Nodes (7): SnapshotEntry, SnapshotProvider, .body, .body, WeekWidgetView, .body, WidgetKit

### Community 38 - "Event"
Cohesion: 0.09
Nodes (22): Event, acquisitionSource, appShared, entryAdded, featureUsed, feedbackSent, onboardingFinished, onboardingStep (+14 more)

### Community 39 - "Group"
Cohesion: 0.12
Nodes (18): .body, MainTabs, .body, RootView, .body, StorageProblemView, .body, Group (+10 more)

### Community 40 - "Failure"
Cohesion: 0.14
Nodes (10): CloudSchema, Problem, unsupported, Failure, empty, noDateColumn, noKnownColumns, noUsableRows (+2 more)

### Community 41 - "LearnContent"
Cohesion: 0.16
Nodes (10): .body, Article, .id, LearnContent, .articles, .stages, Stage, SymptomTips (+2 more)

### Community 42 - "profile"
Cohesion: 0.27
Nodes (8): at(), day(), dose(), key(), PastDaysEffectTests, PastDaysTests, profile(), weight()

### Community 43 - "MiniCounter"
Cohesion: 0.14
Nodes (7): BowelCard, .body, MiniCounter, .body, TabletCard, .body, WeekStrip

### Community 44 - ".streak"
Cohesion: 0.16
Nodes (7): .header, Logic, Reason, reportShared, streak, ReviewPrompt, .currentVersion

### Community 45 - ".testIntentsWriteToTheStore"
Cohesion: 0.17
Nodes (5): AddProteinIntent, DawnwellShortcuts, .appShortcuts, LogTabletIntent, QuickLogText

### Community 46 - "TakeTabletIntent"
Cohesion: 0.12
Nodes (6): AppIntents, TabletControl, .body, TakenProvider, .previewValue, TakeTabletIntent

### Community 47 - "SwiftData"
Cohesion: 0.19
Nodes (4): PhotosUI, SwiftData, SwiftUI, UniformTypeIdentifiers

### Community 48 - "Source"
Cohesion: 0.11
Nodes (18): Source, afterOnboarding, body, csvExport, design, doseHistory, doseStep, earlyDays (+10 more)

### Community 49 - ".make"
Cohesion: 0.18
Nodes (4): Input, Item, ReminderPlan, WeeklyReminderTests

### Community 51 - "WidgetSnapshot"
Cohesion: 0.29
Nodes (4): TodayWidgetView, .body, Week, WidgetSnapshot

### Community 52 - "ReportView"
Cohesion: 0.12
Nodes (4): LearnView, ReportView, .sinceDate, .tabs

### Community 53 - "release.py"
Cohesion: 0.27
Nodes (9): find_app(), main(), prepare(), ready(), release(), state(), status(), submit() (+1 more)

### Community 54 - "SpreadsheetImportView"
Cohesion: 0.17
Nodes (6): SpreadsheetFile, SpreadsheetImportView, .body, .parsed, .repo, .unit

### Community 57 - ".protein"
Cohesion: 0.20
Nodes (4): Protein, added, notSetUp, LoggingTests

### Community 59 - "FoodHistory"
Cohesion: 0.20
Nodes (6): .chosenUsual, .usuals, FoodHistory, Row, Usual, .id

### Community 60 - "NotificationActions"
Cohesion: 0.13
Nodes (4): AppRouter, NotificationActions, .remindCheckIn, .remindWeekly

### Community 61 - "String"
Cohesion: 0.33
Nodes (6): DayLog, DoseChange, FoodEntry, .meal, SymptomEntry, .kind

### Community 62 - "Food"
Cohesion: 0.19
Nodes (10): .chosen, .list, .total, Catalog, .severityWords, Food, .displayName, .displayPortion (+2 more)

### Community 63 - ".birthControlNote"
Cohesion: 0.23
Nodes (3): BirthControlNote, LabelRules, LabelRulesTests

### Community 64 - "RestoreTests"
Cohesion: 0.18
Nodes (3): LocalCopiesTests, RestoreTests, t()

### Community 65 - "WeightUnit"
Cohesion: 0.17
Nodes (8): WeightUnit, .id, kg, lb, Frequency, daily, .id, weekly

### Community 66 - "SchemaV2"
Cohesion: 0.18
Nodes (6): DawnwellMigrationPlan, .schemas, .stages, SchemaV2, .models, .versionIdentifier

### Community 67 - "OnboardingView"
Cohesion: 0.27
Nodes (6): OnboardingView, .body, .goals, .header, .tablet, .welcome

### Community 68 - "DesignCatalogUITests"
Cohesion: 0.21
Nodes (3): DesignCatalogUITests, .outputDir, Shot

### Community 69 - "ScreenshotTests"
Cohesion: 0.27
Nodes (3): ScreenshotTests, .language, .locale

### Community 70 - "TabletState"
Cohesion: 0.20
Nodes (5): TabletState, clear, pending, skipped, waiting

### Community 71 - ".makeContainer"
Cohesion: 0.27
Nodes (4): Persistence, .isDemo, .isRunningTests, .isSandboxed

### Community 73 - "BodyCard"
Cohesion: 0.24
Nodes (7): BodyCard, .measurements, .photoStrip, .repo, .unit, MeasureSheet, .body

### Community 75 - ".mailURL"
Cohesion: 0.24
Nodes (3): Support, .shareMessage, SupportTests

### Community 80 - "LogFoodView"
Cohesion: 0.25
Nodes (4): LogFoodView, .count, .custom, .usuals

### Community 81 - "Plan"
Cohesion: 0.22
Nodes (6): .trialText, Plan, lifetime, monthly, .productID, yearly

### Community 82 - "BodyPart"
Cohesion: 0.22
Nodes (9): BodyPart, arm, chest, hips, .id, .label, neck, thigh (+1 more)

### Community 84 - "Kind"
Cohesion: 0.22
Nodes (9): Kind, checkIn, custom, doseStep, protein, refill, tablet, waitOver (+1 more)

### Community 85 - "PlusTests.swift"
Cohesion: 0.22
Nodes (3): PlusGroupTests, PDFKit, UIKit

### Community 89 - "Meal"
Cohesion: 0.25
Nodes (7): Meal, breakfast, dinner, .id, .label, lunch, snack

### Community 91 - "ProgressPhoto"
Cohesion: 0.36
Nodes (3): ProgressPhoto, CompareView, .body

### Community 92 - "Medication"
Cohesion: 0.25
Nodes (7): Medication, .defaultWaitMinutes, .id, .label, oralSemaglutide, orforglipron, other

### Community 97 - "ZeroWaitTests.swift"
Cohesion: 0.33
Nodes (3): FirebaseAnalytics, FirebaseCore, StoreKit

### Community 98 - "BodyMeasure"
Cohesion: 0.47
Nodes (3): BodyMeasure, .kind, WeightEntry

### Community 99 - "Thumb"
Cohesion: 0.33
Nodes (3): PhotoStore, Thumb, .body

### Community 100 - "CSVImportSummary"
Cohesion: 0.33
Nodes (4): CSVImport.Failure, .text, CSVImportSummary, .total

### Community 101 - "Profile"
Cohesion: 0.40
Nodes (3): Profile, .medication, .weightUnit

### Community 102 - "Feature"
Cohesion: 0.40
Nodes (5): Feature, insights, longSummary, pdfReport, .title

### Community 104 - "Stage"
Cohesion: 0.50
Nodes (4): Stage, days, doses, start

### Community 107 - "check"
Cohesion: 0.50
Nodes (3): check(), load_listing(), load_products()

## Knowledge Gaps
- **300 isolated node(s):** `FirebaseAnalytics`, `FirebaseCore`, `onboardingFinished`, `tabletTaken`, `paywallShown` (+295 more)
  These have ≤1 connection - possible missing edges. (Counts symbols only; 652 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **29 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Repository` connect `Repository` to `XCTestCase`, `VisitSummary`, `.writes`, `SymptomKind`, `Identifiable`, `FilledButtonStyle`, `PastDays`, `PastDaysView`, `LocalCopies`, `HealthImport`, `.make`, `TodayView`, `Snapshot`, `ProgressStats`, `DataView`, `View`, `.tablet`, `CSVImportTests`, `EarlierMedicineTests`, `Foundation`, `Group`, `LearnContent`, `SpreadsheetImportView`, `.protein`, `.profile`, `RestoreTests`, `.makeContainer`, `.symptoms`, `BodyCard`, `PastDaysRepositoryTests`, `Meal`, `.snapshot`, `ProgressPhoto`, `RepositoryTests`, `CSVImportSummary`, `.sync`?**
  _High betweenness centrality (0.095) - this node is a cross-community bridge._
- **Are the 22 inferred relationships involving `Repository` (e.g. with `.init()` and `.body`) actually correct?**
  _`Repository` has 22 INFERRED edges - model-reasoned connections that need verification._
- **What connects `FirebaseAnalytics`, `FirebaseCore`, `onboardingFinished` to the rest of the system?**
  _300 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `XCTestCase` be split into smaller, more focused modules?**
  _Cohesion score 0.05269497139415839 - nodes in this community are weakly interconnected._
- **Why does `Snapshot` connect `Snapshot` to `XCTestCase`, `VisitSummary`, `.writes`, `.make`, `LearnContent`, `PastDays`, `.snapshot`, `profile`, `.decode`, `LocalCopies`, `HealthImport`, `.of`, `.make`, `Meal`, `.snapshot`, `ProgressStats`, `DataView`?**
  _High betweenness centrality (0.055) - this node is a cross-community bridge._
- **Are the 7 inferred relationships involving `Snapshot` (e.g. with `.text` and `.testNothingInTheFuture()`) actually correct?**
  _`Snapshot` has 7 INFERRED edges - model-reasoned connections that need verification._
- **Should `VisitSummary` be split into smaller, more focused modules?**
  _Cohesion score 0.05268065268065268 - nodes in this community are weakly interconnected._