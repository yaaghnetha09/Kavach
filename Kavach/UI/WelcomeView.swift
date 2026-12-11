import SwiftUI

/// Sign in screen.
struct WelcomeView: View {
    let model: AppModel
    @State private var appeared = false

    var body: some View {
        ZStack {
            CityMapView(model: model, scene: backdrop)
                .opacity(0.55)
                .mask(
                    LinearGradient(stops: [.init(color: .white, location: 0),
                                           .init(color: .white.opacity(0.75), location: 0.32),
                                           .init(color: .clear, location: 0.62)],
                                   startPoint: .top, endPoint: .bottom)
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 20)

                LogoMark(size: 72)
                    .scaleEffect(appeared ? 1 : 0.7)
                    .opacity(appeared ? 1 : 0)
                Text("Kavach")
                    .font(.display(46))
                    .foregroundStyle(Palette.text)
                    .padding(.top, 22)
                RoundedRectangle(cornerRadius: 2)
                    .fill(Palette.accent)
                    .frame(width: 56, height: 5)
                    .padding(.top, 6)
                Text("Your safety companion for late night commutes")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Palette.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
                Text("Safer routes. Smarter alerts. More confident journeys.")
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .italic()
                    .foregroundStyle(Palette.accentSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)

                VStack(alignment: .leading, spacing: 12) {
                    feature("point.topleft.down.to.point.bottomright.curvepath.fill", Palette.accent,
                            "Routes that avoid dark and deserted streets")
                    feature("waveform", Palette.blue, "Hands free SOS by voice, shake or a missed check in")
                    feature("mappin.and.ellipse", Palette.amber, "Community reports that keep the risk map current")
                }
                .padding(.top, 26)

                Spacer(minLength: 24)

                Button {
                    model.signIn()
                } label: {
                    HStack(spacing: 10) {
                        if model.isSigningIn {
                            ProgressView().tint(Palette.ink)
                            Text("Signing in")
                        } else {
                            Image(systemName: "g.circle.fill").font(.system(size: 19))
                            Text("Continue with Google")
                        }
                    }
                }
                .buttonStyle(PrimaryButtonStyle(colors: [.white, Color(white: 0.9)], foreground: Palette.ink))
                .disabled(model.isSigningIn)

                Button {
                    model.signIn()
                } label: {
                    Label("Sign in with phone number", systemImage: "phone.fill")
                }
                .buttonStyle(SoftButtonStyle())
                .disabled(model.isSigningIn)
                .padding(.top, 10)

                HStack(spacing: 6) {
                    Image(systemName: "lock.fill").font(.system(size: 10))
                    Text("Your location is shared only when you raise an alert")
                        .font(.system(size: 11))
                }
                .foregroundStyle(Palette.dim)
                .frame(maxWidth: .infinity)
                .padding(.top, 14)
            }
            .padding(.horizontal, 26)
            .padding(.top, 18)
            .padding(.bottom, 20)
        }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.7)) { appeared = true }
        }
    }

    private var backdrop: MapScene {
        var scene = MapScene()
        scene.viewport = CGRect(x: 420, y: 0, width: 2760, height: 6000)
        scene.showLabels = false
        scene.showPlaces = false
        return scene
    }

    private func feature(_ symbol: String, _ color: Color, _ text: String) -> some View {
        HStack(spacing: 12) {
            IconBadge(symbol: symbol, color: color, size: 34)
            Text(text)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Palette.text.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
