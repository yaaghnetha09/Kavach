import SwiftUI

/// Root of the app: screens, the tab bar and the full screen safety overlays.
struct RootView: View {
    @State private var model = AppModel()

    var body: some View {
        @Bindable var bound = model
        ZStack {
            AppBackground()
            if model.isSignedIn {
                mainContent
                    .transition(.opacity)
            } else {
                WelcomeView(model: model)
                    .transition(.opacity)
            }
            overlays
        }
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.35), value: model.isSignedIn)
        .sheet(item: $bound.page) { page in
            switch page {
            case .profile: ProfileView(model: model)
            case .report: ReportSheet(model: model)
            }
        }
        .background(ShakeDetector { model.simulateShake(source: "Device shake") })
        .task {
            var last = Date()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 33_000_000)
                let now = Date()
                model.tick(now.timeIntervalSince(last))
                last = now
            }
        }
    }

    // MARK: Tabs

    private var mainContent: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch model.tab {
                case .home: HomeView(model: model)
                case .route:
                    if model.commute != nil { LiveCommuteView(model: model) } else { RouteView(model: model) }
                case .shield: ShieldView(model: model)
                case .community: CommunityView(model: model)
                case .assist: AssistantView(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
            tabBar
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                let selected = model.tab == tab
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { model.tab = tab }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 18, weight: .semibold))
                            .frame(height: 22)
                        Text(tab.title)
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(selected ? Palette.accent : Palette.dim)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(selected ? Palette.accent.opacity(0.14) : .clear,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if tab == .route, model.commute != nil {
                            Circle().fill(Palette.coral).frame(width: 8, height: 8).offset(x: -14, y: 6)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(Palette.ink.opacity(0.94), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Palette.line, lineWidth: 1))
        .padding(.horizontal, 14)
        .padding(.bottom, 4)
    }

    // MARK: Overlays

    @ViewBuilder
    private var overlays: some View {
        if model.isSignedIn {
            if let call = model.fakeCall {
                FakeCallOverlay(model: model, call: call)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(3)
            }
            if let prompt = model.checkIn {
                CheckInOverlay(model: model, prompt: prompt)
                    .transition(.opacity)
                    .zIndex(4)
            }
            if let alert = model.sos {
                SOSOverlay(model: model, alert: alert)
                    .transition(.opacity)
                    .zIndex(5)
            }
            if let toast = model.toast {
                VStack {
                    HStack(spacing: 8) {
                        Image(systemName: toast.symbol).foregroundStyle(Palette.accent)
                        Text(toast.text)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.text)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Palette.cardHi, in: Capsule())
                    .overlay(Capsule().strokeBorder(Palette.accent.opacity(0.4), lineWidth: 1))
                    .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
                    .padding(.top, 8)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(6)
                .allowsHitTesting(false)
            }
        }
    }
}
