//
//  StationPreferenceStore.swift
//  EstonianWeather
//

import Foundation
import WeatherCore

/// Persists the user's preferred live weather observation station.
protocol StationPreferenceStoring: AnyObject {
    var selectedStationName: String { get set }
}

/// `UserDefaults`-backed store for the user's selected observation station.
final class UserDefaultsStationPreferenceStore: StationPreferenceStoring {
    enum DefaultsKey {
        static let selectedStationName = "selectedObservationStationName"
    }

    nonisolated static let defaultStationName = "Tallinn-Harku"

    private let userDefaults: UserDefaults
    private let defaultStationName: String

    init(
        userDefaults: UserDefaults = .standard,
        defaultStationName: String = UserDefaultsStationPreferenceStore.defaultStationName
    ) {
        self.userDefaults = userDefaults
        self.defaultStationName = defaultStationName
    }

    var selectedStationName: String {
        get {
            guard let stored = self.userDefaults.string(forKey: DefaultsKey.selectedStationName) else {
                return self.defaultStationName
            }

            let trimmed = stored.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? self.defaultStationName : trimmed
        }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                self.userDefaults.removeObject(forKey: DefaultsKey.selectedStationName)
            }
            else {
                self.userDefaults.set(trimmed, forKey: DefaultsKey.selectedStationName)
            }
        }
    }
}

nonisolated enum ObservationStationSelector {
    /// Picks the best station to display from an observation snapshot.
    ///
    /// Prefers the saved station when it reports an air temperature, then falls back to `"Tallinn-Harku"`,
    /// then the first station reporting an air temperature, and finally any matching or available station.
    static func resolveStation(
        in snapshot: ObservationSnapshot,
        preferredName: String,
        defaultName: String = UserDefaultsStationPreferenceStore.defaultStationName
    ) -> StationObservation? {
        if let preferred = snapshot.station(named: preferredName), preferred.airTemperature != nil {
            return preferred
        }

        if let fallback = snapshot.station(named: defaultName), fallback.airTemperature != nil {
            return fallback
        }

        if let firstWithAirTemperature = snapshot.stationsWithAirTemperature.first {
            return firstWithAirTemperature
        }

        return snapshot.station(named: preferredName)
            ?? snapshot.station(named: defaultName)
            ?? snapshot.stations.first
    }

    /// Returns stations reporting an air temperature, deduplicated by normalized name and sorted alphabetically.
    static func selectableStations(
        in snapshot: ObservationSnapshot,
        locale: Locale = .autoupdatingCurrent
    ) -> [StationObservation] {
        var seenNames = Set<String>()
        let uniqueStations = snapshot.stationsWithAirTemperature.filter { station in
            let normalized = station.name
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            return seenNames.insert(normalized).inserted
        }

        return uniqueStations.sorted { lhs, rhs in
            lhs.name.compare(
                rhs.name,
                options: [.caseInsensitive, .numeric],
                locale: locale
            ) == .orderedAscending
        }
    }

    /// Filters stations by search query, ignoring case and diacritics.
    static func filterStations(
        _ stations: [StationObservation],
        matching query: String,
        locale: Locale = .autoupdatingCurrent
    ) -> [StationObservation] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            return stations
        }

        return stations.filter { station in
            station.name.range(
                of: trimmedQuery,
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: locale
            ) != nil
        }
    }
}
