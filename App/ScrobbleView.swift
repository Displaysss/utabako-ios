import SwiftUI

struct ScrobbleView: View {
    private let scrobbler = Scrobbler.shared
    @State private var username = ""
    @State private var password = ""
    @State private var key = ""
    @State private var secret = ""
    @State private var token = ""
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                card(.lastfm) {
                    field("Username", text: $username)
                    SecureField("Password", text: $password).frame(minHeight: 44)
                    field("API key", text: $key)
                    SecureField("Shared secret", text: $secret).frame(minHeight: 44)
                    signIn(ready: ![username, password, key, secret].contains("")) {
                        await scrobbler.signIn(username: username, password: password, key: key, secret: secret)
                        if scrobbler.users[.lastfm] != nil {
                            password = ""
                        }
                    }
                    Link("Get an API key", destination: URL(string: "https://www.last.fm/api/account/create")!)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                card(.listenbrainz) {
                    SecureField("User token", text: $token).frame(minHeight: 44)
                    signIn(ready: !token.isEmpty) {
                        await scrobbler.signIn(token: token)
                        if scrobbler.users[.listenbrainz] != nil {
                            token = ""
                        }
                    }
                    Link("Get your token", destination: URL(string: "https://listenbrainz.org/settings/")!)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                Text("A song counts after half of it or 4 minutes. Offline plays are sent when you are back online. Songs with no artist are skipped.")
                    .font(.footnote)
                    .foregroundStyle(Theme.soft)
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .background { MusicBoxBackground() }
        .navigationTitle("Scrobbling")
        .onAppear { scrobbler.flush() }
    }

    private func card(_ service: ScrobbleService, @ViewBuilder signedOut: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(service.name).font(.headline).foregroundStyle(Theme.soft).padding(.leading, 8)
            VStack(alignment: .leading, spacing: 4) {
                if let user = scrobbler.users[service] {
                    Text("Signed in as \(user)").frame(minHeight: 44)
                    Text("Waiting to send: \(scrobbler.waiting[service] ?? 0)")
                        .foregroundStyle(Theme.soft)
                        .frame(minHeight: 44)
                    Button("Send now") { scrobbler.flush() }.frame(minHeight: 44)
                    Button("Sign out", role: .destructive) { scrobbler.signOut(service) }.frame(minHeight: 44)
                } else {
                    signedOut()
                }
                if let problem = scrobbler.problems[service] {
                    Text(problem).font(.footnote).foregroundStyle(.orange)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(in: .rect(cornerRadius: 22))
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .frame(minHeight: 44)
    }

    private func signIn(ready: Bool, run: @escaping @MainActor () async -> Void) -> some View {
        Button(busy ? "Signing in..." : "Sign in") {
            busy = true
            Task {
                await run()
                busy = false
            }
        }
        .disabled(!ready || busy)
        .frame(minHeight: 44)
    }
}
