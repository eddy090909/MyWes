//
//  EventService.swift
//  MyWes
//

import Foundation
import Supabase

struct EventService {
    let client: SupabaseClient

    /// The server returns a limited number of rows per request, so upcoming
    /// events are requested on their own, soonest first. Past events (for Saved)
    /// go back about a semester, newest first, and can never crowd them out.
    func fetchEvents() async throws -> [Event] {
        let today = CampusTime.startOfToday()
        let cutoff = today.ISO8601Format()
        let earliest = today.addingTimeInterval(-180 * 86_400).ISO8601Format()
        async let upcoming = upcomingRows(from: cutoff)
        async let past = pastRows(from: earliest, before: cutoff)
        let rows = try await past.reversed() + upcoming

        return rows.map { row in
            Event(
                id: row.id,
                title: row.title,
                category: row.category,
                location: row.location,
                orgID: row.orgId,
                description: row.description,
                startAt: row.startAt,
                endAt: row.endAt,
                isAllDay: row.isAllDay,
                sourceURL: row.sourceUrl.flatMap(URL.init(string:)).flatMap {
                    $0.scheme == "https" && $0.host == "events.wesleyan.edu" ? $0 : nil
                }
            )
        }
    }

    // "*" (not a column list) so these work before and after the campus
    // calendar migration adds is_all_day/source_url.
    private func upcomingRows(from cutoff: String) async throws -> [EventRecord] {
        try await client.from("events").select()
            .gte("start_at", value: cutoff)
            .order("start_at").order("id")
            .limit(1000)
            .execute().value
    }

    private func pastRows(from earliest: String, before cutoff: String) async throws -> [EventRecord] {
        try await client.from("events").select()
            .gte("start_at", value: earliest)
            .lt("start_at", value: cutoff)
            .order("start_at", ascending: false).order("id")
            .limit(200)
            .execute().value
    }
}
