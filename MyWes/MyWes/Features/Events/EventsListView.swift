//
//  EventsListView.swift
//  MyWes
//

import SwiftUI

struct EventsListView: View {
    @Environment(AppSession.self) private var session
    @State private var selectedCategory = "All"

    private var filteredEvents: [Event] {
        let upcoming = session.catalog.upcomingEvents
        guard selectedCategory != "All" else { return upcoming }
        return upcoming.filter { $0.category == selectedCategory }
    }

    private struct EventDay: Identifiable {
        let id: Date
        let events: [Event]
    }

    private var eventDays: [EventDay] {
        let byDay = Dictionary(grouping: filteredEvents) { CampusTime.startOfToday(now: $0.startAt) }
        return byDay.keys.sorted().map { EventDay(id: $0, events: byDay[$0] ?? []) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CatalogStatusView(
                    catalog: session.catalog,
                    emptyMessage: "No events posted."
                ) {
                    loadedContent
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Events")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private var loadedContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(session.catalog.eventFilterCategories, id: \.self) { category in
                        FilterChip(
                            title: category,
                            isSelected: selectedCategory == category
                        ) {
                            selectedCategory = category
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 8)
            .padding(.bottom, 12)

            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(eventDays) { day in
                    Text(CampusTime.dayTitle(day.id))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.top, 8)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(day.events) { event in
                        NavigationLink(value: AppRoute.event(event.id)) {
                            EventListCard(event: event)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if filteredEvents.isEmpty {
                    EmptyStateText(
                        message: selectedCategory == "All"
                            ? "No upcoming events."
                            : "No upcoming events match this filter."
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        EventsListView()
            .appDestinations()
    }
    .environment(AppSession.preview())
}
#endif
