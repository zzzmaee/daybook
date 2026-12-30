import SwiftUI

@main
struct DaybookApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var speaker = Speaker()
    @StateObject private var player = AudioPlayer()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView(player: player)
                .environmentObject(store)
                .environmentObject(speaker)
                .environmentObject(player)
                .tint(Theme.accent)
                .onAppear {
                    player.onTick = { s in store.update { $0.addTime(s, .input, at: Date()) } }
                    player.onFinish = { t in store.update { $0.state.heard.insert(t.id) } }
                }
        }
        .onChange(of: phase) { _, new in
            if new != .active { store.save() }
        }
    }
}

enum AppTab: Hashable { case today, words, read, listen, practice }

struct RootView: View {
    let player: AudioPlayer
    @EnvironmentObject private var store: AppStore
    @State private var tab = AppTab.today
    @State private var hasTrack = false
    @State private var showPlayer = false
    @Namespace private var glass

    var body: some View {
        TabView(selection: $tab) {
            Tab("Сегодня", systemImage: "sun.max", value: AppTab.today) { NavigationStack { TodayView(tab: $tab) } }
            Tab("Слова", systemImage: "rectangle.on.rectangle", value: AppTab.words) { NavigationStack { WordsView() } }
            Tab("Чтение", systemImage: "book", value: AppTab.read) { NavigationStack { StoriesView() } }
            Tab("Аудио", systemImage: "headphones", value: AppTab.listen) { NavigationStack { ListenView() } }
            Tab("Практика", systemImage: "mic", value: AppTab.practice) { NavigationStack { PracticeView() } }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory(isEnabled: hasTrack) {
            PlayerAccessory { showPlayer = true }
                .matchedTransitionSource(id: "player", in: glass)
        }
        .sheet(isPresented: $showPlayer) {
            PlayerSheet()
                .presentationDetents([.medium])
                .navigationTransition(.zoom(sourceID: "player", in: glass))
        }
        // Отдельный признак, чтобы секундомер плеера не перерисовывал все вкладки.
        .onReceive(player.$track) { t in
            hasTrack = t != nil
            if t == nil { showPlayer = false }
        }
        .alert("Прогресс не прочитан", isPresented: Binding(get: { store.loadProblem != nil }, set: { if !$0 { store.loadProblem = nil } })) {
            Button("Понятно", role: .cancel) {}
        } message: { Text(store.loadProblem ?? "") }
    }
}
