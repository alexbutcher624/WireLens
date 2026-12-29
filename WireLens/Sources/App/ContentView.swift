import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var biometricAuth: BiometricAuth
    @EnvironmentObject var breakpointCoordinator: BreakpointCoordinator
    @Environment(\.horizontalSizeClass) var sizeClass

    var body: some View {
        ZStack {
            Group {
                if sizeClass == .regular {
                    iPadLayout
                } else {
                    iPhoneLayout
                }
            }

            if biometricAuth.isLocked {
                LockScreenView()
                    .transition(.opacity)
                    .zIndex(50)
            }

            if let toast = appState.toastMessage {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(WLTheme.accent)
                        Text(toast)
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(WLTheme.textPrimary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(WLTheme.border, lineWidth: 1))
                    .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
                    .padding(.bottom, 86)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: appState.toastMessage)
                .allowsHitTesting(false)
                .zIndex(40)
            }
        }
        .sheet(item: activeBreakpointBinding) { bp in
            BreakpointEditorSheet(breakpoint: bp)
                .environmentObject(breakpointCoordinator)
        }
    }

    private var activeBreakpointBinding: Binding<PendingBreakpoint?> {
        Binding(
            get: { breakpointCoordinator.activeBreakpoint },
            set: { _ in }
        )
    }

    private var iPhoneLayout: some View {
        TabView(selection: $appState.selectedTab) {
            TrafficView()
                .tabItem { Label(MainTab.traffic.rawValue, systemImage: MainTab.traffic.icon) }
                .tag(MainTab.traffic)

            RulesHubView()
                .tabItem { Label(MainTab.rules.rawValue, systemImage: MainTab.rules.icon) }
                .tag(MainTab.rules)

            APIClientView()
                .tabItem { Label(MainTab.client.rawValue, systemImage: MainTab.client.icon) }
                .tag(MainTab.client)

            ToolsHubView()
                .tabItem { Label(MainTab.tools.rawValue, systemImage: MainTab.tools.icon) }
                .tag(MainTab.tools)

            SettingsView()
                .tabItem { Label(MainTab.settings.rawValue, systemImage: MainTab.settings.icon) }
                .tag(MainTab.settings)
        }
        .tint(WLTheme.accent)
    }

    private var iPadLayout: some View {
        NavigationSplitView {
            List(MainTab.allCases, selection: Binding(
                get: { appState.selectedTab },
                set: { if let t = $0 { appState.selectedTab = t } }
            )) { tab in
                Label(tab.rawValue, systemImage: tab.icon)
                    .tag(tab)
            }
            .navigationTitle("WireLens")
            .listStyle(.sidebar)
        } detail: {
            switch appState.selectedTab {
            case .traffic: TrafficView()
            case .rules: RulesHubView()
            case .client: APIClientView()
            case .tools: ToolsHubView()
            case .settings: SettingsView()
            }
        }
        .tint(WLTheme.accent)
    }
}
