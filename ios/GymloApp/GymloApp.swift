import SwiftUI

@main
struct GymloApp: App {
    @Environment(\.scenePhase) private var scenePhase

    @State private var settingsStore = SettingsStore()
    @State private var appState = AppState()
    @State private var restTimer = RestTimerManager()
    @State private var cardioTimer = CardioTimerManager()

    var body: some Scene {
        WindowGroup {
            GymloThemeHostView(
                settingsStore: settingsStore,
                appState: appState,
                restTimer: restTimer,
                cardioTimer: cardioTimer
            )
            .task {
                await appState.bootstrap()
                await cardioTimer.hydrateFromServer()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    restTimer.syncWithWallClock()
                    cardioTimer.syncWithWallClock()
                    Task {
                        await restTimer.refreshNotificationPermission()
                    }
                }
            }
            .onOpenURL { url in
                appState.handleDeepLink(url)
            }
        }
    }
}

private struct GymloThemeHostView: View {
    @Environment(\.colorScheme) private var systemColorScheme

    let settingsStore: SettingsStore
    let appState: AppState
    let restTimer: RestTimerManager
    let cardioTimer: CardioTimerManager

    var body: some View {
        let palette = ThemePalette.resolve(
            theme: settingsStore.settings.theme,
            systemColorScheme: systemColorScheme
        )

        RootTabView()
            .environment(\.palette, palette)
            .environment(settingsStore)
            .environment(appState)
            .environment(restTimer)
            .environment(cardioTimer)
            .preferredColorScheme(settingsStore.settings.theme.preferredColorScheme)
            .tint(palette.accent)
    }
}
