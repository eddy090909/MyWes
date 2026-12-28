//
//  DishViews.swift
//  MyWes
//
//  Dish pictures, ratings, and the dish page.
//

import PhotosUI
import SwiftUI

// MARK: - Pictures

/// The newest student photo of a dish, or a drawing until someone adds one.
struct DishPicture: View {
    let name: String
    let photoPath: String?
    var emojiSize: CGFloat = 32

    @Environment(AppSession.self) private var session
    @State private var loaded: (path: String, image: UIImage)?

    var body: some View {
        // The picture fills whatever frame the caller gives, without stretching it.
        Color.clear
            .overlay {
                if let photoPath, let loaded, loaded.path == photoPath {
                    Image(uiImage: loaded.image).resizable().scaledToFill()
                } else {
                    ZStack {
                        LinearGradient(colors: [Theme.savedBannerBackground, Theme.savedBannerBackground.opacity(0.45)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                        Text(DishArt.emoji(for: name)).font(.system(size: emojiSize))
                    }
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .accessibilityHidden(true)
            .task(id: photoPath) {
                guard let photoPath, let image = await session.dishes.image(photoPath), !Task.isCancelled else { return }
                loaded = (photoPath, image)
            }
    }
}

// MARK: - Ratings

/// "★ 4.6 (12)". Shows nothing until a dish has been rated.
struct DishRatingLabel: View {
    let summary: DishSummary?

    var body: some View {
        if let summary, let average = summary.averageLabel {
            HStack(spacing: 3) {
                Image(systemName: "star.fill").font(.system(size: 10.5)).foregroundStyle(Theme.star)
                Text(average).font(.system(size: 12.5, weight: .bold)).foregroundStyle(Theme.ink)
                Text("(\(summary.ratingCount))").font(Typography.caption).foregroundStyle(Theme.secondaryText)
            }
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Rated \(average) out of 5 by \(summary.ratingCount) student\(summary.ratingCount == 1 ? "" : "s")")
        }
    }
}

struct StarPicker: View {
    let stars: Int?
    let onSelect: (Int?) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...5, id: \.self) { value in
                let filled = value <= (stars ?? 0)
                Button { onSelect(value == stars ? nil : value) } label: {
                    Image(systemName: filled ? "star.fill" : "star")
                        .font(.system(size: 28))
                        .foregroundStyle(filled ? Theme.star : Theme.secondaryText.opacity(0.5))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(value) star\(value == 1 ? "" : "s")")
                .accessibilityAddTraits(value == stars ? .isSelected : [])
                .accessibilityHint(value == stars ? "Removes your rating" : "")
            }
        }
        .sensoryFeedback(.selection, trigger: stars)
    }
}

// MARK: - Menu cards

/// Large card in the carousel at the top of a menu.
struct DishHighlightCard: View {
    let item: DiningMenuItem
    let summary: DishSummary?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DishPicture(name: item.name, photoPath: summary?.photoPath, emojiSize: 54)
                .frame(height: 118)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .font(.system(size: 14.5, weight: .bold)).foregroundStyle(Theme.ink)
                    .lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    if summary?.averageLabel != nil {
                        DishRatingLabel(summary: summary)
                    } else if let diet = item.dietary.first {
                        Text(diet).font(Typography.caption).foregroundStyle(Theme.secondaryText).lineLimit(1)
                    } else if let calories = item.calories {
                        Text("\(calories) cal").font(Typography.caption).foregroundStyle(Theme.secondaryText)
                    } else {
                        Text(" ").font(Typography.caption)
                    }
                }
            }
            .padding(10)
        }
        .frame(width: 172)
        .background(Theme.background)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).stroke(Theme.border))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows details and ratings")
    }
}

/// One-line row for basics such as condiments and drinks.
struct DiningStapleRow: View {
    let item: DiningMenuItem

    var body: some View {
        HStack(spacing: 8) {
            Text(item.name).font(Typography.body).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if let calories = item.calories {
                Text("\(calories) cal").font(Typography.caption).foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows details and nutrition")
    }
}

// MARK: - Dish page

struct DiningItemDetail: View {
    let item: DiningMenuItem
    let locationID: UUID
    /// Students can rate and photograph what's served today, not future menus.
    let canContribute: Bool

    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var photos: [DishPhoto] = []
    @State private var selectedPhotoID: UUID?
    @State private var pickedItem: PhotosPickerItem?
    @State private var showingLibrary = false
    @State private var showingCamera = false
    @State private var busy = false
    @State private var message: String?
    @State private var confirmingDelete: DishPhoto?
    @State private var confirmingReport: DishPhoto?

    private var key: String { item.dishKey }
    private var summary: DishSummary? { session.dishes.summary(key, at: locationID) }
    private var myPhoto: DishPhoto? { photos.first { $0.userId == session.currentUser?.id } }
    private var shownPhoto: DishPhoto? { photos.first { $0.id == selectedPhotoID } ?? photos.first }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero
                    VStack(alignment: .leading, spacing: 20) {
                        heading
                        if session.dishes.isAvailable { contribute }
                        nutrition
                        Text("Labels come from Bon Appétit. Recipes and ingredients can change, and food may be prepared alongside allergens. If you have an allergy, confirm with dining staff before eating.")
                            .font(Typography.caption).foregroundStyle(Theme.secondaryText)
                    }
                    .padding(.horizontal, Theme.screenPadding)
                    .padding(.bottom, 32)
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(Theme.cardinal)
        .presentationDetents([.large])
        .task { await loadPhotos() }
        .photosPicker(isPresented: $showingLibrary, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { _, picked in
            guard let picked else { return }
            pickedItem = nil
            Task { await add { try await picked.loadTransferable(type: Data.self) } }
        }
        .fullScreenCover(isPresented: $showingCamera) {
            CameraPicker { data in Task { await add { data } } }.ignoresSafeArea()
        }
        .alert("Delete your photo?", isPresented: presence($confirmingDelete), presenting: confirmingDelete) { photo in
            Button("Delete", role: .destructive) {
                Task { await perform("Couldn’t delete the photo. Try again.") {
                    try await session.dishes.deletePhoto(photo, dish: key, at: locationID)
                } }
            }
        } message: { _ in Text("It will be removed for everyone.") }
        .alert("Report this photo?", isPresented: presence($confirmingReport), presenting: confirmingReport) { photo in
            Button("Report", role: .destructive) {
                Task { await perform("Couldn’t send the report. Try again.") {
                    try await session.dishes.report(photo, dish: key, at: locationID)
                } }
            }
        } message: { _ in Text("You won’t see it again. Photos reported by several students are hidden for everyone.") }
    }

    private func presence(_ photo: Binding<DishPhoto?>) -> Binding<Bool> {
        Binding(get: { photo.wrappedValue != nil }, set: { if !$0 { photo.wrappedValue = nil } })
    }

    // MARK: Sections

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            DishPicture(name: item.name, photoPath: shownPhoto?.path ?? summary?.photoPath, emojiSize: 96)
                .frame(height: 260)
                .overlay(alignment: .bottomTrailing) { photoMenu }
            if photos.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(photos) { photo in
                            Button { selectedPhotoID = photo.id } label: {
                                DishPicture(name: item.name, photoPath: photo.path, emojiSize: 24)
                                    .frame(width: 60, height: 60)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(photo.id == shownPhoto?.id ? Theme.cardinal : .clear, lineWidth: 2.5))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Student photo, \(photo.createdAt.formatted(date: .abbreviated, time: .omitted))")
                        }
                    }
                    .padding(.horizontal, Theme.screenPadding).padding(.vertical, 2)
                }
            }
        }
    }

    @ViewBuilder private var photoMenu: some View {
        if let photo = shownPhoto {
            Menu {
                if photo.id == myPhoto?.id {
                    Button("Delete my photo", systemImage: "trash", role: .destructive) { confirmingDelete = photo }
                } else {
                    Button("Report photo", systemImage: "flag", role: .destructive) { confirmingReport = photo }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(.black.opacity(0.5), in: Circle())
                    .padding(12)
            }
            .disabled(busy)
            .accessibilityLabel("Photo options")
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.name).font(Typography.headlineMedium).foregroundStyle(Theme.ink)
            HStack(spacing: 10) {
                DishRatingLabel(summary: summary)
                if let price = item.price { Text(price).font(Typography.label) }
                if let calories = item.calories {
                    Text("\(calories) cal").font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
                }
            }
            if !item.details.isEmpty {
                Text(item.details).font(Typography.body).foregroundStyle(Theme.secondaryText)
            }
            if !item.dietary.isEmpty { DietaryTags(labels: item.dietary) }
        }
    }

    private var contribute: some View {
        VStack(spacing: 10) {
            if canContribute {
                Text(summary?.myStars == nil ? "Tried it? Rate it" : "Your rating")
                    .font(Typography.bodyEmphasized).foregroundStyle(Theme.ink)
                StarPicker(stars: summary?.myStars) { stars in
                    message = nil
                    Task {
                        do { try await session.dishes.rate(key, at: locationID, stars: stars) }
                        catch is CancellationError {}
                        catch { message = "Couldn’t save your rating. Try again." }
                    }
                }
                addPhotoButton
                Text("Only average ratings are shown. Photos are visible to signed-in students, so keep people out of the shot.")
                    .font(Typography.caption).foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
            } else {
                Text("You can rate this and add a photo on the day it’s served.")
                    .font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
            }
            if let message {
                Text(message).font(Typography.bodySmall).foregroundStyle(Theme.cardinal)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Theme.savedBannerBackground.opacity(0.45))
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private var addPhotoButton: some View {
        Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Take a photo", systemImage: "camera") { showingCamera = true }
            }
            Button("Choose from library", systemImage: "photo") { showingLibrary = true }
        } label: {
            HStack(spacing: 6) {
                if busy { ProgressView().controlSize(.small) } else { Image(systemName: "camera.fill") }
                Text(busy ? "Saving…" : myPhoto == nil ? "Add a photo" : "Replace my photo")
            }
            .font(Typography.label).foregroundStyle(Theme.cardinal)
            .padding(.horizontal, 16).frame(minHeight: 40)
            .background(Theme.background, in: Capsule())
            .overlay(Capsule().stroke(Theme.border))
        }
        .disabled(busy)
    }

    @ViewBuilder private var nutrition: some View {
        let rows = item.nutrients.isEmpty
            ? (item.calories.map { [DiningNutrient(label: "Calories", amount: $0)] } ?? [])
            : item.nutrients
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Nutrition").font(Typography.sectionTitle).foregroundStyle(Theme.ink).padding(.bottom, 6)
                ForEach(rows, id: \.label) { nutrient in
                    LabeledContent(nutrient.label, value: nutrient.amount)
                        .font(Typography.body).padding(.vertical, 9)
                    if nutrient != rows.last { Divider() }
                }
            }
        }
    }

    // MARK: Actions

    private func loadPhotos() async {
        guard session.dishes.isAvailable,
              let rows = try? await session.dishes.photos(key, at: locationID), !Task.isCancelled else { return }
        photos = rows
    }

    private func add(_ data: () async throws -> Data?) async {
        await perform("Couldn’t add your photo. Try again.") {
            guard let data = try await data() else { throw DishStoreError.unreadablePhoto }
            try await session.dishes.addPhoto(data, dish: key, at: locationID, replacing: myPhoto)
        }
    }

    private func perform(_ failure: String, _ action: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            try await action()
            selectedPhotoID = nil
        } catch {
            message = (error as? DishStoreError)?.errorDescription ?? failure
        }
        await loadPhotos()
    }
}

// MARK: - Camera

private struct CameraPicker: UIViewControllerRepresentable {
    let onPhoto: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let data = (info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9) { parent.onPhoto(data) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
