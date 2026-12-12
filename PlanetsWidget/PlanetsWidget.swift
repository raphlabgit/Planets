//
//  PlanetsWidget.swift
//  PlanetsWidget
//
//  Le widget Planets : l'animation de contemplation de l'app (voir LiveSpace.swift), dans
//  toutes les tailles. Les formats moyen, grand et très grand ajoutent le meilleur temps du
//  mode jeu « Deviens un soleil », le mode en cours et le nombre de planètes. Sur l'écran
//  verrouillé, un petit système solaire.
//

import SwiftUI
import WidgetKit

// MARK: - Données

/// Valeurs transmises par l'app (voir WidgetBridge.swift, partagé avec l'app).
struct PlanetsStats {
    var bestTime: Double?
    var gameMode: Bool
    var planetCount: Int

    static let placeholder = PlanetsStats(bestTime: 42, gameMode: false, planetCount: 80)

    static func load() -> PlanetsStats {
        let store = UserDefaults(suiteName: WidgetBridge.appGroup)
        let best = store?.double(forKey: WidgetBridge.Key.bestTime) ?? 0
        return PlanetsStats(
            bestTime: best > 0 ? best : nil,
            gameMode: store?.object(forKey: WidgetBridge.Key.gameMode) as? Bool ?? false,
            planetCount: store?.object(forKey: WidgetBridge.Key.planetCount) as? Int ?? 80
        )
    }
}

struct PlanetsEntry: TimelineEntry {
    let date: Date
    let stats: PlanetsStats
    /// Image de la contemplation (formats de l'écran d'accueil et du bureau).
    var frame: SpaceFrame?
    var index = 0
}

struct PlanetsProvider: TimelineProvider {
    /// Une nouvelle image de la contemplation chaque minute, pendant une heure.
    static let frameCount = 60
    static let frameInterval: TimeInterval = 60

    func placeholder(in context: Context) -> PlanetsEntry {
        PlanetsEntry(date: .now, stats: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (PlanetsEntry) -> Void) {
        let stats: PlanetsStats = context.isPreview ? .placeholder : .load()
        let frame = Self.isAccessory(context.family)
            ? nil
            : ContemplationRecorder.record(size: context.displaySize, count: 1).first
        completion(PlanetsEntry(date: .now, stats: stats, frame: frame))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PlanetsEntry>) -> Void) {
        let stats = PlanetsStats.load()
        let now = Date.now
        if Self.isAccessory(context.family) {
            // Écran verrouillé : le petit système solaire, qui avance tous les quarts d'heure.
            let entries = (0..<12).map { i in
                PlanetsEntry(date: now.addingTimeInterval(Double(i) * 15 * 60), stats: stats)
            }
            completion(Timeline(entries: entries, policy: .atEnd))
            return
        }
        let frames = ContemplationRecorder.record(size: context.displaySize, count: Self.frameCount)
        let entries = frames.enumerated().map { i, frame in
            PlanetsEntry(date: now.addingTimeInterval(Double(i) * Self.frameInterval),
                         stats: stats, frame: frame, index: i)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private static func isAccessory(_ family: WidgetFamily) -> Bool {
        #if os(iOS)
        [.accessoryCircular, .accessoryRectangular, .accessoryInline].contains(family)
        #else
        false
        #endif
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

    /// La contemplation (ou, en attendant la première image, le petit système solaire).
    @ViewBuilder private var space: some View {
        if let frame = entry.frame {
            LiveSpaceView(frame: frame, index: entry.index, date: entry.date)
        } else {
            OrbitScene(date: entry.date)
        }
    }

    var body: some View {
        switch family {
        case .systemMedium:
            // 4×2 : la contemplation sur tout le widget, les statistiques à droite.
            space.overlay(alignment: .trailing) {
                StatsPanel(stats: entry.stats)
                    .padding(.vertical, 14)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: 170, maxHeight: .infinity, alignment: .leading)
                    .background(StatsShade(edge: .trailing))
            }
        case .systemLarge:
            // 4×4 : la contemplation en grand, les statistiques en bas.
            space.overlay(alignment: .bottom) {
                StatsRow(stats: entry.stats)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(StatsShade(edge: .bottom))
            }
        case .systemExtraLarge:
            // 8×4 (iPad, Mac) : statistiques en grands caractères à droite.
            space.overlay(alignment: .trailing) {
                StatsPanel(stats: entry.stats, large: true)
                    .padding(.vertical, 24)
                    .padding(.horizontal, 28)
                    .frame(maxWidth: 320, maxHeight: .infinity, alignment: .leading)
                    .background(StatsShade(edge: .trailing))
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
            // 2×2 : la contemplation seule.
            space.overlay(alignment: .bottomLeading) {
                Text("Planets")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .shadow(color: .black, radius: 3)
                    .padding(12)
            }
        }
    }
}

/// Voile sombre sous les statistiques, pour qu'elles restent lisibles sur les planètes.
struct StatsShade: View {
    let edge: Edge

    var body: some View {
        LinearGradient(
            colors: [.black.opacity(0), .black.opacity(0.65)],
            startPoint: edge == .bottom ? .top : .leading,
            endPoint: edge == .bottom ? .bottom : .trailing
        )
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

/// Fond étoilé : l'image de fond de l'app, sur un dégradé et des étoiles dessinées.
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
            Image("WidgetSpace")
                .resizable()
                .scaledToFill()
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
