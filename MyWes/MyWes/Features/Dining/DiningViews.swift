//
//  DiningViews.swift
//  MyWes
//

import SwiftUI
import SafariServices

// MARK: - Dining tab

struct DiningView: View {
    @Environment(AppSession.self) private var session
    @State private var showOpenOnly = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Campus dining").font(Typography.headlineLarge)
                Text("All hours are Eastern Time.")
                    .font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
                if let error = session.community.diningError {
                    CampusRetry(message: error) { await session.community.refresh(force: true) }
                }
                if !session.community.hasLoaded && session.community.dining.isEmpty { ProgressView() }
                if session.community.dining.isEmpty && session.community.hasLoaded && session.community.diningError == nil {
                    Text("No dining schedules have been published yet.")
                }
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    let venues = session.community.sortedDining
                    let visible = showOpenOnly ? venues.filter { $0.scheduledOpen(at: context.date) == true } : venues
                    VStack(alignment: .leading, spacing: 16) {
                        if !venues.isEmpty {
                            HStack(spacing: 8) {
                                FilterChip(title: "All locations", isSelected: !showOpenOnly) { showOpenOnly = false }
                                FilterChip(title: "Open now", isSelected: showOpenOnly) { showOpenOnly = true }
                            }
                        }
                        let unconfirmed = venues.filter { $0.hoursPublished && !$0.hasCurrentSchedule(at: context.date) }
                        if !unconfirmed.isEmpty {
                            unconfirmedHoursNotice(count: unconfirmed.count, total: venues.count)
                        }
                        if showOpenOnly && visible.isEmpty && !venues.isEmpty {
                            Text("Nothing is scheduled to be open right now.")
                                .font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
                        }
                        let bonAppetit = visible.filter { !$0.isIndependent }
                        let independent = visible.filter(\.isIndependent)
                        ForEach(bonAppetit) { venue in
                            DiningVenueCard(venue: venue, date: context.date)
                        }
                        if !independent.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Independent spots").font(Typography.sectionTitle).foregroundStyle(Theme.ink)
                                Text("Not run by Bon Appétit. They set their own prices, so meal plan points can go faster here.")
                                    .font(Typography.caption).foregroundStyle(Theme.secondaryText)
                            }
                            .padding(.top, 8)
                            ForEach(independent) { venue in
                                DiningVenueCard(venue: venue, date: context.date)
                            }
                        }
                    }
                }
            }.padding(Theme.screenPadding)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Dining").navigationBarTitleDisplayMode(.inline)
        .task { await session.community.refresh() }
        .refreshable { await session.community.refresh(force: true) }
    }

    /// Shown once at the top when saved hours are out of date (break, new term).
    private func unconfirmedHoursNotice(count: Int, total: Int) -> some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(systemImage: "calendar.badge.exclamationmark", tint: Theme.blueAccent, size: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text("Check hours before you go")
                    .font(Typography.bodyEmphasized).foregroundStyle(Theme.ink)
                Text("MyWes doesn’t have confirmed hours today for \(count) of \(total) locations. Campus may be on break.")
                    .font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
                Link("See official hours", destination: Self.officialHoursURL)
                    .font(Typography.label).foregroundStyle(Theme.cardinal)
                    .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Theme.blueAccent.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private static let officialHoursURL = URL(string: "https://www.wesleyan.edu/dining/Hours%20of%20Operation.html")!
}

// MARK: - Venue card

struct DiningVenueCard: View {
    let venue: DiningVenue
    let date: Date
    /// Compact cards (Home) skip weekly hours and notes.
    var compact = false
    @State private var showingOfficialMenu = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            openable
            if !compact { hoursAndDetails }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.background)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).stroke(Theme.border))
        .sheet(isPresented: $showingOfficialMenu) {
            if let url = venue.officialMenuURL { OfficialDiningMenu(url: url).ignoresSafeArea() }
        }
    }

    /// The whole card opens the menu. Only "Hours & details" acts on its own,
    /// and a location with no menu anywhere isn't tappable.
    @ViewBuilder private var openable: some View {
        if venue.hasInAppMenu {
            NavigationLink(value: AppRoute.diningMenu(venue.id)) { summary }
                .buttonStyle(.plain)
        } else if venue.officialMenuURL != nil {
            Button { showingOfficialMenu = true } label: { summary }
                .buttonStyle(.plain)
        } else {
            summary
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(venue.name).font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                statusPill
            }
            HStack(spacing: 6) {
                if venue.isIndependent {
                    Text("Independent")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.blueAccent)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Theme.blueAccent.opacity(0.12))
                        .clipShape(Capsule())
                }
                Text(venue.location).font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
            }

            if !venue.hoursPublished {
                Text("Hours aren’t published online. Check before you go.")
                    .font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
            } else if venue.scheduledOpen(at: date) != nil {
                HStack(spacing: 6) {
                    Text("Today: \(venue.hours(on: date))").font(Typography.bodySmall)
                    if venue.hasSpecialHours(on: date) {
                        Text("Special hours")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.cardinal)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Theme.savedBannerBackground)
                            .clipShape(Capsule())
                    }
                }
            } else {
                Text("Today’s hours aren’t confirmed.")
                    .font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
            }

            menuAccess

        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var hoursAndDetails: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            DisclosureGroup(venue.hoursPublished ? "Hours & details" : "Details") {
                VStack(alignment: .leading, spacing: 10) {
                    if venue.hoursPublished {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(0..<7, id: \.self) { offset in
                                weekRow(offset: offset)
                            }
                        }
                    }
                    if !venue.notes.isEmpty {
                        Text(venue.notes).font(Typography.caption).foregroundStyle(Theme.ink.opacity(0.8))
                    }
                    if venue.hoursPublished {
                        Text("Hours verified \(venue.verifiedOn) · valid through \(venue.validThrough)")
                            .font(Typography.caption).foregroundStyle(Theme.secondaryText)
                    }
                    if let url = URL(string: venue.sourceUrl), url.scheme == "https",
                       url.host == "www.wesleyan.edu" || url.host == "weswings.com" {
                        Link(venue.isIndependent ? "Official info" : "Official hours and exceptions", destination: url)
                            .font(Typography.bodySmall)
                    }
                }
                .padding(.top, 8)
            }
            .font(Typography.label)
            .tint(Theme.ink)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
    }

    /// Says what tapping the card opens, or that there's no menu to open.
    @ViewBuilder private var menuAccess: some View {
        if venue.menuURLSlug != nil {
            menuLabel("See today’s menu", systemImage: "fork.knife")
        } else if venue.specialsFeed != nil {
            menuLabel("See posted specials", systemImage: "photo.on.rectangle")
        } else {
            Label("Menu data isn’t available in MyWes", systemImage: "info.circle")
                .font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
            if venue.officialMenuURL != nil {
                menuLabel("View official menu page", systemImage: "safari")
            }
        }
    }

    private func menuLabel(_ title: String, systemImage: String) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
                .font(.subheadline.bold())
                .foregroundStyle(Theme.cardinal)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Theme.savedBannerBackground)
                .clipShape(Capsule())
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.secondaryText)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var statusPill: some View {
        if let open = venue.scheduledOpen(at: date) {
            let tint = open ? Theme.success : Theme.secondaryText
            Text(venue.statusDetail(at: date) ?? (open ? "Open now" : "Closed"))
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(tint.opacity(0.10))
                .clipShape(Capsule())
                .fixedSize()
        }
    }

    private func weekRow(offset: Int) -> some View {
        let day = DiningVenue.calendar.date(byAdding: .day, value: offset, to: date) ?? date
        return HStack(alignment: .top) {
            Text(offset == 0 ? "Today" : DiningDateFormat.weekday.string(from: day))
                .frame(width: 56, alignment: .leading)
                .fontWeight(offset == 0 ? .semibold : .regular)
            Text(venue.hasCurrentSchedule(at: day) ? venue.hours(on: day) : "Not yet published")
                .foregroundStyle(venue.hasCurrentSchedule(at: day) ? Theme.ink : Theme.secondaryText)
            if venue.hasSpecialHours(on: day) && venue.hasCurrentSchedule(at: day) {
                Text("•").foregroundStyle(Theme.cardinal).accessibilityLabel("Special hours")
            }
        }.font(Typography.caption)
    }
}

/// One-line dining status for Home: name, open/closed detail, chevron.
struct DiningStatusRow: View {
    let venue: DiningVenue
    let date: Date

    private var open: Bool? { venue.scheduledOpen(at: date) }

    private var detail: String {
        guard venue.hoursPublished else { return "Hours not published" }
        guard let open else { return "Check official hours" }
        if let status = venue.statusDetail(at: date), status != "Open now" { return status }
        return open ? "Open now" : "Closed"
    }

    var body: some View {
        NavigationLink(value: venue.hasInAppMenu ? AppRoute.diningMenu(venue.id) : AppRoute.dining) {
            HStack(spacing: 12) {
                Circle()
                    .fill(open == true ? Theme.success : Theme.border)
                    .frame(width: 9, height: 9)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(venue.name)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text(detail)
                        .font(Typography.caption)
                        .foregroundStyle(open == true ? Theme.success : Theme.secondaryText)
                }
                Spacer(minLength: 8)
                if venue.hasInAppMenu {
                    Text(venue.menuURLSlug != nil ? "Menu" : "Specials")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.cardinal)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

enum DiningDateFormat {
    static let weekday: DateFormatter = make("EEE M/d")
    static let chipDay: DateFormatter = make("EEE")
    static let chipDate: DateFormatter = make("MMM d")
    static let long: DateFormatter = make("EEEE, MMMM d")
    static let posted: DateFormatter = make("EEE, MMM d 'at' h:mm a")

    private static func make(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = CampusTime.timeZone
        f.dateFormat = format
        return f
    }
}

// MARK: - Menu

struct DiningMenuView: View {
    let venueID: UUID
    @Environment(AppSession.self) private var session

    @State private var dayOffset = 0
    @State private var fetchedMeals: [DiningMeal] = []
    @State private var selectedMealID: String?
    @State private var diet: DiningDiet?
    @State private var searchText = ""
    @State private var expandedStations: Set<String> = []
    @State private var selectedStationID: String?
    @State private var loading = false
    @State private var error: String?
    @State private var selectedItem: DiningMenuItem?
    @State private var showingOfficialPage = false

    private var venue: DiningVenue? { session.community.dining.first { $0.id == venueID } }

    private func day(_ offset: Int) -> Date {
        DiningVenue.calendar.date(byAdding: .day, value: offset, to: Date()) ?? Date()
    }

    private var dateKey: String { DiningVenue.dateKey(day(dayOffset)) }

    /// Bon Appétit meals plus hand-entered ones (late night), in time order.
    private var meals: [DiningMeal] {
        let manual = venue?.manualMeals(on: day(dayOffset)) ?? []
        return (fetchedMeals + manual).sorted { ($0.start ?? 0) < ($1.start ?? 0) }
    }

    private var selectedMeal: DiningMeal? {
        meals.first { $0.id == selectedMealID } ?? meals.first
    }

    private var query: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isFiltering: Bool { diet != nil || !query.isEmpty }

    private var summaries: [String: DishSummary] { session.dishes.summaries(at: venueID) }
    private var dishKeys: [String] { meals.flatMap(\.stations).flatMap(\.items).map(\.dishKey) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16, pinnedViews: []) {
                header
                dayPicker
                if meals.count > 1 { mealPicker }
                if let diet { activeDiet(diet) }
                content
                footer
            }
            .padding(Theme.screenPadding)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(venue?.name ?? "Menu")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Search this menu")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { dietMenu } }
        .task(id: dateKey) { await load(force: false) }
        .task(id: dishKeys) { await session.dishes.load(location: venueID, keys: dishKeys) }
        .refreshable {
            await load(force: true)
            await session.dishes.load(location: venueID, keys: dishKeys)
        }
        .sheet(item: $selectedItem) { item in
            DiningItemDetail(item: item, locationID: venueID, canContribute: dayOffset == 0)
        }
        .sheet(isPresented: $showingOfficialPage) {
            if let url = officialURL { OfficialDiningMenu(url: url).ignoresSafeArea() }
        }
    }

    private var officialURL: URL? {
        venue?.menuURLSlug.flatMap { BonAppetitMenu.url(slug: $0, dateKey: dateKey) }
    }

    // MARK: Sections

    @ViewBuilder private var header: some View {
        if let venue {
            VStack(alignment: .leading, spacing: 4) {
                Text(DiningDateFormat.long.string(from: day(dayOffset)))
                    .font(Typography.eyebrow).foregroundStyle(Theme.cardinal)
                if venue.hasCurrentSchedule(at: day(dayOffset)) {
                    Text("Hours: \(venue.hours(on: day(dayOffset)))")
                        .font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
                }
            }
            if !loading || !meals.isEmpty {
                ForEach(unlistedServices, id: \.start) { period in unlistedNotice(period) }
            }
        }
    }

    /// Official service periods that Bon Appétit publishes no menu for (late night).
    private var unlistedServices: [DiningPeriod] {
        guard let venue, error == nil, venue.hasCurrentSchedule(at: day(dayOffset)),
              let periods = venue.periods(on: day(dayOffset)), !meals.isEmpty else { return [] }
        return BonAppetitMenu.unlistedPeriods(periods, meals: meals)
    }

    private var minuteNow: Int {
        let calendar = DiningVenue.calendar
        let now = Date()
        return calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
    }

    private func unlistedNotice(_ period: DiningPeriod) -> some View {
        let name = BonAppetitMenu.serviceName(for: period)
        let happening = dayOffset == 0 && minuteNow >= period.start && minuteNow < period.end
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: period.start >= 21 * 60 ? "moon.stars.fill" : "clock")
                .foregroundStyle(Theme.blueAccent)
                .font(.system(size: 18))
            VStack(alignment: .leading, spacing: 3) {
                Text(happening ? "\(name) is on now · \(period.label)" : "\(name) · \(period.label)")
                    .font(Typography.bodyEmphasized).foregroundStyle(Theme.ink)
                Text("Bon Appétit doesn’t publish a menu for this service, so MyWes can’t show it. The menus below are for the meals it does list.")
                    .font(Typography.caption).foregroundStyle(Theme.secondaryText)
                if venue?.name == "Summerfields" {
                    Text("Late night orders go through the Wes2Go app (order by 12:30 AM).")
                        .font(Typography.caption).foregroundStyle(Theme.secondaryText)
                    Wes2GoLink().padding(.top, 2)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.blueAccent.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius))
    }

    private var dayPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(0..<7, id: \.self) { offset in
                    let date = day(offset)
                    Button {
                        guard dayOffset != offset else { return }
                        dayOffset = offset
                        selectedMealID = nil
                        selectedStationID = nil
                        expandedStations = []
                    } label: {
                        VStack(spacing: 2) {
                            Text(offset == 0 ? "Today" : DiningDateFormat.chipDay.string(from: date))
                                .font(.system(size: 13, weight: .bold))
                            Text(DiningDateFormat.chipDate.string(from: date))
                                .font(.system(size: 11))
                        }
                        .foregroundStyle(dayOffset == offset ? .white : Theme.ink)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(dayOffset == offset ? Theme.cardinal : Theme.background)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.chipRadius, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Theme.chipRadius, style: .continuous)
                            .stroke(dayOffset == offset ? Theme.cardinal : Theme.border, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(dayOffset == offset ? .isSelected : [])
                }
            }
        }
        .scrollClipDisabled()
    }

    private var mealPicker: some View {
        Picker("Meal", selection: Binding(
            get: { selectedMeal?.id ?? "" },
            set: { selectedMealID = $0; selectedStationID = nil; expandedStations = [] }
        )) {
            ForEach(meals) { meal in Text(meal.name).tag(meal.id) }
        }
        .pickerStyle(.segmented)
    }

    private var dietMenu: some View {
        Menu {
            Picker("Dietary filter", selection: $diet) {
                Text("Everything").tag(DiningDiet?.none)
                ForEach(DiningDiet.allCases) { option in Text(option.label).tag(DiningDiet?.some(option)) }
            }
        } label: {
            Label("Dietary filter", systemImage: diet == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .tint(Theme.cardinal)
        .accessibilityValue(diet?.label ?? "Everything")
    }

    private func activeDiet(_ option: DiningDiet) -> some View {
        Button { diet = nil } label: {
            HStack(spacing: 6) {
                Text(option.label)
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
            }
            .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Theme.ink, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Removes this filter")
    }

    /// Jump straight to one station instead of scrolling past the others.
    private func stationPicker(_ stations: [DiningStation]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(title: "All", isSelected: selectedStationID == nil) { selectedStationID = nil }
                ForEach(stations) { station in
                    FilterChip(title: station.name, isSelected: selectedStationID == station.id) { selectedStationID = station.id }
                }
            }
        }
        .scrollClipDisabled()
    }

    private func highlightsSection(_ items: [DiningMenuItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(items.contains { summaries[$0.dishKey]?.averageLabel != nil } ? "Student favorites" : "Today’s highlights")
                .font(Typography.sectionTitle).foregroundStyle(Theme.ink)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(items) { item in
                        Button { selectedItem = item } label: {
                            DishHighlightCard(item: item, summary: summaries[item.dishKey])
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 1)
            }
            .scrollClipDisabled()
        }
    }

    @ViewBuilder private var content: some View {
        if loading && meals.isEmpty {
            ProgressView("Loading menu…").frame(maxWidth: .infinity).padding(.vertical, 24)
        } else if let error, meals.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(error).foregroundStyle(Theme.secondaryText)
                HStack {
                    Button("Retry") { Task { await load(force: true) } }
                        .buttonStyle(.borderedProminent).tint(Theme.cardinal)
                    if officialURL != nil {
                        Button("Open Bon Appétit page") { showingOfficialPage = true }
                    }
                }
            }
        } else if meals.isEmpty {
            Text("No menu has been published for this day. The location may be closed.")
                .foregroundStyle(Theme.secondaryText)
        } else if let meal = selectedMeal {
            if let time = meal.timeLabel {
                HStack(spacing: 6) {
                    Text("\(meal.name) · \(time)")
                    if dayOffset == 0, let end = meal.end, minuteNow >= end {
                        Text("· ended").foregroundStyle(Theme.cardinal)
                    }
                }
                .font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
            }
            if let note = meal.sourceNote {
                VStack(alignment: .leading, spacing: 6) {
                    Label(note, systemImage: "hand.raised")
                        .font(Typography.caption).foregroundStyle(Theme.secondaryText)
                    Wes2GoLink()
                }
            }
            let stations = filteredStations(meal)
            if stations.isEmpty {
                Text(!query.isEmpty ? "No items match “\(query)”."
                     : diet.map { "No \($0.label.lowercased()) items listed for \(meal.name.lowercased())." }
                     ?? "Nothing is listed for \(meal.name.lowercased()).")
                    .foregroundStyle(Theme.secondaryText)
            }
            let mains = stations.filter { !$0.isStaple }
            let staples = stations.filter(\.isStaple)
            if isFiltering {
                ForEach(stations) { station in stationSection(station) }
            } else {
                if mains.count > 1 { stationPicker(mains) }
                if let chosen = mains.first(where: { $0.id == selectedStationID }) {
                    stationSection(chosen)
                } else {
                    let highlights = meal.itemCount > 8 ? meal.highlights(summaries) : []
                    if highlights.count > 2 { highlightsSection(highlights) }
                    ForEach(mains) { station in stationSection(station) }
                    if !staples.isEmpty { staplesSection(staples) }
                }
            }
        }
    }

    private func filteredStations(_ meal: DiningMeal) -> [DiningStation] {
        guard isFiltering else { return meal.stations }
        return meal.stations.compactMap { station in
            var copy = station
            copy.items = station.items.filter { item in
                item.matches(diet) && (query.isEmpty
                    || item.name.localizedCaseInsensitiveContains(query)
                    || item.details.localizedCaseInsensitiveContains(query))
            }
            return copy.items.isEmpty ? nil : copy
        }
    }

    private func stationSection(_ station: DiningStation) -> some View {
        let expanded = isFiltering || selectedStationID == station.id || expandedStations.contains(station.id)
        // Lead with the kitchen's featured dishes; otherwise the first few.
        let featured = station.featuredItems
        let visible = expanded || station.items.count <= 4 ? station.items
            : featured.isEmpty ? Array(station.items.prefix(4)) : featured
        let hiddenCount = station.items.count - visible.count

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(station.name).font(Typography.sectionTitle).foregroundStyle(Theme.ink)
                Spacer()
                Text("\(station.items.count) item\(station.items.count == 1 ? "" : "s")")
                    .font(Typography.caption).foregroundStyle(Theme.secondaryText)
            }
            if !station.note.isEmpty {
                Text(station.note).font(Typography.caption).foregroundStyle(Theme.secondaryText)
            }
            ForEach(visible) { item in
                Button { selectedItem = item } label: { DiningItemRow(item: item, summary: summaries[item.dishKey]) }
                    .buttonStyle(.plain)
            }
            if !isFiltering && selectedStationID != station.id && (hiddenCount > 0 || expandedStations.contains(station.id)) {
                Button(expanded ? "Show fewer" : "Show \(hiddenCount) more") {
                    if expanded { expandedStations.remove(station.id) } else { expandedStations.insert(station.id) }
                }
                .font(Typography.label).foregroundStyle(Theme.cardinal)
            }
        }
        .padding(.top, 4)
    }

    /// Condiments, drinks, cereal: over half the menu, so they start collapsed.
    private func staplesSection(_ stations: [DiningStation]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Always out").font(Typography.sectionTitle).foregroundStyle(Theme.ink).padding(.bottom, 6)
            ForEach(stations) { station in
                DisclosureGroup {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if !station.note.isEmpty {
                            Text(station.note).font(Typography.caption).foregroundStyle(Theme.secondaryText)
                        }
                        ForEach(station.items) { item in
                            Button { selectedItem = item } label: { DiningStapleRow(item: item) }
                                .buttonStyle(.plain)
                        }
                    }
                } label: {
                    HStack {
                        Text(station.name).font(Typography.bodyEmphasized).foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(station.items.count)").font(Typography.caption).foregroundStyle(Theme.secondaryText)
                    }
                    .padding(.vertical, 6)
                }
                .tint(Theme.secondaryText)
                Divider()
            }
        }
        .padding(.top, 4)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            Text("From Bon Appétit’s published menu. Items and labels can change, and dishes may share equipment with allergens. Ask dining staff about your dietary needs.")
                .font(Typography.caption).foregroundStyle(Theme.secondaryText)
            if officialURL != nil {
                Button("Open on Bon Appétit") { showingOfficialPage = true }.font(Typography.bodySmall)
            }
        }
    }

    // MARK: Loading

    private func load(force: Bool) async {
        guard let slug = venue?.menuURLSlug else {
            fetchedMeals = []
            error = "This location doesn’t publish a menu."
            return
        }
        let key = dateKey
        loading = true
        defer { loading = false }
        do {
            let result = try await DiningMenuService.shared.meals(slug: slug, dateKey: key, forceRefresh: force)
            guard key == dateKey, !Task.isCancelled else { return }
            fetchedMeals = result
            error = nil
            let all = meals
            if selectedMealID == nil || !all.contains(where: { $0.id == selectedMealID }) {
                selectedMealID = BonAppetitMenu.defaultMeal(all, minuteOfDay: dayOffset == 0 ? minuteNow : nil)?.id
            }
        } catch is CancellationError {
            return
        } catch {
            guard key == dateKey, !Task.isCancelled else { return }
            fetchedMeals = []
            self.error = (error as? URLError)?.code == .notConnectedToInternet
                ? "You’re offline. Connect to load the menu."
                : "Couldn’t load the menu right now."
        }
    }
}

/// Opens the App Store to Transact Mobile Ordering (Wesleyan's Wes2Go);
/// the page shows "Open" when the app is already installed.
struct Wes2GoLink: View {
    private static let url = URL(string: "itms-apps://search.itunes.apple.com/WebObjects/MZSearch.woa/wa/search?media=software&term=Transact%20Mobile%20Ordering")!

    var body: some View {
        Link(destination: Self.url) {
            Label("Order in Wes2Go", systemImage: "bag")
                .font(.subheadline.bold())
                .foregroundStyle(Theme.cardinal)
        }
        .accessibilityHint("Opens the App Store page for Transact Mobile Ordering")
    }
}

// MARK: - Routing

/// Bon Appétit locations get the full menu; WesWings and Red & Black Café get
/// their posted specials; anything else explains that no menu data exists.
struct DiningMenuRouter: View {
    let venueID: UUID
    @Environment(AppSession.self) private var session

    var body: some View {
        if let venue = session.community.dining.first(where: { $0.id == venueID }) {
            if venue.menuURLSlug != nil {
                DiningMenuView(venueID: venueID)
            } else if let feed = venue.specialsFeed {
                DiningSpecialsView(venue: venue, source: feed)
            } else {
                ContentUnavailableView {
                    Label("No menu in MyWes", systemImage: "fork.knife")
                } description: {
                    Text("\(venue.name) doesn’t publish menu data MyWes can show.")
                } actions: {
                    if let url = venue.officialMenuURL { Link("Open official menu page", destination: url) }
                }
                .navigationTitle(venue.name)
            }
        } else {
            ContentUnavailableView("Location unavailable", systemImage: "fork.knife")
        }
    }
}

// MARK: - Posted specials (WesWings, Red & Black Café)

struct DiningSpecialsView: View {
    let venue: DiningVenue
    let source: WesWingsSpecials.Source

    @State private var posts: [DiningSpecialPost] = []
    @State private var loading = false
    @State private var error: String?
    @State private var loaded = false
    @State private var showingOfficialMenu = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Posted specials").font(Typography.headlineMedium).foregroundStyle(Theme.ink)
                    Label("\(venue.name) posts photos of its specials board. MyWes shows those photos as posted and can’t list, search, or filter the items.",
                          systemImage: "info.circle")
                        .font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
                }

                if loading && posts.isEmpty {
                    ProgressView("Loading specials…").frame(maxWidth: .infinity).padding(.vertical, 24)
                } else if let error, posts.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(error).foregroundStyle(Theme.secondaryText)
                        Button("Retry") { Task { await load(force: true) } }
                            .buttonStyle(.borderedProminent).tint(Theme.cardinal)
                    }
                } else if loaded && posts.isEmpty {
                    Text("No specials have been posted in the last few days.")
                        .foregroundStyle(Theme.secondaryText)
                }

                ForEach(posts) { post in specialCard(post) }

                VStack(alignment: .leading, spacing: 6) {
                    Divider()
                    if venue.officialMenuURL != nil {
                        Button("Full menu on weswings.com") { showingOfficialMenu = true }
                            .font(.subheadline.bold()).foregroundStyle(Theme.cardinal)
                        Text("The full menu is a set of photos the restaurant hasn’t updated recently. Prices and items may have changed.")
                            .font(Typography.caption).foregroundStyle(Theme.secondaryText)
                    }
                    Text("Specials come from weswings.com. Ask staff about ingredients and allergens.")
                        .font(Typography.caption).foregroundStyle(Theme.secondaryText)
                }
            }
            .padding(Theme.screenPadding)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(venue.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load(force: false) }
        .refreshable { await load(force: true) }
        .sheet(isPresented: $showingOfficialMenu) {
            if let url = venue.officialMenuURL { OfficialDiningMenu(url: url).ignoresSafeArea() }
        }
    }

    private func specialCard(_ post: DiningSpecialPost) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(post.title).font(.headline).foregroundStyle(Theme.ink)
            Text("Posted \(DiningDateFormat.posted.string(from: post.postedAt))")
                .font(Typography.caption).foregroundStyle(Theme.secondaryText)
            if post.imageURLs.isEmpty {
                Text("This post has no photo.").font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
            }
            ForEach(post.imageURLs, id: \.self) { url in
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius))
                            .accessibilityLabel("Photo of the \(post.title) board. Open the post for details.")
                    case .failure:
                        Text("Couldn’t load the photo.").font(Typography.bodySmall).foregroundStyle(Theme.secondaryText)
                    default:
                        ProgressView().frame(maxWidth: .infinity, minHeight: 160)
                    }
                }
            }
            Link("Open post on weswings.com", destination: post.link).font(Typography.bodySmall)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).stroke(Theme.border))
    }

    private func load(force: Bool) async {
        loading = true
        defer { loading = false; loaded = true }
        do {
            posts = try await DiningMenuService.shared.specials(source, forceRefresh: force)
            error = nil
        } catch {
            guard !Task.isCancelled else { return }
            posts = []
            self.error = (error as? URLError)?.code == .notConnectedToInternet
                ? "You’re offline. Connect to load specials."
                : "Couldn’t load specials right now."
        }
    }
}

// MARK: - Item views

struct DiningItemRow: View {
    let item: DiningMenuItem
    let summary: DishSummary?

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            DishPicture(name: item.name, photoPath: summary?.photoPath)
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).font(Typography.bodyEmphasized).foregroundStyle(Theme.ink)
                    .lineLimit(2).multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    DishRatingLabel(summary: summary)
                    if let price = item.price {
                        Text(price).font(Typography.label).foregroundStyle(Theme.ink)
                    } else if let calories = item.calories {
                        Text("\(calories) cal").font(Typography.caption).foregroundStyle(Theme.secondaryText)
                    }
                }
                if !item.dietary.isEmpty {
                    DietaryTags(labels: item.dietary)
                } else if !item.details.isEmpty {
                    Text(item.details.replacingOccurrences(of: "\n", with: " · "))
                        .font(Typography.caption).foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).stroke(Theme.border))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows details and ratings")
    }
}

struct DietaryTags: View {
    let labels: [String]

    var body: some View {
        // Wraps onto extra lines on narrow screens.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) { tags }
            VStack(alignment: .leading, spacing: 4) { tags }
        }
    }

    @ViewBuilder private var tags: some View {
        ForEach(labels, id: \.self) { label in
            Text(label)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(color(for: label))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(color(for: label).opacity(0.12))
                .clipShape(Capsule())
        }
    }

    private func color(for label: String) -> Color {
        switch label {
        case DiningDiet.vegan.label, DiningDiet.vegetarian.label: Theme.success
        case DiningDiet.withoutGluten.label: Theme.blueAccent
        default: Theme.secondaryText
        }
    }
}

struct OfficialDiningMenu: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
