import SwiftUI

struct PCView: View {
    let player: SongPlayer
    @Bindable private var link = PCLink.shared
    @State private var code = ""

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if link.paired {
                    connected
                } else {
                    pairing
                }
                if !link.status.isEmpty {
                    Text(link.status)
                        .font(.footnote)
                        .foregroundStyle(Theme.soft)
                        .multilineTextAlignment(.center)
                }
                if link.paired {
                    ForEach(link.songs) { song in
                        row(song)
                    }
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .background { MusicBoxBackground() }
        .navigationTitle("My PC")
        .task {
            if link.paired {
                await link.refresh()
            }
        }
    }

    private var pairing: some View {
        VStack(spacing: 14) {
            Text("On your PC, open Utabako, go to Settings, turn on the iPhone option and show a pairing code.")
                .foregroundStyle(Theme.soft)
                .multilineTextAlignment(.center)
            field("Address, like 192.168.1.20:47800", text: $link.address)
                .keyboardType(.numbersAndPunctuation)
            field("6-digit code", text: $code)
                .keyboardType(.numberPad)
            Button("Pair") {
                Task { await link.pair(code) }
            }
            .buttonStyle(.glassProminent)
            .disabled(link.busy || code.count != 6 || link.address.isEmpty)
        }
    }

    private var connected: some View {
        VStack(spacing: 14) {
            field("Address", text: $link.address)
                .keyboardType(.numbersAndPunctuation)
            HStack {
                Button("Refresh") {
                    Task { await link.refresh() }
                }
                .buttonStyle(.glass)
                Button("Forget") {
                    link.forget()
                    code = ""
                }
                .buttonStyle(.glass)
            }
            .disabled(link.busy)
            Button("Get all new songs") {
                Task { await link.get(link.songs, player: player) }
            }
            .buttonStyle(.glassProminent)
            .disabled(link.busy || link.songs.isEmpty)
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .padding(14)
            .glassEffect(in: .rect(cornerRadius: 18))
    }

    private func row(_ song: PCSong) -> some View {
        let have = link.saved >= 0 && song.onPhone
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title).lineLimit(1)
                Text(Credit.clean(song.artist)).font(.caption).foregroundStyle(Theme.soft).lineLimit(1)
            }
            Spacer()
            Button {
                Task { await link.get([song], player: player) }
            } label: {
                Image(systemName: have ? "checkmark.circle.fill" : "arrow.down.circle")
                    .font(.title2)
                    .frame(width: 44, height: 44)
            }
            .disabled(have || link.busy)
            .accessibilityLabel(have ? "\(song.title) is on this iPhone" : "Get \(song.title)")
        }
        .frame(minHeight: 52)
    }
}
