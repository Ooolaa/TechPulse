import SwiftUI
import SwiftData

struct RootTabView: View {
    @AppStorage("hasOnboarded") private var hasOnboarded = false
    @Query(filter: #Predicate<Article> { !$0.isRead }) private var unreadArticles: [Article]
    /// Widget deep links land here; matches the `techpulse://` host.
    @State private var selectedTab = "feed"
    /// A Pack file the system handed over, waiting for the Pack screen to open
    /// and read it. Held rather than installed here — see `onOpenURL`.
    @State private var packToInstall: URL?

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Feed", systemImage: "list.bullet", value: "feed") {
                FeedView()
            }
            .badge(unreadArticles.isEmpty ? 0 : unreadArticles.count)
            Tab("Knowledge", systemImage: "point.3.connected.trianglepath.dotted", value: "knowledge") {
                KnowledgeMapView()
            }
            Tab("Progress", systemImage: "chart.bar.fill", value: "progress") {
                ProgressTabView()
            }
            Tab("Settings", systemImage: "gearshape", value: "settings") {
                // The file is held, not handed over, while onboarding covers the
                // window. Pushing the Pack screen behind a `fullScreenCover`
                // installs the Pack and then loses everything the reader was
                // meant to see: the Source offer is presented from a covered
                // controller and dropped, and SwiftUI does not retry it once the
                // cover goes — so the Pack's Sources would never be offered at
                // all (ADR-0011), and a malformed file would report nothing.
                // Restoring the real binding when onboarding ends pushes then.
                SettingsView(packToInstall: hasOnboarded ? $packToInstall : .constant(nil))
            }
            Tab("Ask", systemImage: "text.magnifyingglass", value: "ask", role: .search) {
                AskView()
            }
        }
        .tint(Theme.stateLearning)
        .onOpenURL { url in
            switch AppLink.route(for: url) {
            case .tab(let host):
                selectedTab = host
            case .installPack(let file):
                // Handed to the Pack screen rather than installed here. That
                // screen is what offers a Pack's suggested Sources, and a Source
                // is offered, never subscribed on the reader's behalf
                // (ADR-0011) — installing from here would skip the offer
                // entirely, along with the rejection alert and the widget
                // refresh that hang off the same path.
                selectedTab = "settings"
                packToInstall = file
            case nil:
                break
            }
        }
        .fullScreenCover(isPresented: .constant(!hasOnboarded)) {
            OnboardingView()
        }
    }
}

#Preview {
    RootTabView()
        .modelContainer(PreviewData.container)
}
