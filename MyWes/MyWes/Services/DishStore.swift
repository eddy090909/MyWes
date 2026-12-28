//
//  DishStore.swift
//  MyWes
//
//  Ratings and student photos for dining menus.
//

import Foundation
import Observation
import Supabase
import UIKit

enum DishStoreError: LocalizedError {
    case unreadablePhoto

    var errorDescription: String? { "That photo couldn’t be read. Try another one." }
}

@Observable
final class DishStore {
    private static let bucket = "dish-photos"

    /// location id → dish key → summary
    private var summaries: [UUID: [String: DishSummary]] = [:]
    /// False until ratings load, and stays false when the server doesn't
    /// support them, so menus still work without any rating controls.
    private(set) var isAvailable = false

    private let client: SupabaseClient?
    private var generation = 0
    private var ratingTasks: [String: Task<Void, Error>] = [:]
    private let images = NSCache<NSString, UIImage>()

    init(client: SupabaseClient?) {
        self.client = client
        images.countLimit = 80
    }

    private func configuredClient() throws -> SupabaseClient {
        guard let client else { throw SupabaseConfigError.missingConfiguration }
        return client
    }

    func reset() {
        generation += 1
        ratingTasks.values.forEach { $0.cancel() }
        ratingTasks = [:]
        summaries = [:]
        isAvailable = false
        images.removeAllObjects()
    }

    func summaries(at location: UUID) -> [String: DishSummary] { summaries[location] ?? [:] }

    func summary(_ key: String, at location: UUID) -> DishSummary? { summaries[location]?[key] }

    // MARK: Ratings

    /// Loads ratings for the dishes on screen. A failure leaves what's shown
    /// alone: ratings are an extra, and the menu must work without them.
    func load(location: UUID, keys: [String]) async {
        let wanted = Array(Set(keys.filter { !$0.isEmpty })).sorted()
        guard !wanted.isEmpty, let client else { return }
        let token = generation
        do {
            let rows: [DishSummary] = try await client
                .rpc("dish_summaries", params: SummaryParams(p_location_id: location, p_dish_keys: wanted))
                .execute().value
            guard token == generation, !Task.isCancelled else { return }
            var current = summaries[location] ?? [:]
            // Don't let an older response undo stars that are still being saved.
            for key in wanted where ratingTasks[Self.taskKey(location, key)] == nil { current[key] = nil }
            for row in rows where ratingTasks[Self.taskKey(location, row.dishKey)] == nil { current[row.dishKey] = row }
            summaries[location] = current
            isAvailable = true
        } catch {}
    }

    /// Shows the new stars right away, then saves. Quick repeat taps are saved
    /// in order; a failed save puts the earlier stars back.
    func rate(_ key: String, at location: UUID, stars: Int?) async throws {
        let client = try configuredClient()
        let token = generation
        let before = summary(key, at: location)
        summaries[location, default: [:]][key] = (summary(key, at: location) ?? DishSummary(dishKey: key)).rated(stars)

        let taskKey = Self.taskKey(location, key)
        let previous = ratingTasks[taskKey]
        let task = Task {
            _ = try? await previous?.value
            try Task.checkCancellation()
            try await client.rpc("rate_dish", params: RateParams(p_location_id: location, p_dish_key: key, p_stars: stars)).execute()
        }
        ratingTasks[taskKey] = task
        let result = await task.result
        guard token == generation else { return }
        let isLatest = ratingTasks[taskKey] == task
        if isLatest { ratingTasks[taskKey] = nil }
        if case .failure(let error) = result {
            // A newer tap is still saving and will set the final value.
            guard isLatest else { return }
            summaries[location, default: [:]][key] = before
            await load(location: location, keys: [key])
            throw error
        }
    }

    private static func taskKey(_ location: UUID, _ key: String) -> String { "\(location)/\(key)" }

    // MARK: Photos

    func photos(_ key: String, at location: UUID) async throws -> [DishPhoto] {
        try await configuredClient().from("dish_photos").select("id, user_id, path, created_at")
            .eq("location_id", value: location).eq("dish_key", value: key)
            .order("created_at", ascending: false).limit(30).execute().value
    }

    /// Uploads the student's photo, replacing their earlier one for this dish.
    func addPhoto(_ data: Data, dish key: String, at location: UUID, replacing old: DishPhoto?) async throws {
        let client = try configuredClient()
        guard let jpeg = await Self.preparedJPEG(data) else { throw DishStoreError.unreadablePhoto }
        let userID = try await client.auth.session.user.id
        let path = "\(userID.uuidString)/\(UUID().uuidString).jpg".lowercased()
        let files = client.storage.from(Self.bucket)
        _ = try await files.upload(path, data: jpeg, options: FileOptions(cacheControl: "31536000", contentType: "image/jpeg"))
        do {
            // One photo per student per dish, so the old row goes first.
            if let old { try await client.from("dish_photos").delete().eq("id", value: old.id).execute() }
            try await client.from("dish_photos")
                .insert(NewDishPhoto(locationId: location, dishKey: key, path: path)).execute()
        } catch {
            _ = try? await files.remove(paths: [path])
            throw error
        }
        if let old { _ = try? await files.remove(paths: [old.path]) }
        await load(location: location, keys: [key])
    }

    func deletePhoto(_ photo: DishPhoto, dish key: String, at location: UUID) async throws {
        let client = try configuredClient()
        try await client.from("dish_photos").delete().eq("id", value: photo.id).execute()
        _ = try? await client.storage.from(Self.bucket).remove(paths: [photo.path])
        await load(location: location, keys: [key])
    }

    /// Hides the photo for this student now, and for everyone after three reports.
    func report(_ photo: DishPhoto, dish key: String, at location: UUID) async throws {
        try await configuredClient().from("dish_photo_reports").insert(["photo_id": photo.id]).execute()
        await load(location: location, keys: [key])
    }

    func image(_ path: String) async -> UIImage? {
        if let cached = images.object(forKey: path as NSString) { return cached }
        guard let client, let data = try? await client.storage.from(Self.bucket).download(path: path),
              let image = await UIImage(data: data)?.byPreparingForDisplay() else { return nil }
        images.setObject(image, forKey: path as NSString)
        return image
    }

    /// Shrinks to 1200 px and redraws, which also drops the photo's metadata
    /// (location, device, time) before it leaves the phone.
    @concurrent
    nonisolated static func preparedJPEG(_ data: Data) async -> Data? {
        guard let source = UIImage(data: data), source.size.width > 0, source.size.height > 0 else { return nil }
        let scale = min(1, 1200 / max(source.size.width, source.size.height))
        let size = CGSize(width: (source.size.width * scale).rounded(), height: (source.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format)
            .jpegData(withCompressionQuality: 0.72) { _ in source.draw(in: CGRect(origin: .zero, size: size)) }
    }

    #if DEBUG
    /// Sample ratings for previews; nothing is loaded or saved.
    func usePreviewData(_ rows: [DishSummary], at location: UUID) {
        summaries[location] = Dictionary(rows.map { ($0.dishKey, $0) }, uniquingKeysWith: { first, _ in first })
        isAvailable = true
    }
    #endif
}

private nonisolated struct SummaryParams: Encodable, Sendable {
    let p_location_id: UUID
    let p_dish_keys: [String]
}

private nonisolated struct RateParams: Encodable, Sendable {
    let p_location_id: UUID
    let p_dish_key: String
    let p_stars: Int?

    enum CodingKeys: String, CodingKey { case p_location_id, p_dish_key, p_stars }

    // Clearing a rating must send an explicit null, or the function isn't found.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(p_location_id, forKey: .p_location_id)
        try c.encode(p_dish_key, forKey: .p_dish_key)
        try c.encode(p_stars, forKey: .p_stars)
    }
}
