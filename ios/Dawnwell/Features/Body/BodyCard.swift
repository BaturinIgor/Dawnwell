import PhotosUI
import SwiftData
import SwiftUI

/// Plus: tape measurements and private progress photos, on Progress.
struct BodyCard: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Profile.createdAt) private var profiles: [Profile]
    @Query(sort: \BodyMeasure.at) private var measures: [BodyMeasure]
    @Query(sort: \ProgressPhoto.at) private var photos: [ProgressPhoto]
    @State private var store = PlusStore.shared
    @Binding var paywall: Plus.Source?

    @State private var adding = false
    @State private var picked: PhotosPickerItem?
    @State private var viewing: ProgressPhoto?
    @State private var comparing = false
    @State private var photoError = false

    private var repo: Repository { Repository(context: context) }
    private var unit: WeightUnit { profiles.first?.weightUnit ?? .kg }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Body").font(.system(size: 17, weight: .heavy))
                Spacer()
                if !store.isPlus { Image(systemName: "lock.fill").foregroundStyle(Palette.muted).accessibilityHidden(true) }
            }
            if store.isPlus {
                measurements
                Divider()
                photoStrip
            } else {
                Text("Track your waist and other measurements, and keep private progress photos. The scale doesn't show everything.")
                    .font(.subheadline).foregroundStyle(Palette.inkSoft).fixedSize(horizontal: false, vertical: true)
                Button { paywall = .body } label: { Label("Unlock with Plus", systemImage: "lock.open.fill") }
                    .buttonStyle(FilledButtonStyle(kind: .secondary))
                    .accessibilityIdentifier("plus-body")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .sheet(isPresented: $adding) { MeasureSheet(unit: unit) }
        .sheet(item: $viewing) { PhotoView(photo: $0) }
        .sheet(isPresented: $comparing) {
            if let first = photos.first, let last = photos.last { CompareView(first: first, last: last) }
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                defer { picked = nil }
                guard let data = try? await item.loadTransferable(type: Data.self), let jpeg = PhotoStore.prepare(data) else {
                    photoError = true
                    return
                }
                repo.addPhoto(jpeg)
                Analytics.send(.entryAdded, ["section": "photo"])
            }
        }
        .alert("This photo can't be added", isPresented: $photoError) { Button("OK") {} }
    }

    private var measurements: some View {
        let stats = BodyStats.make(from: measures.map { .init(day: $0.day, kind: $0.kindRaw, value: $0.value, at: $0.at) })
        let u = Length.unit(for: unit)
        return VStack(alignment: .leading, spacing: 10) {
            if stats.parts.isEmpty {
                Text("Measure once every week or two, same time of day, in the same spots.")
                    .font(.footnote).foregroundStyle(Palette.muted)
            }
            ForEach(stats.parts, id: \.part) { p in
                HStack {
                    Text(p.part.label).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                    Spacer()
                    if let c = p.change, abs(c) >= 0.05 {
                        let amount = "\(c > 0 ? "+" : "−")\(VisitSummary.num(abs(Length.show(c, unit)))) \(u)"
                        Text(verbatim: amount).font(.footnote.weight(.heavy))
                            .foregroundStyle(c < 0 ? Palette.accentDark : Palette.warmDark)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(c < 0 ? Palette.accentSoft : Palette.warmSoft, in: Capsule())
                    }
                    Text(verbatim: "\(VisitSummary.num(Length.show(p.latest ?? 0, unit))) \(u)")
                        .font(.subheadline.weight(.heavy)).foregroundStyle(Palette.ink)
                        .frame(minWidth: 70, alignment: .trailing)
                }
                .frame(minHeight: 36)
                .accessibilityElement(children: .combine)
            }
            Button { adding = true } label: { Label("Add measurements", systemImage: "ruler") }
                .buttonStyle(FilledButtonStyle(kind: .secondary))
                .accessibilityIdentifier("body-add")
        }
    }

    private var photoStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Progress photos").font(.subheadline.weight(.bold)).foregroundStyle(Palette.inkSoft)
                Spacer()
                if photos.count >= 2 {
                    Button("Compare") { comparing = true }.font(.subheadline.weight(.bold)).frame(minHeight: 44)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    PhotosPicker(selection: $picked, matching: .images) {
                        VStack(spacing: 6) {
                            Image(systemName: "plus").font(.system(size: 20, weight: .bold))
                            Text("Add").font(.caption.weight(.bold))
                        }
                        .foregroundStyle(Palette.accentText)
                        .frame(width: 84, height: 112)
                        .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .accessibilityLabel("Add a progress photo")
                    ForEach(photos.reversed(), id: \.photoID) { p in
                        Button { viewing = p } label: {
                            Thumb(data: p.image)
                                .frame(width: 84, height: 112)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(alignment: .bottomLeading) {
                                    Text(verbatim: short(p.day)).font(.caption2.weight(.bold)).foregroundStyle(.white)
                                        .padding(4).background(.black.opacity(0.45), in: Capsule()).padding(4)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Photo from \(short(p.day))"))
                    }
                }
            }
            Text("Photos stay on your phone and in your own iCloud. They are not in backup files.")
                .font(.caption).foregroundStyle(Palette.muted)
        }
    }

    private func short(_ key: String) -> String {
        DayKey.date(key).map { $0.formatted(.dateTime.month(.abbreviated).day()) } ?? key
    }
}

/// Downscales and re-encodes a picked image, so photos stay small in iCloud.
enum PhotoStore {
    static let maxSide: CGFloat = 1600

    static func prepare(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return resized.jpegData(compressionQuality: 0.8)
    }
}

private struct Thumb: View {
    let data: Data
    var body: some View {
        if let ui = UIImage(data: data) {
            Image(uiImage: ui).resizable().scaledToFill()
        } else {
            Palette.neutralSoft
        }
    }
}

/// Add several measurements at once, for today.
private struct MeasureSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let unit: WeightUnit
    @State private var values: [BodyPart: String] = [:]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(BodyPart.allCases) { part in
                        HStack {
                            Text(part.label)
                            Spacer()
                            TextField(Length.unit(for: unit), text: Binding(get: { values[part] ?? "" }, set: { values[part] = $0 }))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 100)
                                .accessibilityLabel(Text(part.label))
                                .accessibilityIdentifier("measure-\(part.rawValue)")
                        }
                    }
                } footer: {
                    Text("Fill in only what you measured. Use a soft tape, snug but not tight.")
                }
            }
            .navigationTitle("Measurements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let repo = Repository(context: context)
                        for (part, text) in values {
                            if let v = Logic.parsePositive(text) { repo.logMeasure(part, centimetres: Length.store(v, unit)) }
                        }
                        Analytics.send(.entryAdded, ["section": "body"])
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(!values.values.contains { Logic.parsePositive($0) != nil })
                }
            }
        }
    }
}

private struct PhotoView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let photo: ProgressPhoto
    @State private var confirm = false

    var body: some View {
        NavigationStack {
            VStack {
                if let ui = UIImage(data: photo.image) {
                    Image(uiImage: ui).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .padding(Metrics.gutter)
                }
                Spacer()
            }
            .background(Palette.bg)
            .navigationTitle(DayKey.date(photo.day).map { $0.formatted(date: .long, time: .omitted) } ?? photo.day)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive) { confirm = true } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Delete photo")
                }
            }
            .confirmationDialog("Delete this photo?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Delete photo", role: .destructive) {
                    Repository(context: context).deletePhoto(photo)
                    dismiss()
                }
            } message: {
                Text("It is removed from this phone and your iCloud.")
            }
        }
    }
}

private struct CompareView: View {
    @Environment(\.dismiss) private var dismiss
    let first: ProgressPhoto
    let last: ProgressPhoto

    var body: some View {
        NavigationStack {
            HStack(spacing: 8) {
                side(first)
                side(last)
            }
            .padding(Metrics.gutter)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Palette.bg)
            .navigationTitle("First and latest")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }

    private func side(_ p: ProgressPhoto) -> some View {
        VStack(spacing: 6) {
            Thumb(data: p.image)
                .frame(maxWidth: .infinity)
                .aspectRatio(3 / 4, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(verbatim: DayKey.date(p.day).map { $0.formatted(date: .abbreviated, time: .omitted) } ?? p.day)
                .font(.footnote.weight(.bold)).foregroundStyle(Palette.inkSoft)
        }
    }
}
