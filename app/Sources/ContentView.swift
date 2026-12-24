import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.scenePhase) private var scenePhase

    private let poll = Timer.publish(every: 3, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack(alignment: .top) {
            TabView {
                HomeView()
                    .tabItem { Label("来电", systemImage: "phone.arrow.down.left") }
                DevicesView()
                    .tabItem { Label("设备", systemImage: "iphone") }
                SettingsView()
                    .tabItem { Label("设置", systemImage: "gearshape") }
            }
            .tint(Color.brand)

            if let notice = store.lastNotice {
                NoticeBar(text: notice, isError: store.noticeIsError) {
                    store.lastNotice = nil
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: store.lastNotice)
        .onReceive(poll) { _ in
            Task { await store.refresh() }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                CallManager.shared.attemptPendingJumpIfNeeded()
                Task { await store.onForeground() }
            }
        }
    }
}
