//
//  ObservationSnapshot.swift
//  WeatherCore
//

import Foundation

// MARK: - Observation Snapshot

/// Live weather observations from all Estonian stations at a single point in time.
///
/// Built from the ilmateenistus.ee observations feed. Stations keep the feed order; exact duplicate entries are removed.
public struct ObservationSnapshot: Sendable, Equatable, Hashable {
    /// The time the observations were taken (the feed's `timestamp`).
    public let date: Date
    /// All reported stations, in feed order.
    public let stations: [StationObservation]

    public init(date: Date, stations: [StationObservation]) {
        self.date = date
        self.stations = stations
    }

    /// Stations that currently report an air temperature, in feed order.
    public var stationsWithAirTemperature: [StationObservation] {
        self.stations.filter { $0.airTemperature != nil }
    }

    /// Stations that currently report a water temperature, in feed order.
    public var stationsWithWaterTemperature: [StationObservation] {
        self.stations.filter { $0.waterTemperature != nil }
    }

    /// Returns the station with the given name, or `nil` if there is none.
    ///
    /// Matching ignores case and surrounding whitespace. Station names are not unique in the feed, so when several
    /// stations share a name, the first one reporting an air temperature wins, otherwise the first match.
    public func station(named name: String) -> StationObservation? {
        let normalizedName = Self.normalize(name)
        guard !normalizedName.isEmpty else { return nil }

        let matches = self.stations.filter { Self.normalize($0.name) == normalizedName }
        return matches.first { $0.airTemperature != nil } ?? matches.first
    }

    /// Returns the first station with the given WMO code, or `nil` if there is none.
    ///
    /// Matching ignores surrounding whitespace. WMO codes are not unique in the feed, so the first match wins.
    public func station(wmoCode: String) -> StationObservation? {
        let trimmedCode = wmoCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCode.isEmpty else { return nil }

        return self.stations.first { $0.wmoCode == trimmedCode }
    }

    // MARK: - Private API -

    private static func normalize(_ name: String) -> String {
        name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }
}

// MARK: - Station Observation

/// The latest measurements from a single observation station.
///
/// Every measurement is optional: stations report different sets of values, and the feed leaves unreported values empty.
public struct StationObservation: Sendable, Equatable, Hashable {
    /// Station name, for example "Tallinn-Harku".
    public let name: String
    /// WMO station code, for example "26038". `nil` when the feed has no code (empty or all zeros).
    public let wmoCode: String?
    /// Station location. `nil` when the feed has no valid latitude and longitude.
    public let coordinates: StationCoordinates?
    /// Current weather phenomenon in English (for example "Light shower"), matching `WeatherPhenomenonIcon`.
    public let phenomenon: String?
    /// Visibility in kilometers.
    public let visibility: Double?
    /// Precipitation in millimeters.
    public let precipitation: Double?
    /// Air pressure in hectopascals.
    public let airPressure: Double?
    /// Relative humidity in percent.
    public let relativeHumidity: Double?
    /// Air temperature in degrees Celsius.
    public let airTemperature: Double?
    /// Direction the wind blows from, in degrees (0–360, where 0 and 360 are north).
    public let windDirection: Double?
    /// Average wind speed in meters per second.
    public let windSpeed: Double?
    /// Maximum wind speed (gusts) in meters per second.
    public let maximumWindSpeed: Double?
    /// Water level in centimeters.
    public let waterLevel: Double?
    /// Water level in centimeters in the EH2000 height system.
    public let waterLevelEH2000: Double?
    /// Water temperature in degrees Celsius.
    public let waterTemperature: Double?
    /// UV index.
    public let uvIndex: Double?
    /// Sunshine duration in minutes, accumulated since midnight.
    public let sunshineDuration: Double?
    /// Global solar radiation in watts per square meter (hourly average).
    public let globalRadiation: Double?

    public init(
        name: String,
        wmoCode: String? = nil,
        coordinates: StationCoordinates? = nil,
        phenomenon: String? = nil,
        visibility: Double? = nil,
        precipitation: Double? = nil,
        airPressure: Double? = nil,
        relativeHumidity: Double? = nil,
        airTemperature: Double? = nil,
        windDirection: Double? = nil,
        windSpeed: Double? = nil,
        maximumWindSpeed: Double? = nil,
        waterLevel: Double? = nil,
        waterLevelEH2000: Double? = nil,
        waterTemperature: Double? = nil,
        uvIndex: Double? = nil,
        sunshineDuration: Double? = nil,
        globalRadiation: Double? = nil
    ) {
        self.name = name
        self.wmoCode = wmoCode
        self.coordinates = coordinates
        self.phenomenon = phenomenon
        self.visibility = visibility
        self.precipitation = precipitation
        self.airPressure = airPressure
        self.relativeHumidity = relativeHumidity
        self.airTemperature = airTemperature
        self.windDirection = windDirection
        self.windSpeed = windSpeed
        self.maximumWindSpeed = maximumWindSpeed
        self.waterLevel = waterLevel
        self.waterLevelEH2000 = waterLevelEH2000
        self.waterTemperature = waterTemperature
        self.uvIndex = uvIndex
        self.sunshineDuration = sunshineDuration
        self.globalRadiation = globalRadiation
    }
}

// MARK: - Station Coordinates

/// Geographic location of an observation station in decimal degrees (WGS 84).
public struct StationCoordinates: Sendable, Equatable, Hashable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}
