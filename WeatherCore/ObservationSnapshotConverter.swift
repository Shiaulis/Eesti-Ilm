//
//  ObservationSnapshotConverter.swift
//  WeatherCore
//

import Foundation

// MARK: - Conversion Extensions

extension ObservationSnapshot {
    /// Creates an ObservationSnapshot from the server Observations model.
    ///
    /// Drops stations without a name and exact duplicate stations, keeping the feed order.
    init(from observations: Observations) {
        var seenStations = Set<StationObservation>()
        let stations = observations.stations
            .compactMap(StationObservation.init(from:))
            .filter { seenStations.insert($0).inserted }

        self.init(
            date: Date(timeIntervalSince1970: observations.timestamp),
            stations: stations
        )
    }
}

extension StationObservation {
    /// Creates a StationObservation from a server ObservationStation model, or `nil` when the station has no name.
    init?(from station: ObservationStation) {
        guard let name = station.name else { return nil }

        self.init(
            name: name,
            wmoCode: Self.normalizedWMOCode(station.wmoCode),
            coordinates: StationCoordinates(latitude: station.latitude, longitude: station.longitude),
            phenomenon: station.phenomenon,
            visibility: station.visibility,
            precipitation: station.precipitations,
            airPressure: station.airPressure,
            relativeHumidity: station.relativeHumidity,
            airTemperature: station.airTemperature,
            windDirection: station.windDirection,
            windSpeed: station.windSpeed,
            maximumWindSpeed: station.windSpeedMax,
            waterLevel: station.waterLevel,
            waterLevelEH2000: station.waterLevelEH2000,
            waterTemperature: station.waterTemperature,
            uvIndex: station.uvIndex,
            sunshineDuration: station.sunshineDuration,
            globalRadiation: station.globalRadiation
        )
    }

    /// The feed uses "0" and "00" as placeholders for stations without a WMO code.
    private static func normalizedWMOCode(_ code: String?) -> String? {
        guard let code, code.contains(where: { $0 != "0" }) else { return nil }

        return code
    }
}

extension StationCoordinates {
    /// Creates StationCoordinates when both values are present and within valid latitude and longitude ranges.
    init?(latitude: Double?, longitude: Double?) {
        guard let latitude, let longitude, (-90 ... 90).contains(latitude), (-180 ... 180).contains(longitude) else {
            return nil
        }

        self.init(latitude: latitude, longitude: longitude)
    }
}
