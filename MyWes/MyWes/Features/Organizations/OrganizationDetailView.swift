//
//  OrganizationDetailView.swift
//  MyWes
//

import SwiftUI

struct OrganizationDetailView: View {
    let orgID: UUID
    @Environment(AppSession.self) private var session

    private var organization: Organization? {
        session.catalog.organization(id: orgID)
    }

    private var upcomingEvents: [Event] {
        session.catalog.events(hostedBy: orgID)
    }

    private var isFollowing: Bool {
        session.isFollowing(orgID)
    }

    var body: some View {
        Group {
            if let organization {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header(organization)

                        VStack(alignment: .leading, spacing: 0) {
                            Text(organization.name)
                                .font(.system(size: 22, weight: .heavy))
                                .foregroundStyle(Theme.ink)
                                .padding(.bottom, 4)

                            Text("\(organization.category) · \(organization.memberCount) members")
                                .font(Typography.bodySmall)
                                .foregroundStyle(Theme.secondaryText)
                                .padding(.bottom, 16)

                            FollowButton(
                                isFollowing: isFollowing,
                                isWide: true
                            ) {
                                session.toggleFollow(orgID)
                            }
                            .padding(.bottom, session.engagementError == nil ? 18 : 10)

                            if session.engagementError != nil {
                                EngagementErrorCaption()
                                    .padding(.bottom, 18)
                            }

                            Text(organization.description)
                                .font(.system(size: 14))
                                .foregroundStyle(Theme.ink.opacity(0.85))
                                .lineSpacing(4)
                                .padding(.bottom, 18)

                            Text("Upcoming events")
                                .font(Typography.sectionTitle)
                                .foregroundStyle(Theme.ink)
                                .padding(.bottom, 10)

                            if upcomingEvents.isEmpty {
                                Text("No upcoming events posted.")
                                    .font(Typography.bodySmall)
                                    .foregroundStyle(Theme.secondaryText)
                                    .padding(.bottom, 16)
                            } else {
                                VStack(spacing: 8) {
                                    ForEach(upcomingEvents) { event in
                                        NavigationLink(value: AppRoute.event(event.id)) {
                                            EventListCard(event: event)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.bottom, 16)
                            }

                            contactLine(organization)
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 40)
                    }
                }
                .background(Theme.background.ignoresSafeArea())
                .ignoresSafeArea(edges: .top)
            } else {
                CatalogItemStatusView(
                    catalog: session.catalog,
                    title: "Organization unavailable",
                    systemImage: "person.3"
                )
            }
        }
        // The system back button keeps swipe-to-go-back working.
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private func header(_ organization: Organization) -> some View {
        let tint = organizationPlaceholderColor(for: organization.category)
        return LinearGradient(colors: [tint.opacity(0.18), tint.opacity(0.04)],
                              startPoint: .topLeading, endPoint: .bottomTrailing)
            .frame(height: 200)
            .overlay(alignment: .bottomLeading) {
                Text(String(organization.name.prefix(1)))
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(tint)
                    .frame(width: 68, height: 68)
                    .background(tint.opacity(0.14))
                    .background(Theme.background)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Theme.background, lineWidth: 4))
                    .accessibilityHidden(true)
                    .padding(.leading, 20)
                    .offset(y: 34)
            }
            .padding(.bottom, 46)
    }

    @ViewBuilder
    private func contactLine(_ organization: Organization) -> some View {
        let email = organization.contactEmail?.trimmingCharacters(in: .whitespacesAndNewlines)
        let handle = organization.instagramHandle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasEmail = !(email?.isEmpty ?? true)
        let hasHandle = !(handle?.isEmpty ?? true)

        if hasEmail || hasHandle {
            HStack(spacing: 6) {
                if let email, hasEmail, let mailURL = URL(string: "mailto:\(email)") {
                    Link(destination: mailURL) {
                        Label(email, systemImage: "envelope")
                    }
                }

                if hasEmail && hasHandle {
                    Text("·")
                        .foregroundStyle(Theme.secondaryText)
                }

                if let handle, hasHandle {
                    let trimmed = handle.hasPrefix("@") ? String(handle.dropFirst()) : handle
                    if let instagramURL = URL(string: "https://instagram.com/\(trimmed)") {
                        Link(destination: instagramURL) {
                            Text("@\(trimmed)")
                        }
                    } else {
                        Text("@\(trimmed)")
                    }
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(Theme.secondaryText)
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        OrganizationDetailView(orgID: MockData.IDs.org1)
            .appDestinations()
    }
    .environment(AppSession.preview())
}
#endif
