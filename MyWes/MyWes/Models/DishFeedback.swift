//
//  DishFeedback.swift
//  MyWes
//
//  Student ratings and photos for dishes. Foundation-only so it can be tested
//  outside Xcode.
//

import Foundation

/// Bon Appétit gives the same dish a new id on many days, so ratings and photos
/// follow the dish's name: "Sautéed Onions & Peppers" → "sauteed onions peppers".
nonisolated enum DishKey {
    static let maxLength = 120

    static func make(_ name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
                                  locale: Locale(identifier: "en_US_POSIX")).lowercased()
        // Apostrophes join ("hoppin' john's" → "hoppin johns"); everything else separates words.
        let joined = folded.filter { $0 != "'" && $0 != "’" && $0 != "‘" }
        let words = joined.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        return String(words.joined(separator: " ").prefix(maxLength)).trimmingCharacters(in: .whitespaces)
    }
}

/// One row of the `dish_summaries` database function.
nonisolated struct DishSummary: Codable, Equatable, Sendable {
    enum CodingKeys: String, CodingKey {
        case dishKey = "dish_key"
        case average
        case ratingCount = "rating_count"
        case myStars = "my_stars"
        case photoPath = "photo_path"
        case photoCount = "photo_count"
    }

    var dishKey: String
    var average: Double?
    var ratingCount: Int = 0
    var myStars: Int?
    var photoPath: String?
    var photoCount: Int = 0

    var averageLabel: String? {
        guard let average, ratingCount > 0 else { return nil }
        return String(format: "%.1f", average)
    }

    /// The summary after the student sets (or, with nil, clears) their stars.
    func rated(_ stars: Int?) -> DishSummary {
        var copy = self
        let othersCount = ratingCount - (myStars == nil ? 0 : 1)
        let othersTotal = (average ?? 0) * Double(ratingCount) - Double(myStars ?? 0)
        copy.myStars = stars
        copy.ratingCount = othersCount + (stars == nil ? 0 : 1)
        copy.average = copy.ratingCount > 0 ? (othersTotal + Double(stars ?? 0)) / Double(copy.ratingCount) : nil
        return copy
    }

    /// Average pulled toward 3.5 until a dish has several ratings, so a single
    /// 5-star vote doesn't outrank a dish many students like.
    var score: Double {
        guard let average, ratingCount > 0 else { return 0 }
        return (average * Double(ratingCount) + 3.5 * 3) / Double(ratingCount + 3)
    }
}

nonisolated struct DishPhoto: Codable, Identifiable, Equatable, Sendable {
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case path
        case createdAt = "created_at"
    }

    var id: UUID
    var userId: UUID
    var path: String
    var createdAt: Date
}

nonisolated struct NewDishPhoto: Encodable {
    enum CodingKeys: String, CodingKey {
        case locationId = "location_id"
        case dishKey = "dish_key"
        case path
    }

    let locationId: UUID
    let dishKey: String
    let path: String
}

nonisolated extension DiningMenuItem {
    var dishKey: String { DishKey.make(name) }
}

nonisolated extension DiningStation {
    private static let stapleWords = ["salad bar", "beverage", "bread", "cereal", "topping", "condiment",
                                      "smoothie", "waffle bar", "omelet", "omelete"]

    /// Self-serve basics that are out every day (ketchup, cereal, soda).
    var isStaple: Bool {
        let lower = name.lowercased()
        return Self.stapleWords.contains { lower.contains($0) }
    }
}

nonisolated extension DiningMeal {
    /// Dishes for the photo carousel: best rated first, then photographed ones,
    /// then the kitchen's featured dishes in menu order. Staples never appear.
    func highlights(_ summaries: [String: DishSummary], limit: Int = 8) -> [DiningMenuItem] {
        var seen = Set<String>()
        let candidates = stations.filter { !$0.isStaple }.flatMap(\.items).filter { item in
            let key = item.dishKey
            guard item.isFeatured || summaries[key] != nil else { return false }
            return seen.insert(key).inserted
        }
        func rank(_ item: DiningMenuItem) -> (Double, Int) {
            let summary = summaries[item.dishKey]
            return (summary?.score ?? 0, summary?.photoPath == nil ? 0 : 1)
        }
        return Array(candidates.enumerated().sorted { a, b in
            let (ra, rb) = (rank(a.element), rank(b.element))
            return ra == rb ? a.offset < b.offset : ra > rb
        }.map(\.element).prefix(limit))
    }
}

/// A simple illustration for dishes nobody has photographed yet. It's clearly
/// a drawing, so it can't be mistaken for a picture of the real dish.
nonisolated enum DishArt {
    // First match wins, so specific dishes come before their ingredients.
    private static let rules: [(words: [String], emoji: String)] = [
        (["pizza"], "🍕"), (["smoothie"], "🥤"), (["soup", "chowder", "bisque", "sancocho"], "🍲"),
        (["ramen", "lo mein", "khao soi"], "🍜"), (["chili", "stew"], "🍲"),
        (["burger", "sloppy joe"], "🍔"), (["hot dog"], "🌭"), (["taco", "fajita"], "🌮"), (["burrito"], "🌯"),
        (["wrap"], "🌯"), (["sandwich", "deli"], "🥪"), (["dumpling", "potsticker"], "🥟"),
        (["masala", "vindaloo", "curry", "curried"], "🍛"),
        (["pancake"], "🥞"), (["waffle"], "🧇"), (["french toast"], "🍞"), (["bagel"], "🥯"),
        (["donut"], "🍩"), (["cookie"], "🍪"), (["brownie", "cake", "treat"], "🍰"),
        (["fries"], "🍟"), (["salad"], "🥗"), (["pasta", "orzo", "stroganoff"], "🍝"),
        (["bacon"], "🥓"), (["egg", "omelet", "tofu scramble"], "🍳"), (["shrimp"], "🍤"),
        (["flounder", "salmon", "fish", "cod", "tuna"], "🐟"), (["chicken", "turkey"], "🍗"),
        (["beef", "steak", "pork", "ham", "sausage", "lamb"], "🍖"), (["rice", "quinoa"], "🍚"),
        (["sweet potato"], "🍠"), (["potato", "home fries"], "🥔"), (["corn"], "🌽"), (["carrot"], "🥕"),
        (["broccoli", "cauliflower", "brussels"], "🥦"), (["mushroom"], "🍄"), (["eggplant"], "🍆"),
        (["bean", "lentil", "pea"], "🫘"), (["pepper"], "🫑"), (["tomato"], "🍅"),
        (["kale", "spinach", "bok choy", "cabbage", "greens", "lettuce", "arugula"], "🥬"),
        (["oatmeal", "parfait", "yogurt", "bowl"], "🥣"), (["coffee", "latte"], "☕️"), (["tea"], "🍵"),
        (["juice", "soda", "milk"], "🥤"), (["bread", "toast"], "🍞"), (["apple"], "🍎"), (["banana"], "🍌"),
        (["berry", "berries"], "🍓"), (["tofu", "seitan"], "🥘"),
    ]

    static func emoji(for name: String) -> String {
        let words = " " + DishKey.make(name) + " "
        // Match whole words, allowing plurals: "pea" matches "peas", not "peanut".
        for rule in rules where rule.words.contains(where: { word in
            words.contains(" \(word) ") || words.contains(" \(word)s ") || words.contains(" \(word)es ")
        }) { return rule.emoji }
        return "🍽️"
    }
}
