import SwiftUI

struct CampusRetry: View {
    let message: String
    let retry: () async -> Void
    var body: some View {
        VStack(spacing: 12) {
            Text(message).foregroundStyle(Theme.secondaryText)
            Button("Retry") { Task { await retry() } }
        }
        .frame(maxWidth: .infinity).padding()
    }
}

struct ProfileView: View {
    @Environment(AppSession.self) private var session
    @State private var name = ""
    @State private var year = ""
    @State private var interests = ""
    @State private var status: String?
    @State private var saveFailed = false
    @State private var signingOut = false
    @State private var loadedFields = false

    private var savedYear: String { session.currentUser?.classYear ?? "" }
    private var savedInterests: String { session.currentUser?.interests.joined(separator: ", ") ?? "" }
    private var hasChanges: Bool {
        name != session.profileName || year != savedYear || interests != savedInterests
    }

    private var followedOrgs: [Organization] {
        session.catalog.organizations.filter { session.isFollowing($0.id) }
    }

    var body: some View {
        Form {
            Section { identity }

            Section("Your campus") {
                NavigationLink(value: AppRoute.savedEvents) {
                    HStack {
                        Label("Saved events", systemImage: "bookmark.fill")
                        Spacer()
                        Text("\(session.savedEventCount)").foregroundStyle(Theme.secondaryText)
                    }
                }
                ForEach(followedOrgs) { org in
                    NavigationLink(value: AppRoute.organization(org.id)) {
                        Label(org.name, systemImage: "person.3.fill")
                    }
                }
                if session.followedOrgIDs.isEmpty {
                    NavigationLink(value: AppRoute.organizations) {
                        Label("Find organizations to follow", systemImage: "plus.circle.fill")
                    }
                }
            }

            Section("Edit profile") {
                LabeledContent("Name") {
                    TextField("Full name", text: $name).textContentType(.name)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("Class year") {
                    TextField("2029", text: $year).keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Interests")
                    TextField("Music, research, hiking", text: $interests, axis: .vertical)
                        .foregroundStyle(Theme.secondaryText)
                }
                Button(session.isSavingProfile ? "Saving…" : "Save changes") { Task { await save() } }
                    .fontWeight(.semibold)
                    .disabled(!hasChanges || session.isSavingProfile || signingOut)
                if let status {
                    Text(status).font(Typography.bodySmall)
                        .foregroundStyle(saveFailed ? .red : Theme.success)
                }
            }

            Section {
                Button(signingOut ? "Signing out…" : "Sign out", role: .destructive) {
                    signingOut = true
                    Task { await session.signOut(); signingOut = false }
                }.disabled(signingOut || session.isSavingProfile)
            }
        }
        .tint(Theme.cardinal)
        .navigationTitle("Profile")
        .onAppear {
            // Only on first appearance: returning from Saved events must not
            // throw away edits that haven't been saved.
            guard !loadedFields else { return }
            loadedFields = true
            resetFields()
        }
    }

    private var identity: some View {
        HStack(spacing: 14) {
            Text(String((session.currentUser?.firstName ?? "C").prefix(1)))
                .font(.system(size: 24, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 58, height: 58)
                .background(Theme.cardinal)
                .clipShape(Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.profileName.isEmpty ? "Add your name" : session.profileName)
                    .font(Typography.sectionTitle).foregroundStyle(Theme.ink)
                if !savedYear.isEmpty {
                    Text("Class of \(savedYear)")
                        .font(Typography.bodySmall).foregroundStyle(Theme.ink.opacity(0.8))
                }
                Text(session.currentUser?.email ?? "")
                    .font(Typography.caption).foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func resetFields() {
        name = session.profileName
        year = savedYear
        interests = savedInterests
    }

    private func save() async {
        status = nil
        do {
            try await session.saveProfile(name: name, year: year, interests: interests)
            resetFields()
            saveFailed = false
            status = "Profile saved."
        } catch {
            saveFailed = true
            status = (error as? ProfileEditError)?.localizedDescription ?? "Couldn’t save your profile. Please retry."
        }
    }
}
