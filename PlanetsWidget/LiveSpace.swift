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

// MARK: - Affichage

/// Une image de la contemplation. Chaque planète, trou noir et le vaisseau est une vue à part,
/// avec un identifiant stable : d'une image à l'autre, WidgetKit les fait glisser.
struct LiveSpaceView: View {
    let frame: SpaceFrame
    /// Numéro de l'image, pour déclencher le glissement.
    let index: Int

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(frame.planets) { planet in
                PlanetDot(planet: planet)
                    .position(x: planet.x, y: planet.y)
            }
            ForEach(frame.holes) { hole in
                BlackHoleView(hole: hole)
                    .position(x: hole.x, y: hole.y)
            }
            if let ship = frame.ship {
                Image("Ship")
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
            Image("BlackHole")
                .resizable()
                .frame(width: hole.diameter, height: hole.diameter)
                .rotationEffect(.radians(hole.rotation))
        }
        .opacity(hole.opacity)
    }
}
