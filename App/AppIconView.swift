import SwiftUI
import UIKit

struct AppIconView: View {
    private struct Choice: Identifiable {
        let id: String
        let title: String
        let note: String
        var iconName: String? { id == "AppIcon" ? nil : id }
    }

    private let choices = [
        Choice(id: "AppIcon", title: "Automatic", note: "Bright, plum when dark"),
        Choice(id: "IconBright", title: "Bright", note: "Stays bright"),
        Choice(id: "IconTeal", title: "Teal", note: "Stays teal"),
        Choice(id: "IconPlum", title: "Plum", note: "Stays plum"),
        Choice(id: "IconMono", title: "Mono", note: "Black and white"),
    ]

    @State private var current = UIApplication.shared.alternateIconName
    @State private var problem = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    ForEach(choices) { choice in
                        tile(choice)
                    }
                }
                Text("Change between Default, Dark, Clear and Tinted in iOS: touch and hold the Home Screen, tap Edit, then Customize.")
                    .font(.footnote)
                    .foregroundStyle(Theme.soft)
                    .multilineTextAlignment(.center)
                if !problem.isEmpty {
                    Text(problem).font(.footnote).foregroundStyle(.orange)
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .background { MusicBoxBackground() }
        .navigationTitle("App icon")
    }

    private func tile(_ choice: Choice) -> some View {
        let picked = current == choice.iconName
        return Button {
            select(choice)
        } label: {
            VStack(spacing: 8) {
                Image("Preview" + choice.id)
                    .resizable()
                    .frame(width: 72, height: 72)
                    .clipShape(.rect(cornerRadius: 16))
                Text(choice.title).font(.headline).foregroundStyle(.white)
                Text(choice.note).font(.caption).foregroundStyle(Theme.soft)
                Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(picked ? Theme.accent : Theme.soft)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .contentShape(.rect)
            .glassEffect(in: .rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    private func select(_ choice: Choice) {
        guard current != choice.iconName else { return }
        Task {
            do {
                try await UIApplication.shared.setAlternateIconName(choice.iconName)
                current = choice.iconName
                problem = ""
            } catch {
                problem = "Couldn't change the icon: \(error.localizedDescription)"
            }
        }
    }
}
