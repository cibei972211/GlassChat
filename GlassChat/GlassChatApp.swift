import SwiftUI

@main
@MainActor
struct GlassChatApp: App {
    @StateObject private var store = ChatStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.scenePhase) var scenePhase

    var body: some View {
        ZStack {
            GlobalBackgroundView()
            ConversationListView()
        }
        .preferredColorScheme(store.settings.darkMode ? .dark : .light)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.onAppActive()
            }
        }
    }
}
