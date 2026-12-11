import SwiftUI

enum RouteStyle {
    case safest, fastest, candidate, planned, detour, trail
}

struct MapRoute: Identifiable {
    let id: Int
    let points: [CGPoint]
    let style: RouteStyle
}

struct MapMarker: Identifiable {
    let id: Int
    let point: CGPoint
    let symbol: String
    let title: String
    let color: Color
}

struct MapDot {
    let point: CGPoint
    let color: Color
}

/// Everything a screen wants drawn on top of the base city.
struct MapScene {
    var viewport = CGRect(x: 0, y: 0, width: CityWorld.size, height: CityWorld.size)
    var routes: [MapRoute] = []
    var dots: [MapDot] = []
    var pins: [SafetyPin] = []
    var markers: [MapMarker] = []
    var vehicle: CGPoint?
    var vehicleHeading = 0.0
    var vehicleColor = Palette.safe
    var beacon: CGPoint?
    var beaconColor = Palette.coral
    var heatOpacity = 1.0
    var showLabels = true
    var showPlaces = true
    var routeProgress = 1.0

    /// A viewport that contains the given points with some margin.
    static func viewport(fitting points: [CGPoint], pad: Double = 0.2, minSpan: Double = 1500) -> CGRect {
        guard !points.isEmpty else { return CGRect(x: 0, y: 0, width: CityWorld.size, height: CityWorld.size) }
        let b = Geo.bounds(points)
        let w = max(minSpan, Double(b.width) * (1 + 2 * pad))
        let h = max(minSpan, Double(b.height) * (1 + 2 * pad))
        return CGRect(x: Double(b.midX) - w / 2, y: Double(b.midY) - h / 2, width: w, height: h)
    }

    static func viewport(around point: CGPoint, span: Double) -> CGRect {
        CGRect(x: Double(point.x) - span / 2, y: Double(point.y) - span / 2, width: span, height: span)
    }
}

/// World metres to view points. The viewport is always fully visible.
struct MapTransform {
    let scale: Double
    let dx: Double
    let dy: Double

    init(size: CGSize, viewport: CGRect) {
        let w = max(1, Double(viewport.width)), h = max(1, Double(viewport.height))
        scale = max(0.0001, min(Double(size.width) / w, Double(size.height) / h))
        dx = Double(size.width) / 2 - Double(viewport.midX) * scale
        dy = Double(size.height) / 2 - Double(viewport.midY) * scale
    }

    func view(_ p: CGPoint) -> CGPoint {
        CGPoint(x: Double(p.x) * scale + dx, y: Double(p.y) * scale + dy)
    }

    func world(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (Double(p.x) - dx) / scale, y: (Double(p.y) - dy) / scale)
    }

    var affine: CGAffineTransform {
        CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: dx, ty: dy)
    }
}

/// Street geometry in world coordinates, built once.
final class StreetPaths {
    let local: Path
    let arterial: Path
    let lane: Path
    let lake: Path
    let park: Path
    let metro: Path

    init(world: CityWorld) {
        var local = Path(), arterial = Path(), lane = Path()
        for e in world.edges {
            let a = world.nodes[e.a], b = world.nodes[e.b]
            switch e.kind {
            case .local:
                local.move(to: a)
                local.addLine(to: b)
            case .arterial:
                arterial.move(to: a)
                arterial.addLine(to: b)
            case .lane:
                lane.move(to: a)
                lane.addLine(to: b)
            }
        }
        self.local = local
        self.arterial = arterial
        self.lane = lane
        self.lake = Self.smooth(world.lake)
        self.park = Self.polygon(world.park)
        var metro = Path()
        metro.addLines(world.metroLine)
        self.metro = metro
    }

    static func polygon(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard points.count > 2 else { return path }
        path.addLines(points)
        path.closeSubpath()
        return path
    }

    /// Closed shape with rounded corners through the midpoints of the polygon sides.
    static func smooth(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard points.count > 2 else { return path }
        let n = points.count
        path.move(to: Geo.lerp(points[n - 1], points[0], 0.5))
        for i in 0..<n {
            path.addQuadCurve(to: Geo.lerp(points[i], points[(i + 1) % n], 0.5), control: points[i])
        }
        path.closeSubpath()
        return path
    }

    private static var cache: StreetPaths?
    private static var cachedWorld: CityWorld?

    static func shared(for world: CityWorld) -> StreetPaths {
        if let cache, cachedWorld === world { return cache }
        let fresh = StreetPaths(world: world)
        cache = fresh
        cachedWorld = world
        return fresh
    }
}

/// The offline city map. It needs no network and no map tiles.
struct CityMapView: View {
    let model: AppModel
    var scene: MapScene
    var animated = false
    var onTap: ((CGPoint) -> Void)?

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animated)) { timeline in
                let seconds = timeline.date.timeIntervalSinceReferenceDate
                MapCanvas(world: model.world, heat: model.heat, scene: scene, viewport: scene.viewport,
                          progress: scene.routeProgress,
                          phase: animated ? seconds.truncatingRemainder(dividingBy: 1.8) / 1.8 : 0.3)
            }
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture().onEnded { value in
                    let transform = MapTransform(size: geo.size, viewport: scene.viewport)
                    let p = transform.world(value.location)
                    let limit = CityWorld.size
                    onTap?(CGPoint(x: max(0, min(limit, Double(p.x))), y: max(0, min(limit, Double(p.y)))))
                },
                including: onTap == nil ? .subviews : .all
            )
        }
    }
}

struct MapCanvas: View, Animatable {
    let world: CityWorld
    let heat: CGImage?
    let scene: MapScene
    var viewport: CGRect
    var progress: Double
    let phase: Double

    typealias Pair = AnimatablePair<CGFloat, CGFloat>

    var animatableData: AnimatablePair<AnimatablePair<Pair, Pair>, Double> {
        get {
            AnimatablePair(AnimatablePair(Pair(viewport.origin.x, viewport.origin.y),
                                          Pair(viewport.size.width, viewport.size.height)), progress)
        }
        set {
            viewport = CGRect(x: newValue.first.first.first, y: newValue.first.first.second,
                              width: newValue.first.second.first, height: newValue.first.second.second)
            progress = newValue.second
        }
    }

    var body: some View {
        Canvas { context, size in
            draw(&context, size)
        }
    }

    private func draw(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let t = MapTransform(size: size, viewport: viewport)
        let s = t.scale
        let paths = StreetPaths.shared(for: world)
        let affine = t.affine

        // Ground.
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.031, green: 0.024, blue: 0.075)))
        let origin = t.view(.zero)
        let city = CGRect(x: origin.x, y: origin.y, width: CityWorld.size * s, height: CityWorld.size * s)
        ctx.fill(Path(city), with: .color(Color(red: 0.055, green: 0.043, blue: 0.118)))

        // Risk heat from the K-Means model.
        if let heat, scene.heatOpacity > 0.01 {
            ctx.opacity = scene.heatOpacity
            ctx.draw(Image(decorative: heat, scale: 1), in: city)
            ctx.opacity = 1
        }

        // Water and green.
        ctx.fill(paths.lake.applying(affine), with: .color(Color(red: 0.086, green: 0.118, blue: 0.310)))
        ctx.stroke(paths.lake.applying(affine), with: .color(Color(red: 0.27, green: 0.33, blue: 0.66).opacity(0.7)),
                   lineWidth: 1)
        ctx.fill(paths.park.applying(affine), with: .color(Color(red: 0.063, green: 0.200, blue: 0.180)))

        // Streets.
        let localWidth = max(0.7, min(3.6, 13 * s))
        let arterialWidth = max(1.6, min(8, 30 * s))
        ctx.stroke(paths.local.applying(affine), with: .color(Color(red: 0.180, green: 0.155, blue: 0.310)),
                   style: StrokeStyle(lineWidth: localWidth, lineCap: .round))
        ctx.stroke(paths.lane.applying(affine), with: .color(Color(red: 0.47, green: 0.36, blue: 0.27)),
                   style: StrokeStyle(lineWidth: max(0.9, min(3, 11 * s)), lineCap: .butt,
                                      dash: [max(2, 40 * s), max(2, 30 * s)]))
        ctx.stroke(paths.arterial.applying(affine), with: .color(Color(red: 0.290, green: 0.250, blue: 0.470)),
                   style: StrokeStyle(lineWidth: arterialWidth, lineCap: .round))
        ctx.stroke(paths.arterial.applying(affine), with: .color(Color(red: 0.46, green: 0.42, blue: 0.68).opacity(0.55)),
                   style: StrokeStyle(lineWidth: max(0.5, arterialWidth * 0.22), lineCap: .round))
        ctx.stroke(paths.metro.applying(affine), with: .color(Color.white.opacity(0.28)),
                   style: StrokeStyle(lineWidth: max(1, min(3, 12 * s)), lineCap: .round,
                                      dash: [max(3, 70 * s), max(3, 45 * s)]))

        if scene.showLabels {
            for label in world.districts {
                ctx.draw(Text(label.name).font(.system(size: max(8, min(13, 150 * s)), weight: .heavy))
                    .tracking(2).foregroundColor(.white.opacity(0.13)), at: t.view(label.point))
            }
            if s > 0.085 {
                ctx.draw(Text("LAKE").font(.system(size: 9, weight: .bold)).tracking(1.5)
                    .foregroundColor(Color(red: 0.56, green: 0.62, blue: 0.92).opacity(0.7)),
                         at: t.view(CityWorld.gridPoint(18.4, 16.6)))
            }
        }

        drawRoutes(&ctx, t)

        for dot in scene.dots {
            let p = t.view(dot.point)
            let r = max(1.6, min(3.4, 20 * s))
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(dot.color))
        }

        drawPins(&ctx, t)
        drawPlaces(&ctx, t)

        if let beacon = scene.beacon {
            let p = t.view(beacon)
            for k in 0..<2 {
                let f = (phase + Double(k) * 0.5).truncatingRemainder(dividingBy: 1)
                let r = 8 + 30 * f
                ctx.stroke(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                           with: .color(scene.beaconColor.opacity(0.75 * (1 - f))), lineWidth: 2)
            }
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)), with: .color(scene.beaconColor))
            ctx.stroke(Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)), with: .color(.white), lineWidth: 1.5)
        }

        if let vehicle = scene.vehicle {
            let p = t.view(vehicle)
            let r = 10 + 22 * phase
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                     with: .color(scene.vehicleColor.opacity(0.30 * (1 - phase))))
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 10, y: p.y - 10, width: 20, height: 20)), with: .color(.white))
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 7.5, y: p.y - 7.5, width: 15, height: 15)), with: .color(scene.vehicleColor))
            var arrow = Path()
            let h = scene.vehicleHeading
            func polar(_ angle: Double, _ radius: Double) -> CGPoint {
                CGPoint(x: Double(p.x) + cos(angle) * radius, y: Double(p.y) + sin(angle) * radius)
            }
            arrow.move(to: polar(h, 5.2))
            arrow.addLine(to: polar(h + 2.5, 4.4))
            arrow.addLine(to: polar(h + .pi, 1.6))
            arrow.addLine(to: polar(h - 2.5, 4.4))
            arrow.closeSubpath()
            ctx.fill(arrow, with: .color(Palette.ink))
        }
    }

    private func trimmed(_ points: [CGPoint], to fraction: Double) -> [CGPoint] {
        guard fraction < 0.999, points.count > 1 else { return points }
        let target = Geo.length(points) * max(0, fraction)
        var out = [points[0]]
        var run = 0.0
        for i in 1..<points.count {
            let d = Geo.dist(points[i - 1], points[i])
            if run + d >= target {
                out.append(Geo.lerp(points[i - 1], points[i], d > 0 ? (target - run) / d : 0))
                return out
            }
            run += d
            out.append(points[i])
        }
        return out
    }

    private func drawRoutes(_ ctx: inout GraphicsContext, _ t: MapTransform) {
        let order: [RouteStyle] = [.candidate, .planned, .fastest, .safest, .detour, .trail]
        for style in order {
            for route in scene.routes where route.style == style && route.points.count > 1 {
                let animatedStyle = style == .safest || style == .fastest
                let pts = (animatedStyle ? trimmed(route.points, to: progress) : route.points).map { t.view($0) }
                guard pts.count > 1 else { continue }
                var path = Path()
                path.addLines(pts)
                let round = StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round)
                switch style {
                case .candidate:
                    ctx.stroke(path, with: .color(.white.opacity(0.42)),
                               style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [5, 5]))
                case .planned:
                    ctx.stroke(path, with: .color(Palette.safe.opacity(0.38)),
                               style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: [2, 6]))
                case .fastest:
                    var glow = round
                    glow.lineWidth = 10
                    ctx.stroke(path, with: .color(Palette.blue.opacity(0.20)), style: glow)
                    var line = round
                    line.lineWidth = 4
                    ctx.stroke(path, with: .color(Palette.blue), style: line)
                case .safest:
                    var glow = round
                    glow.lineWidth = 15
                    ctx.stroke(path, with: .color(Palette.safe.opacity(0.16)), style: glow)
                    glow.lineWidth = 9
                    ctx.stroke(path, with: .color(Palette.safe.opacity(0.28)), style: glow)
                    var line = round
                    line.lineWidth = 4.5
                    ctx.stroke(path, with: .linearGradient(Gradient(colors: [Palette.safe, Palette.safeLight]),
                                                           startPoint: pts[0], endPoint: pts[pts.count - 1]), style: line)
                case .detour:
                    var glow = round
                    glow.lineWidth = 10
                    ctx.stroke(path, with: .color(Palette.coral.opacity(0.22)), style: glow)
                    ctx.stroke(path, with: .color(Palette.coral),
                               style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round, dash: [7, 6]))
                case .trail:
                    var line = round
                    line.lineWidth = 2.5
                    ctx.stroke(path, with: .color(.white.opacity(0.85)), style: line)
                }
            }
        }
    }

    private func drawPins(_ ctx: inout GraphicsContext, _ t: MapTransform) {
        let r = max(2.6, min(6, 55 * t.scale))
        for pin in scene.pins {
            let p = t.view(pin.position)
            let color = Palette.pin(pin.type)
            let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
            switch pin.status {
            case .baseline:
                ctx.fill(Path(ellipseIn: rect), with: .color(color.opacity(0.85)))
                ctx.stroke(Path(ellipseIn: rect), with: .color(Palette.ink.opacity(0.8)), lineWidth: 0.8)
            case .pending:
                let grow = r + 3 + 9 * phase
                ctx.stroke(Path(ellipseIn: CGRect(x: p.x - grow, y: p.y - grow, width: grow * 2, height: grow * 2)),
                           with: .color(color.opacity(0.8 * (1 - phase))), lineWidth: 1.5)
                ctx.fill(Path(ellipseIn: rect.insetBy(dx: -1.5, dy: -1.5)), with: .color(Palette.ink))
                ctx.stroke(Path(ellipseIn: rect.insetBy(dx: -1.5, dy: -1.5)), with: .color(color), lineWidth: 2)
            case .applied:
                ctx.fill(Path(ellipseIn: rect.insetBy(dx: -1.5, dy: -1.5)), with: .color(color))
                ctx.stroke(Path(ellipseIn: rect.insetBy(dx: -1.5, dy: -1.5)), with: .color(.white), lineWidth: 1.4)
            }
            if pin.isMine {
                ctx.stroke(Path(ellipseIn: rect.insetBy(dx: -4.5, dy: -4.5)), with: .color(.white.opacity(0.9)), lineWidth: 1.2)
            }
        }
    }

    private func drawPlaces(_ ctx: inout GraphicsContext, _ t: MapTransform) {
        let marked = Set(scene.markers.map(\.id))
        if scene.showPlaces {
            for place in world.places where !marked.contains(place.id) {
                let p = t.view(world.nodes[place.node])
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3.4, y: p.y - 3.4, width: 6.8, height: 6.8)), with: .color(.white.opacity(0.85)))
                ctx.stroke(Path(ellipseIn: CGRect(x: p.x - 3.4, y: p.y - 3.4, width: 6.8, height: 6.8)), with: .color(Palette.ink), lineWidth: 1)
                if scene.showLabels, t.scale > 0.05 {
                    let left = Double(world.nodes[place.node].x) > CityWorld.size * 0.76
                    ctx.draw(Text(place.name).font(.system(size: 9, weight: .semibold)).foregroundColor(.white.opacity(0.72)),
                             at: CGPoint(x: p.x + (left ? -7 : 7), y: p.y), anchor: left ? .trailing : .leading)
                }
            }
        }
        for marker in scene.markers {
            let p = t.view(marker.point)
            let badge = CGRect(x: p.x - 13, y: p.y - 13, width: 26, height: 26)
            ctx.fill(Path(ellipseIn: badge.insetBy(dx: -4, dy: -4)), with: .color(marker.color.opacity(0.25)))
            ctx.fill(Path(ellipseIn: badge), with: .color(Palette.ink))
            ctx.stroke(Path(ellipseIn: badge), with: .color(marker.color), lineWidth: 2)
            ctx.draw(Text(Image(systemName: marker.symbol)).font(.system(size: 11, weight: .bold)).foregroundColor(marker.color), at: p)
            if !marker.title.isEmpty {
                let text = ctx.resolve(Text(marker.title).font(.system(size: 10.5, weight: .bold)).foregroundColor(.white))
                let measured = text.measure(in: CGSize(width: 220, height: 40))
                let plate = CGRect(x: p.x - measured.width / 2 - 7, y: p.y + 17, width: measured.width + 14, height: measured.height + 6)
                ctx.fill(Path(roundedRect: plate, cornerRadius: 7), with: .color(Palette.ink.opacity(0.86)))
                ctx.stroke(Path(roundedRect: plate, cornerRadius: 7), with: .color(marker.color.opacity(0.6)), lineWidth: 1)
                ctx.draw(text, at: CGPoint(x: plate.midX, y: plate.midY))
            }
        }
    }
}
