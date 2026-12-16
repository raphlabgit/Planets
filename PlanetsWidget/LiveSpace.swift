//
//  LiveSpace.swift
//  PlanetsWidget
//
//  L'animation de contemplation dans le widget. Un widget ne peut pas recalculer sa vue en
//  continu : le système n'affiche que des images successives (les entrées de la chronologie).
//  On fait donc tourner la vraie simulation de l'app (Simulation.swift, partagé avec l'app) et on
//  en garde une image toutes les 6 secondes de simulation ; le widget en affiche une par minute.
//
//  Sur iPhone et iPad, entre deux images, tout reste en mouvement grâce à la rotation continue
//  des aiguilles d'horloge de WidgetKit (ClockHand.swift) : chaque planète file pendant la minute
//  vers la place qu'elle aura à l'image suivante, sur un grand arc de cercle presque droit, et les
//  trous noirs et la surface des soleils tournent sur eux-mêmes. Sur Mac (pas de rotation
//  continue), les planètes glissent pendant 2 secondes au changement d'image.
//
//  Toutes les durées de rotation divisent 3 600 s : quelle que soit l'origine du temps choisie
//  par WidgetKit (minuit, 1970, 2001…), l'angle des aiguilles à un instant donné est connu.
//

import SwiftUI
import WidgetKit

// MARK: - Images de la simulation

struct FramePlanet: Identifiable {
    /// Identifiant de la planète, plus un numéro qui change quand elle traverse un bord :
    /// elle réapparaît de l'autre côté au lieu de glisser à travers tout le widget.
    let id: String
    let x, y, radius: Double
    let hue, saturation: Double
    let sunness: Double
    /// Trajet jusqu'à l'image suivante (rotation continue sur iPhone et iPad).
    var drift: FrameDrift?
}

/// Arc de cercle parcouru (sens horaire, à l'écran) pendant la minute qui sépare deux images.
struct FrameDrift {
    /// Centre et rayon de l'arc.
    let cx, cy, radius: Double
    /// Angle de départ (radians, à l'écran), au moment de l'image.
    let angle: Double

    /// Durée d'un tour complet : l'arc d'une minute en fait 1/10 (36°), une courbe douce.
    static let period = 600.0

    /// Arc qui va de `from` à `to` en `seconds` secondes (nil si le corps ne bouge presque pas).
    init?(from: Vec2, to: Vec2, seconds: Double) {
        let d = to - from
        let length = d.length
        guard length > 0.5, seconds > 0 else { return nil }
        let sweep = 2 * Double.pi * seconds / Self.period
        let r = length / (2 * sin(sweep / 2))
        let h = (max(0, r * r - length * length / 4)).squareRoot()
        let mid = (from + to) * 0.5
        let normal = Vec2(x: -d.y / length, y: d.x / length)
        // Des deux centres possibles, celui autour duquel on tourne dans le sens horaire
        // (produit vectoriel positif quand l'axe y va vers le bas).
        var center = mid + normal * h
        let a = from - center, b = to - center
        if a.x * b.y - a.y * b.x < 0 { center = mid - normal * h }
        cx = center.x
        cy = center.y
        radius = r
        angle = atan2(from.y - center.y, from.x - center.x)
    }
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
    var drift: FrameDrift?
}

struct SpaceFrame {
    var planets: [FramePlanet] = []
    var holes: [FrameHole] = []
    var ship: FrameShip?
}

// MARK: - Enregistrement

enum ContemplationRecorder {
    /// Secondes de simulation entre deux images.
    static let secondsPerFrame = 6.0
    /// Durée du glissement des planètes au changement d'image, sans rotation continue (Mac).
    static let glideDuration = 2.0

    /// Réglages propres au widget (ses UserDefaults sont séparés de ceux de l'app) :
    /// contemplation, moins de planètes et plus grosses pour la petite taille du widget.
    ///
    /// Dans un espace aussi petit, les réglages de l'app font tout fusionner puis exploser
    /// plusieurs fois par minute : presque aucune planète ne survivait d'une image à l'autre,
    /// et une planète qui disparaît ne peut pas filer. Ces réglages calmes ont été mesurés sur
    /// le vrai code (plus de 90 % des planètes présentes à l'image suivante, petit comme grand
    /// widget) : rebond sur les bords (une traversée change l'identifiant de la planète),
    /// gravité très faible, pas de trou noir ni d'ovni, taille critique haute.
    private static func configure(size: CGSize) {
        let store = UserDefaults.standard
        SimulationSettings.registerDefaults(in: store)
        store.set(false, forKey: PrefKey.gameMode)
        store.set(false, forKey: PrefKey.showVectors)
        store.set(true, forKey: PrefKey.colorBySize)
        store.set(EdgeMode.bounce.rawValue, forKey: PrefKey.edgeMode)
        // Environ une planète pour 2 000 points² (15 dans le petit widget, 40 dans le grand).
        let area = Double(size.width * size.height)
        store.set(Int(min(40, max(15, area / 2000))), forKey: PrefKey.planetCount)
        store.set(3.0, forKey: PrefKey.minSize)
        store.set(10.0, forKey: PrefKey.maxSize)
        store.set(40.0, forKey: PrefKey.initialSpeed)
        store.set(0.01, forKey: PrefKey.gravity)
        store.set(150.0, forKey: PrefKey.criticalSize)
        store.set(0.0, forKey: PrefKey.blackHoleInterval)
        store.set(0, forKey: PrefKey.shipPlanetCount)
    }

    /// Fait tourner la contemplation dans une zone de la taille du widget et renvoie `count` images.
    /// `interval` : secondes réelles entre deux images affichées (pour le trajet des planètes).
    static func record(size: CGSize, count: Int, interval: TimeInterval = 60,
                       warmup: Double = 1) -> [SpaceFrame] {
        guard size.width > 1, size.height > 1, count > 0 else { return [] }
        configure(size: size)
        let simulation = Simulation()
        var date = Date(timeIntervalSinceReferenceDate: 0)
        simulation.update(date: date, size: size)   // création des planètes

        // Une planète qui traverse un bord réapparaît de l'autre côté : elle change alors
        // d'identifiant, pour réapparaître au lieu de filer à travers tout le widget. On le détecte
        // à chaque pas de 0,05 s (un saut de plus d'un demi-widget en un pas ne peut être qu'une
        // traversée de bord).
        var generations: [Int: Int] = [:]
        var last: [Int: Vec2] = [:]
        let halfWidth = Double(size.width) / 2, halfHeight = Double(size.height) / 2

        func advance(_ seconds: Double) {
            var left = seconds
            while left > 1e-6 {
                let h = min(0.05, left)
                date = date.addingTimeInterval(h)
                simulation.update(date: date, size: size)
                left -= h
                for planet in simulation.planets {
                    if let previous = last[planet.id] {
                        let d = planet.position - previous
                        if abs(d.x) > halfWidth || abs(d.y) > halfHeight {
                            generations[planet.id, default: 0] += 1
                        }
                    }
                    last[planet.id] = planet.position
                }
            }
        }

        advance(warmup)
        var frames: [SpaceFrame] = []
        for index in 0..<count {
            if index > 0 { advance(secondsPerFrame) }
            frames.append(capture(simulation, generations: generations))
        }
        attachDrifts(&frames, seconds: interval)
        return frames
    }

    /// Chaque planète (et le vaisseau) file vers la place qu'elle aura à l'image suivante.
    private static func attachDrifts(_ frames: inout [SpaceFrame], seconds: Double) {
        guard frames.count > 1 else { return }
        for i in 0..<(frames.count - 1) {
            let next = Dictionary(frames[i + 1].planets.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            for j in frames[i].planets.indices {
                let planet = frames[i].planets[j]
                guard let target = next[planet.id] else { continue }
                frames[i].planets[j].drift = FrameDrift(from: Vec2(x: planet.x, y: planet.y),
                                                        to: Vec2(x: target.x, y: target.y),
                                                        seconds: seconds)
            }
            if let ship = frames[i].ship, let target = frames[i + 1].ship {
                frames[i].ship?.drift = FrameDrift(from: Vec2(x: ship.x, y: ship.y),
                                                   to: Vec2(x: target.x, y: target.y),
                                                   seconds: seconds)
            }
        }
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

}

// MARK: - Rotation continue

enum ContinuousRotation {
    /// Vrai si la rotation continue est disponible (iPhone, iPad).
    static var isAvailable: Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
    }

    /// Angle (radians, sens horaire) des aiguilles à l'instant `date` pour une rotation d'un tour
    /// en `period` secondes. `period` doit diviser 3 600 (voir l'en-tête du fichier).
    static func angle(at date: Date, period: Double) -> Double {
        guard isAvailable, period > 0 else { return 0 }
        let t = date.timeIntervalSince1970.truncatingRemainder(dividingBy: period)
        return 2 * .pi * t / period
    }
}

extension View {
    /// Fait tourner la vue en continu (un tour en `period` secondes, diviseur de 3 600) sur
    /// iPhone et iPad ; ailleurs, elle reste tournée de `fallback` radians.
    @ViewBuilder
    func spinning(period: Double, clockwise: Bool = true, fallback: Double = 0) -> some View {
        #if os(iOS)
        self
            .clockHandRotationEffect(period: .custom(period))
            .scaleEffect(x: clockwise ? 1 : -1, y: 1)
        #else
        self.rotationEffect(.radians(fallback))
        #endif
    }

    /// Fait filer la vue le long de `drift` pendant la minute qui suit `date` (iPhone, iPad).
    /// La vue est décalée dans un cadre carré centré sur le centre de l'arc, et c'est ce cadre
    /// qui tourne.
    func drifting(_ drift: FrameDrift, date: Date) -> some View {
        let phi = drift.angle - ContinuousRotation.angle(at: date, period: FrameDrift.period)
        let side = 2 * drift.radius + 60
        return self
            // Contre-rotation : la vue garde son orientation pendant que le cadre tourne
            // (retournée puis tournée dans l'autre sens, elle tourne de −θ sans être retournée).
            .scaleEffect(x: -1, y: 1)
            .spinning(period: FrameDrift.period, clockwise: false)
            .offset(x: drift.radius * cos(phi), y: drift.radius * sin(phi))
            .frame(width: side, height: side)
            .spinning(period: FrameDrift.period)
            .position(x: drift.cx, y: drift.cy)
    }
}

// MARK: - Affichage

/// Une image de la contemplation. Chaque planète, trou noir et le vaisseau est une vue à part,
/// avec un identifiant stable : d'une image à l'autre, WidgetKit les fait glisser.
struct LiveSpaceView: View {
    let frame: SpaceFrame
    /// Numéro de l'image, pour déclencher le glissement.
    let index: Int
    /// Date d'affichage de l'image (départ du trajet des planètes).
    let date: Date

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Galaxie lointaine qui tourne lentement (un tour par minute), toujours présente.
            GeometryReader { proxy in
                DistantGalaxy()
                    .frame(width: 46, height: 46)
                    .spinning(period: 60)
                    .position(x: proxy.size.width * 0.18, y: proxy.size.height * 0.22)
            }
            ForEach(frame.planets) { planet in
                if ContinuousRotation.isAvailable, let drift = planet.drift {
                    PlanetDot(planet: planet)
                        .drifting(drift, date: date)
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
                let image = Image("WidgetShip")
                    .resizable()
                    .scaledToFit()
                    .frame(width: ship.width)
                    .rotationEffect(.radians(ship.tilt))
                    .scaleEffect(ship.scale)
                    .opacity(ship.opacity)
                if ContinuousRotation.isAvailable, let drift = ship.drift {
                    image.drifting(drift, date: date)
                } else {
                    image.position(x: ship.x, y: ship.y)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Sans rotation continue (Mac), les planètes glissent au changement d'image.
        .animation(ContinuousRotation.isAvailable ? nil : .linear(duration: ContemplationRecorder.glideDuration),
                   value: index)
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
                    .spinning(period: 8, clockwise: false)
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
            // Le trou noir tourne sans arrêt (sens antihoraire, comme dans l'app), avec un
            // amas de matière brillant sur son anneau pour qu'on voie la rotation.
            ZStack {
                Image("WidgetBlackHole")
                    .resizable()
                Circle()
                    .fill(RadialGradient(
                        colors: [.white, Color(red: 1, green: 0.75, blue: 0.3), Color(red: 1, green: 0.4, blue: 0).opacity(0)],
                        center: .center, startRadius: 0, endRadius: hole.diameter * 0.07
                    ))
                    .frame(width: hole.diameter * 0.14, height: hole.diameter * 0.14)
                    .offset(x: hole.diameter * 0.2)
            }
            .frame(width: hole.diameter, height: hole.diameter)
            .spinning(period: 4, clockwise: false, fallback: hole.rotation)
        }
        .opacity(hole.opacity)
    }
}

/// Petite galaxie spirale en arrière-plan : deux bras lumineux autour d'un cœur.
private struct DistantGalaxy: View {
    var body: some View {
        ZStack {
            ForEach(0..<2) { arm in
                Capsule()
                    .fill(LinearGradient(
                        colors: [Color(red: 0.7, green: 0.75, blue: 1).opacity(0.55), .clear],
                        startPoint: .leading, endPoint: .trailing
                    ))
                    .frame(width: 22, height: 6)
                    .offset(x: 10, y: 3)
                    .rotationEffect(.degrees(Double(arm) * 180))
            }
            Circle()
                .fill(RadialGradient(colors: [.white.opacity(0.9), Color(red: 0.7, green: 0.75, blue: 1).opacity(0)],
                                     center: .center, startRadius: 0, endRadius: 7))
                .frame(width: 14, height: 14)
        }
        .rotationEffect(.degrees(-20))
        .scaleEffect(x: 1, y: 0.6)
    }
}
