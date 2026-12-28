import Foundation

@main struct DishFeedbackTests {
    static func main() throws {
        // Dish keys: the same dish must match across days, and must satisfy the database check.
        precondition(DishKey.make("Sautéed Onions & Peppers") == "sauteed onions peppers")
        precondition(DishKey.make("  sautéed onions and PEPPERS ") == "sauteed onions and peppers")
        precondition(DishKey.make("Hoppin' John") == "hoppin john" && DishKey.make("Frank’s red hot") == "franks red hot")
        precondition(DishKey.make("1% milk") == "1 milk" && DishKey.make("🍕 !!") == "")
        let long = DishKey.make(String(repeating: "abcde fgh ", count: 40))
        precondition(long.count <= 120 && long.range(of: #"^[a-z0-9]+( [a-z0-9]+)*$"#, options: .regularExpression) != nil)

        // Optimistic ratings: add, change, and clear.
        let row = try JSONDecoder().decode(DishSummary.self, from: Data(
            #"{"dish_key":"tofu","average":4,"rating_count":2,"my_stars":null,"photo_path":null,"photo_count":0}"#.utf8))
        let added = row.rated(1)
        precondition(added.ratingCount == 3 && added.averageLabel == "3.0" && added.myStars == 1)
        let changed = added.rated(4)
        precondition(changed.ratingCount == 3 && changed.averageLabel == "4.0")
        let cleared = changed.rated(nil)
        precondition(cleared.ratingCount == 2 && cleared.averageLabel == "4.0" && cleared.myStars == nil)
        let only = DishSummary(dishKey: "x").rated(5)
        precondition(only.averageLabel == "5.0" && only.rated(nil).averageLabel == nil && only.rated(nil).average == nil)

        // One 5-star vote doesn't beat a dish many students like.
        let popular = DishSummary(dishKey: "y", average: 4.6, ratingCount: 20)
        precondition(popular.score > only.score && only.score > 0 && row.rated(nil).score > 0)

        // Highlights: rated, then photographed, then featured; no staples or repeats.
        func dish(_ name: String, featured: Bool = true) -> DiningMenuItem {
            DiningMenuItem(id: UUID().uuidString, name: name, details: "", dietary: [], calories: nil, isFeatured: featured, nutrients: [])
        }
        let meal = DiningMeal(id: "3", name: "Lunch", start: 660, end: 840, stations: [
            DiningStation(id: "1", name: "Classics", note: "", items: [dish("Rice"), dish("Stew"), dish("Side", featured: false)]),
            DiningStation(id: "2", name: "Grill", note: "", items: [dish("Burger"), dish("rice"), dish("Fries")]),
            DiningStation(id: "3", name: "Salad bar", note: "", items: [dish("Ketchup")]),
        ])
        precondition(meal.highlights([:]).map(\.name) == ["Rice", "Stew", "Burger", "Fries"])
        let summaries = ["burger": DishSummary(dishKey: "burger", average: 4, ratingCount: 3),
                         "fries": DishSummary(dishKey: "fries", photoPath: "a/b.jpg", photoCount: 1),
                         "ketchup": DishSummary(dishKey: "ketchup", average: 5, ratingCount: 9)]
        precondition(meal.highlights(summaries).map(\.name) == ["Burger", "Fries", "Rice", "Stew"])
        precondition(meal.highlights(summaries, limit: 2).count == 2)
        let staples = ["Salad bar", "Beverages", "Breads and bagels", "Cereal", "Grill toppings", "Omelete station"]
        precondition(staples.allSatisfy { DiningStation(id: "", name: $0, note: "", items: []).isStaple })
        precondition(["Classics", "Marketplace grill", "Hearth baked pizza", "Desserts", "Kosher"].allSatisfy {
            !DiningStation(id: "", name: $0, note: "", items: []).isStaple })

        // Drawings match whole words, most specific first.
        let art = ["Buffalo chicken bacon bleu pizza": "🍕", "Butternut squash bisque": "🍲", "Peas and corn": "🌽",
                   "Peanut butter": "🍽️", "Rotisserie style herbed chicken": "🍗", "Eggplant picatta": "🍆",
                   "Turkey burgers": "🍔", "Graham crackers": "🍽️"]
        for (name, emoji) in art { precondition(DishArt.emoji(for: name) == emoji, "\(name): \(DishArt.emoji(for: name))") }

        // The database function needs an explicit null to clear, and these column names.
        let photo = try JSONSerialization.jsonObject(with: JSONEncoder().encode(
            NewDishPhoto(locationId: UUID(), dishKey: "tofu", path: "a/b.jpg"))) as! [String: Any]
        precondition(Set(photo.keys) == ["location_id", "dish_key", "path"])
        print("Dish feedback checks passed.")

        // Optional: saved Bon Appétit pages. Every dish needs a key the database accepts.
        for path in CommandLine.arguments.dropFirst() {
            let meals = try BonAppetitMenu.parse(html: String(contentsOfFile: path, encoding: .utf8))
            let items = meals.flatMap(\.stations).filter { !$0.isStaple }.flatMap(\.items)
            for item in meals.flatMap(\.stations).flatMap(\.items) {
                precondition(item.dishKey.range(of: #"^[a-z0-9]+( [a-z0-9]+)*$"#, options: .regularExpression) != nil, item.name)
            }
            let plain = Set(items.filter { DishArt.emoji(for: $0.name) == "🍽️" }.map(\.name)).sorted()
            print("\((path as NSString).lastPathComponent): \(items.count) dishes; no specific drawing: \(plain.joined(separator: ", "))")
        }
    }
}
