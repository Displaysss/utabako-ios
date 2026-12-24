import SwiftUI

struct HomeView: View {
    var body: some View {
        VStack(spacing: 12) {
            Text("Utabako 歌箱")
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
            Text("Build U0.1 works")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.03, green: 0.08, blue: 0.11))
        .preferredColorScheme(.dark)
    }
}
