//
//  SavedEventsView.swift
//  MyWes
//

import SwiftUI

struct SavedEventsView: View {
    @Environment(AppSession.self) private var session

    private var savedEvents: [Event] {
        session.catalog.savedEvents(ids: session.savedEventIDs)
    }

    private var upcoming: [Event] {
        let today = CampusTime.startOfToday()
        return savedEvents.filter { $0.startAt >= today }.sorted { $0.startAt < $1.startAt }
    }

    private var past: [Event] {
        let today = CampusTime.startOfToday()
        return savedEvents.filter { $0.startAt < today }.sorted { $0.startAt > $1.startAt }
    }

    private func savedLink(_ event: Event) -> some View {
        NavigationLink(value: AppRoute.event(event.id)) { EventListCard(event: event) }
            .buttonStyle(.plain)
    }

    var body: some View {
        ScrollView {
            CatalogStatusView(catalog: session.catalog, overlayPadding: 0) {
                LazyVStack(spacing: 10) {
                    if session.engagementError != nil {
                        EngagementErrorCaption()
                    }

                    ForEach(upcoming) { event in savedLink(event) }

                    if !past.isEmpty {
                        Text("Past")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(past) { event in savedLink(event).opacity(0.6) }
                    }

                    if savedEvents.isEmpty {
                        EmptyStateText(message: "No saved events yet. Tap Save event on any event to keep it here.")
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Saved")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        SavedEventsView()
            .appDestinations()
    }
    .environment(AppSession.preview())
}
#endif
