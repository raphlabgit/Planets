//
//  PlanetsWidget.swift
//  PlanetsWidget
//
//  Le widget Planets : un petit système solaire dont les planètes avancent sur leurs
//  orbites au fil de la journée. Le format moyen (4×2) ajoute le meilleur temps du mode
//  jeu « Deviens un soleil », le mode en cours et le nombre de planètes.
//

import SwiftUI
import WidgetKit

// MARK: - Données

/// Valeurs partagées par l'app (voir WidgetBridge.swift dans la cible Planets).
struct PlanetsStats {
    static let appGroup = "group.com.labourel.Planets"

    var bestTime: Double?
    var gameMode: Bool
    var planetCount: Int

    static let placeholder = PlanetsStats(bestTime: 42, gameMode: false, planetCount: 80)

    static func load() -> PlanetsStats {
        let store = UserDefaults(suiteName: appGroup)
        let best = store?.double(forKey: "widget.bestSunTime") ?? 0
        return PlanetsStats(
            bestTime: best > 0 ? best : nil,
            gameMode: store?.object(forKey: "widget.gameMode") as? Bool ?? false,
            planetCount: store?.object(forKey: "widget.planetCount") as? Int ?? 80
        )
    }
}

struct PlanetsEntry: TimelineEntry {
    let date: Date
    let stats: PlanetsStats
}

struct PlanetsProvider: TimelineProvider {
    func placeholder(in context: Context) -> PlanetsEntry {
        PlanetsEntry(date: .now, stats: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (PlanetsEntry) -> Void) {
        completion(PlanetsEntry(date: .now, stats: context.isPreview ? .placeholder : .load()))
    }

    /// Une image toutes les 15 minutes pendant 3 heures : les planètes avancent sur leurs orbites.
    func getTimeline(in context: Context, completion: @escaping (Timeline<PlanetsEntry>) -> Void) {
        let stats = PlanetsStats.load()
        let now = Date.now
        let entries = (0..<12).map { i in
            PlanetsEntry(date: now.addingTimeInterval(Double(i) * 15 * 60), stats: stats)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - Widget

struct PlanetsWidget: Widget {
    let kind = "PlanetsWidget"

    /// Toutes les tailles proposées par le système : la mise en page s'adapte à chacune.
    /// Écran verrouillé (accessoires) : iPhone et iPad seulement.
    private static var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
         .accessoryCircular, .accessoryRectangular, .accessoryInline]
        #else
        [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PlanetsProvider()) { entry in
            PlanetsWidgetView(entry: entry)
                .containerBackground(for: .widget) { SpaceBackground() }
        }
        .configurationDisplayName("Planets")
        .description("Un petit système solaire en orbite, et votre meilleur temps pour devenir un soleil.")
        .supportedFamilies(Self.families)
        .contentMarginsDisabled()
    }
}

struct PlanetsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PlanetsEntry

    var body: some View {
        switch family {
        case .systemMedium:
            // 4×2 : le système solaire à gauche, les statistiques à droite.
            HStack(spacing: 0) {
                OrbitScene(date: entry.date)
                    .aspectRatio(1, contentMode: .fit)
                StatsPanel(stats: entry.stats)
                    .padding(.vertical, 14)
                    .padding(.trailing, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .systemLarge:
            // 4×4 : le système solaire en grand, les statistiques en bas.
            VStack(spacing: 0) {
                OrbitScene(date: entry.date)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                StatsRow(stats: entry.stats)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
            }
        case .systemExtraLarge:
            // 8×4 (iPad, Mac) : grand système solaire et statistiques en grands caractères.
            HStack(spacing: 0) {
                OrbitScene(date: entry.date)
                    .aspectRatio(1, contentMode: .fit)
                StatsPanel(stats: entry.stats, large: true)
                    .padding(.vertical, 24)
                    .padding(.trailing, 28)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        #if os(iOS)
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                OrbitScene(date: entry.date, showOrbits: false)
                    .padding(2)
            }
        case .accessoryRectangular:
            HStack(spacing: 6) {
                OrbitScene(date: entry.date, showOrbits: false)
                    .aspectRatio(1, contentMode: .fit)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Planets")
                        .font(.headline)
                    Text(entry.stats.bestTime.map { "Record : " + StatsPanel.format($0) } ?? "Pas encore de record")
                        .font(.caption)
                    Text(entry.stats.gameMode ? "Mode jeu" : "Contemplation")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
        case .accessoryInline:
            Label(entry.stats.bestTime.map { "Soleil en " + StatsPanel.format($0) } ?? "Planets",
                  systemImage: "sun.max.fill")
        #endif
        default:
            // 2×2 : le système solaire seul.
            OrbitScene(date: entry.date)
                .overlay(alignment: .bottomLeading) {
                    Text("Planets")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(12)
                }
        }
    }
}

/// Statistiques sur une ligne, sous le système solaire (format grand).
struct StatsRow: View {
    let stats: PlanetsStats

    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Deviens un soleil")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.6))
                Text(stats.bestTime.map(StatsPanel.format) ?? "Pas encore de record")
                    .font(stats.bestTime == nil ? Font.subheadline.weight(.semibold) : Font.title2.weight(.bold).monospacedDigit())
                    .foregroundStyle(stats.bestTime == nil ? Color.white.opacity(0.85) : Color(red: 1, green: 0.82, blue: 0.3))
                    .widgetAccentable()
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Label(stats.gameMode ? "Mode jeu" : "Contemplation",
                      systemImage: stats.gameMode ? "gamecontroller.fill" : "sparkles")
                Label("\(stats.planetCount) planètes", systemImage: "circle.grid.cross.fill")
            }
            .font(.caption)
            .foregroundStyle(.white.opacity(0.85))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

// MARK: - Statistiques (formats moyen et très grand)

struct StatsPanel: View {
    let stats: PlanetsStats
    /// Grands caractères (format très grand de l'iPad et du Mac).
    var large = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Planets")
                .font(large ? Font.largeTitle.weight(.bold) : Font.headline)
                .foregroundStyle(.white)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 2) {
                Text("Deviens un soleil")
                    .font(large ? Font.headline : Font.caption2)
                    .foregroundStyle(.white.opacity(0.6))
                if let best = stats.bestTime {
                    Text(Self.format(best))
                        .font((large ? Font.system(size: 56) : Font.title2).weight(.bold).monospacedDigit())
                        .foregroundStyle(Color(red: 1, green: 0.82, blue: 0.3))
                        .widgetAccentable()
                } else {
                    Text("Pas encore de record")
                        .font(large ? Font.title2.weight(.semibold) : Font.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }

            Spacer(minLength: 0)

            Label(stats.gameMode ? "Mode jeu" : "Contemplation",
                  systemImage: stats.gameMode ? "gamecontroller.fill" : "sparkles")
                .font(large ? Font.title3 : Font.caption)
                .foregroundStyle(.white.opacity(0.85))
            Label("\(stats.planetCount) planètes", systemImage: "circle.grid.cross.fill")
                .font(large ? Font.title3 : Font.caption)
                .foregroundStyle(.white.opacity(0.85))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    /// « 42 s » ou « 1 min 05 s ».
    static func format(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        if total < 60 { return "\(total) s" }
        return String(format: "%d min %02d s", total / 60, total % 60)
    }
}

// MARK: - Décor

/// Fond étoilé (les mêmes étoiles à chaque affichage).
struct SpaceBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.02, green: 0.03, blue: 0.10), Color(red: 0.06, green: 0.02, blue: 0.14)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            Canvas { context, size in
                var rng = SeededRandom(seed: 2008)
                for _ in 0..<70 {
                    let x = rng.next() * size.width
                    let y = rng.next() * size.height
                    let r = 0.3 + rng.next() * 0.9
                    let rect = CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)
                    context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.25 + 0.6 * rng.next())))
                }
            }
        }
    }
}

/// Un soleil au centre et quelques planètes sur des orbites elliptiques. La position de
/// chaque planète dépend de l'heure : elles avancent d'une image à l'autre du widget.
struct OrbitScene: View {
    let date: Date
    /// Tracé des orbites (masqué sur l'écran verrouillé, trop petit).
    var showOrbits = true

    private struct Orbit {
        /// Demi-grand axe, en part du rayon disponible.
        let radius: Double
        /// Durée d'une révolution, en secondes.
        let period: Double
        let phase: Double
        /// Diamètre de la planète, en part du rayon disponible.
        let size: Double
        /// Teinte de la planète (petites : bleu, grosses : jaune orangé, comme dans l'app).
        let hue: Double
    }

    private static let orbits: [Orbit] = [
        Orbit(radius: 0.36, period: 2 * 3600, phase: 0.4, size: 0.07, hue: 0.58),
        Orbit(radius: 0.52, period: 5 * 3600, phase: 2.1, size: 0.10, hue: 0.50),
        Orbit(radius: 0.68, period: 9 * 3600, phase: 4.0, size: 0.13, hue: 0.12),
        Orbit(radius: 0.84, period: 16 * 3600, phase: 5.3, size: 0.09, hue: 0.03),
    ]

    /// Aplatissement des orbites (vue légèrement de biais).
    private static let tilt = 0.62

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let available = min(size.width, size.height / Self.tilt) / 2 * 0.92
            let t = date.timeIntervalSinceReferenceDate

            // Orbites.
            for orbit in Self.orbits where showOrbits {
                let a = orbit.radius * available
                let rect = CGRect(x: center.x - a, y: center.y - a * Self.tilt, width: 2 * a, height: 2 * a * Self.tilt)
                context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.12)), lineWidth: 0.7)
            }

            let planets = Self.orbits.map { orbit -> (CGPoint, Orbit) in
                let angle = orbit.phase + 2 * .pi * t / orbit.period
                let a = orbit.radius * available
                return (CGPoint(x: center.x + a * cos(angle), y: center.y + a * Self.tilt * sin(angle)), orbit)
            }

            // Les planètes « derrière » le soleil (en haut) sont dessinées avant lui.
            for (point, orbit) in planets where point.y < center.y {
                drawPlanet(in: &context, at: point, orbit: orbit, available: available, sun: center)
            }
            drawSun(in: &context, at: center, radius: available * 0.17)
            for (point, orbit) in planets where point.y >= center.y {
                drawPlanet(in: &context, at: point, orbit: orbit, available: available, sun: center)
            }
        }
    }

    private func drawSun(in context: inout GraphicsContext, at center: CGPoint, radius r: Double) {
        let halo = r * 2.4
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - halo, y: center.y - halo, width: 2 * halo, height: 2 * halo)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: Color(red: 1, green: 0.8, blue: 0.35).opacity(0.7), location: 0.3),
                    .init(color: Color(red: 1, green: 0.45, blue: 0.1).opacity(0.3), location: 0.55),
                    .init(color: Color(red: 1, green: 0.3, blue: 0).opacity(0), location: 1),
                ]),
                center: center, startRadius: 0, endRadius: halo
            )
        )
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)),
            with: .radialGradient(
                Gradient(colors: [
                    Color(red: 1, green: 1, blue: 0.85),
                    Color(red: 1, green: 0.82, blue: 0.3),
                    Color(red: 0.95, green: 0.4, blue: 0.05),
                ]),
                center: CGPoint(x: center.x - r * 0.3, y: center.y - r * 0.3), startRadius: 0, endRadius: r * 1.3
            )
        )
    }

    private func drawPlanet(in context: inout GraphicsContext, at p: CGPoint, orbit: Orbit,
                            available: Double, sun: CGPoint) {
        let r = orbit.size * available / 2
        let rect = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
        // Éclairée du côté du soleil.
        let dx = sun.x - p.x, dy = sun.y - p.y
        let d = max(1, hypot(dx, dy))
        let highlight = CGPoint(x: p.x + dx / d * r * 0.45, y: p.y + dy / d * r * 0.45)
        context.fill(
            Path(ellipseIn: rect),
            with: .radialGradient(
                Gradient(colors: [
                    Color(hue: orbit.hue, saturation: 0.6, brightness: 1),
                    Color(hue: orbit.hue, saturation: 0.6, brightness: 0.25),
                ]),
                center: highlight, startRadius: 0, endRadius: r * 1.5
            )
        )
    }
}

/// Petit générateur pseudo-aléatoire reproductible (les étoiles restent à la même place).
struct SeededRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }

    /// Nombre entre 0 et 1.
    mutating func next() -> Double {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Double(state % 1_000_000) / 1_000_000
    }
}

#Preview(as: .systemSmall) {
    PlanetsWidget()
} timeline: {
    PlanetsEntry(date: .now, stats: .placeholder)
}

#Preview(as: .systemLarge) {
    PlanetsWidget()
} timeline: {
    PlanetsEntry(date: .now, stats: .placeholder)
}

#Preview(as: .systemMedium) {
    PlanetsWidget()
} timeline: {
    PlanetsEntry(date: .now, stats: .placeholder)
    PlanetsEntry(date: .now.addingTimeInterval(3600), stats: PlanetsStats(bestTime: nil, gameMode: true, planetCount: 120))
}
