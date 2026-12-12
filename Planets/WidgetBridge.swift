//
//  WidgetBridge.swift
//  Planets
//
//  Transmet aux widgets (extension PlanetsWidget) ce qu'ils affichent : meilleur temps
//  du mode jeu, mode en cours et nombre de planètes. Les deux cibles partagent ces
//  valeurs par les UserDefaults du groupe d'apps.
//

import Foundation
import WidgetKit

enum WidgetBridge {
    /// Groupe d'apps commun à l'app et à l'extension des widgets.
    static let appGroup = "group.com.labourel.Planets"

    enum Key {
        static let bestTime = "widget.bestSunTime"
        static let gameMode = "widget.gameMode"
        static let planetCount = "widget.planetCount"
    }

    /// Recopie les valeurs utiles dans le groupe d'apps et rafraîchit les widgets
    /// si quelque chose a changé.
    static func sync(from store: UserDefaults = .standard) {
        guard let shared = UserDefaults(suiteName: appGroup) else { return }
        let settings = SimulationSettings.load(from: store)
        let best = store.double(forKey: Simulation.bestTimeKey)

        let changed = shared.double(forKey: Key.bestTime) != best
            || shared.object(forKey: Key.gameMode) as? Bool != settings.gameMode
            || shared.object(forKey: Key.planetCount) as? Int != settings.planetCount
        guard changed else { return }

        shared.set(best, forKey: Key.bestTime)
        shared.set(settings.gameMode, forKey: Key.gameMode)
        shared.set(settings.planetCount, forKey: Key.planetCount)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
