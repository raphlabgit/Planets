//
//  LiveSpace.swift
//  PlanetsWidget
//
//  L'animation de contemplation dans le widget. Un widget ne peut pas s'animer en continu :
//  le système n'affiche que des images successives (les entrées de la chronologie). On fait donc
//  tourner la vraie simulation de l'app (Simulation.swift, partagé avec l'app) et on en garde une
//  image toutes les 2 secondes de simulation. Le widget passe à l'image suivante chaque minute,
//  et les planètes glissent pendant 2 secondes vers leur nouvelle position.
//
//  Sur iPhone et iPad, entre deux images, une rotation continue (ClockHandRotationKit, la
//  rotation des aiguilles de l'horloge d'Apple) fait tourner les trous noirs et la surface des
//  soleils, et les petites planètes proches d'un soleil tournent autour de lui. Sur Mac, la
//  bibliothèque n'existe pas : le widget garde seulement les images successives.
//

import SwiftUI
import WidgetKit
#if canImport(ClockHandRotationKit)
import ClockHandRotationKit
#endif

// MARK: - Images de la simulation

struct FramePlanet: Identifiable {
    /// Identifiant de la planète, plus un numéro qui change quand elle traverse un bord :
    /// elle réapparaît de l'autre côté au lieu de glisser à travers tout le widget.
    let id: String
    let x, y, radius: Double
    let hue, saturation: Double
    let sunness: Double
    /// Petite planète en orbite autour d'un soleil (rotation continue sur iPhone et iPad).
    var orbit: FrameOrbit?
}

struct FrameOrbit {
    /// Centre (le soleil) et rayon de l'orbite.
    let cx, cy, radius: Double
    /// Angle de la planète sur l'orbite au moment de l'image (radians, à l'écran).
    let angle: Double
    /// Durée d'un tour, en secondes.
    let period: Double
    /// Sens de rotation à l'écran (celui dans lequel la planète tournait autour du soleil).
    let clockwise: Bool
}

struct FrameHole: Identifiable {
    let id: Int
    let x, y: Double
    let diameter, horizon: Double
    let opacity, rotation: Double
}

struct FrameShip {
    let x, y, width: Double
    let tilt, scale, opacity: Double
}

struct SpaceFrame {
    var planets: [FramePlanet] = []
    var holes: [FrameHole] = []
    var ship: FrameShip?
}

// MARK: - Enregistrement

enum ContemplationRecorder {
    /// Secondes de simulation entre deux images (durée du glissement des planètes).
    static let secondsPerFrame = 2.0

    /// Réglages propres au widget (ses UserDefaults sont séparés de ceux de l'app) :
    /// contemplation, moins de planètes et plus grosses pour la petite taille du widget.
    private static func configure() {
        let store = UserDefaults.standard
        SimulationSettings.registerDefaults(in: store)
        store.set(false, forKey: PrefKey.gameMode)
        store.set(false, forKey: PrefKey.showVectors)
        store.set(true, forKey: PrefKey.colorBySize)
        store.set(40, forKey: PrefKey.planetCount)
        store.set(5.0, forKey: PrefKey.minSize)
        store.set(16.0, forKey: PrefKey.maxSize)
        store.set(120.0, forKey: PrefKey.criticalSize)
        store.set(20.0, forKey: PrefKey.blackHoleInterval)
    }

    /// Fait tourner la contemplation dans une zone de la taille du widget et renvoie `count` images.
    static func record(size: CGSize, count: Int, warmup: Double = 4) -> [SpaceFrame] {
        guard size.width > 1, size.height > 1, count > 0 else { return [] }
        configure()
        let simulation = Simulation()
        var date = Date(timeIntervalSinceReferenceDate: 0)
        simulation.update(date: date, size: size)   // création des planètes

        func advance(_ seconds: Double) {
            var left = seconds
            while left > 1e-6 {
                let h = min(0.05, left)
                date = date.addingTimeInterval(h)
                simulation.update(date: date, size: size)
                left -= h
            }
        }

        advance(warmup)
        var generations: [Int: Int] = [:]
        var lastPositions: [Int: Vec2] = [:]
        let jump = Double(min(size.width, size.height)) / 3
        var frames: [SpaceFrame] = []
        for index in 0..<count {
            if index > 0 { advance(secondsPerFrame) }
            for planet in simulation.planets {
                if let last = lastPositions[planet.id], (planet.position - last).length > jump {
                    generations[planet.id, default: 0] += 1
                }
                lastPositions[planet.id] = planet.position
            }
            frames.append(capture(simulation, generations: generations))
        }
        return frames
    }

    private static func capture(_ simulation: Simulation, generations: [Int: Int]) -> SpaceFrame {
        let settings = simulation.settings
        let time = simulation.time
        var frame = SpaceFrame()

        frame.planets = simulation.planets.map { planet in
            let (hue, saturation) = settings.colorBySize
                ? SpaceView.tint(size: planet.size, critical: settings.criticalSize)
                : (hue: 0.0, saturation: 0.0)
            return FramePlanet(
                id: "\(planet.id)-\(generations[planet.id] ?? 0)",
                x: planet.position.x, y: planet.position.y, radius: planet.radius,
                hue: hue, saturation: saturation,
                sunness: SpaceView.sunness(size: planet.size, critical: settings.criticalSize)
            )
        }

        frame.planets = attachOrbits(frame.planets, planets: simulation.planets)

        frame.holes = simulation.blackHoles.map { hole in
            let scale = hole.scale(at: time)
            return FrameHole(
                id: hole.id, x: hole.position.x, y: hole.position.y,
                diameter: hole.size * 3.3 * scale, horizon: hole.size * scale,
                opacity: hole.opacity(at: time), rotation: hole.rotation(at: time)
            )
        }

        if let ship = simulation.ship {
            var tilt = max(-0.3, min(0.3, ship.velocity.x / Ship.maxSpeed))
            var scale = 1.0
            if let fall = ship.fallProgress(at: time) {
                tilt += 4 * .pi * fall
                scale = 1 - 0.85 * fall
            }
            frame.ship = FrameShip(x: ship.position.x, y: ship.position.y, width: ship.width,
                                   tilt: tilt, scale: scale, opacity: ship.opacity(at: time))
        }
        return frame
    }

    /// Les petites planètes proches d'un soleil deviennent ses satellites : sur iPhone et iPad,
    /// elles tournent autour de lui en continu, plus lentement quand elles sont loin (Kepler).
    private static func attachOrbits(_ frames: [FramePlanet], planets: [Planet]) -> [FramePlanet] {
        let suns = zip(frames, planets).filter { $0.0.sunness > 0.2 }.map(\.1)
        guard !suns.isEmpty else { return frames }
        return zip(frames, planets).map { frame, planet in
            guard frame.sunness == 0 else { return frame }
            var best: (sun: Planet, distance: Double)?
            for sun in suns where planet.size < sun.size * 0.4 {
                let d = (planet.position - sun.position).length
                if d < sun.radius * 7, d > sun.radius * 1.2, d < (best?.distance ?? .infinity) {
                    best = (sun, d)
                }
            }
            guard let best else { return frame }
            let sun = best.sun, d = best.distance
            let rel = planet.position - sun.position
            let relVelocity = planet.velocity - sun.velocity
            // À l'écran (y vers le bas), un produit vectoriel positif tourne dans le sens horaire.
            let cross = rel.x * relVelocity.y - rel.y * relVelocity.x
            var result = frame
            result.orbit = FrameOrbit(
                cx: sun.position.x, cy: sun.position.y, radius: d,
                angle: atan2(rel.y, rel.x),
                period: min(30, max(4, 6 * pow(d / (sun.radius * 3), 1.5))),
                clockwise: cross >= 0
            )
            return result
        }
    }
}

// MARK: - Rotation continue

enum ContinuousRotation {
    /// Vrai si la rotation continue est disponible (iPhone, iPad).
    static var isAvailable: Bool {
        #if canImport(ClockHandRotationKit)
        true
        #else
        false
        #endif
    }

    /// Angle (radians, sens horaire) de la rotation continue à l'instant `date`, en supposant
    /// qu'elle part de 0 à minuit, comme les aiguilles de l'horloge. Une erreur ici ne décale
    /// que le point de départ sur l'orbite.
    static func angle(at date: Date, period: Double) -> Double {
        guard isAvailable, period > 0 else { return 0 }
        let midnight = Calendar.current.startOfDay(for: date)
        let t = date.timeIntervalSince(midnight)
        return 2 * .pi * (t.truncatingRemainder(dividingBy: period) / period)
    }
}

extension View {
    /// Fait tourner la vue en continu (un tour en `period` secondes) sur iPhone et iPad ;
    /// ailleurs, elle reste tournée de `fallback` radians.
    @ViewBuilder
    func spinning(period: Double, clockwise: Bool = true, fallback: Double = 0) -> some View {
        #if canImport(ClockHandRotationKit)
        self
            .clockHandRotationEffect(period: .custom(period))
            .scaleEffect(x: clockwise ? 1 : -1, y: 1)
        #else
        self.rotationEffect(.radians(fallback))
        #endif
    }
}

// MARK: - Affichage

/// Une image de la contemplation. Chaque planète, trou noir et le vaisseau est une vue à part,
/// avec un identifiant stable : d'une image à l'autre, WidgetKit les fait glisser.
struct LiveSpaceView: View {
    let frame: SpaceFrame
    /// Numéro de l'image, pour déclencher le glissement.
    let index: Int
    /// Date d'affichage de l'image (point de départ des orbites).
    let date: Date

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(frame.planets) { planet in
                if let orbit = planet.orbit {
                    OrbitingPlanet(planet: planet, orbit: orbit, date: date)
                        .position(x: orbit.cx, y: orbit.cy)
                } else {
                    PlanetDot(planet: planet)
                        .position(x: planet.x, y: planet.y)
                }
            }
            ForEach(frame.holes) { hole in
                BlackHoleView(hole: hole)
                    .position(x: hole.x, y: hole.y)
            }
            if let ship = frame.ship {
                Image("WidgetShip")
                    .resizable()
                    .scaledToFit()
                    .frame(width: ship.width)
                    .rotationEffect(.radians(ship.tilt))
                    .scaleEffect(ship.scale)
                    .opacity(ship.opacity)
                    .position(x: ship.x, y: ship.y)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(.linear(duration: ContemplationRecorder.secondsPerFrame), value: index)
    }
}

/// Planète qui tourne autour de son soleil : elle est décalée dans un cadre centré sur le
/// soleil, et c'est ce cadre qui tourne.
private struct OrbitingPlanet: View {
    let planet: FramePlanet
    let orbit: FrameOrbit
    let date: Date

    var body: some View {
        let spin = ContinuousRotation.angle(at: date, period: orbit.period)
        // Angle dans le cadre pour que la planète soit à sa place à l'instant de l'image :
        // à l'écran, angle = φ + spin (sens horaire), ou π − (φ + spin) une fois le cadre retourné.
        let phi = orbit.clockwise ? orbit.angle - spin : .pi - orbit.angle - spin
        let side = 2 * (orbit.radius + planet.radius * 2.5)
        PlanetDot(planet: planet)
            .offset(x: orbit.radius * cos(phi), y: orbit.radius * sin(phi))
            .frame(width: side, height: side)
            .spinning(period: orbit.period, clockwise: orbit.clockwise,
                      fallback: 0)
            .modifier(MirrorIfNeeded(active: !ContinuousRotation.isAvailable && !orbit.clockwise))
    }
}

/// Sans rotation continue, le cadre d'une orbite antihoraire n'est pas retourné par
/// `spinning` : on le retourne ici pour garder la même formule d'angle.
private struct MirrorIfNeeded: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        content.scaleEffect(x: active ? -1 : 1, y: 1)
    }
}

private struct PlanetDot: View {
    let planet: FramePlanet

    var body: some View {
        let r = planet.radius
        ZStack {
            if planet.sunness > 0 {
                // Halo des soleils.
                Circle()
                    .fill(RadialGradient(
                        stops: [
                            .init(color: Color(red: 1, green: 0.8, blue: 0.35).opacity(0.7), location: 0.3),
                            .init(color: Color(red: 1, green: 0.45, blue: 0.1).opacity(0.3), location: 0.55),
                            .init(color: Color(red: 1, green: 0.3, blue: 0).opacity(0), location: 1),
                        ],
                        center: .center, startRadius: 0, endRadius: r * 2.4
                    ))
                    .frame(width: r * 4.8, height: r * 4.8)
                    .opacity(planet.sunness)
            }
            // Petit dégradé décentré : éclairage façon sphère, comme dans l'app.
            Circle()
                .fill(RadialGradient(
                    colors: [
                        .white,
                        Color(hue: planet.hue, saturation: planet.saturation, brightness: 1),
                        Color(hue: planet.hue, saturation: planet.saturation, brightness: 0.45),
                    ],
                    center: UnitPoint(x: 0.325, y: 0.325), startRadius: 0, endRadius: r * 1.6
                ))
                .frame(width: 2 * r, height: 2 * r)
            if planet.sunness > 0 {
                Circle()
                    .fill(RadialGradient(
                        colors: [
                            Color(red: 1, green: 1, blue: 0.85),
                            Color(red: 1, green: 0.82, blue: 0.3),
                            Color(red: 0.95, green: 0.4, blue: 0.05),
                        ],
                        center: .center, startRadius: 0, endRadius: r
                    ))
                    .frame(width: 2 * r, height: 2 * r)
                    .opacity(planet.sunness)
                // Granulation qui tourne : la surface du soleil bouillonne.
                Circle()
                    .fill(AngularGradient(
                        colors: [.yellow, .orange, .red, .orange, .yellow, .orange, .red, .yellow],
                        center: .center
                    ))
                    .frame(width: 1.94 * r, height: 1.94 * r)
                    .opacity(planet.sunness * 0.3)
                    .spinning(period: 10)
                Circle()
                    .fill(AngularGradient(colors: [.white, .orange, .yellow, .red, .white], center: .center))
                    .frame(width: 1.8 * r, height: 1.8 * r)
                    .opacity(planet.sunness * 0.2)
                    .spinning(period: 7, clockwise: false)
            }
        }
    }
}

private struct BlackHoleView: View {
    let hole: FrameHole

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(
                    stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black, location: 0.4),
                        .init(color: .black.opacity(0), location: 1),
                    ],
                    center: .center, startRadius: 0, endRadius: hole.horizon
                ))
                .frame(width: 2 * hole.horizon, height: 2 * hole.horizon)
            // Le trou noir tourne sans arrêt (sens antihoraire, comme dans l'app).
            Image("WidgetBlackHole")
                .resizable()
                .frame(width: hole.diameter, height: hole.diameter)
                .spinning(period: 4, clockwise: false, fallback: hole.rotation)
        }
        .opacity(hole.opacity)
    }
}
