//
//  ObservationServerModels.swift
//  WeatherCore
//

import Foundation
import SWXMLHash

// MARK: - Observations

struct Observations: XMLObjectDeserialization {
    let timestamp: TimeInterval
    let stations: [ObservationStation]

    enum CodingKeys: String, CodingKey {
        case timestamp
        case stations = "station"
    }

    static func deserialize(_ element: XMLIndexer) throws -> Observations {
        let rawTimestamp = element.element?
            .attribute(by: CodingKeys.timestamp.stringValue)?
            .text
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let rawTimestamp, let timestamp = TimeInterval(rawTimestamp), timestamp.isFinite else {
            throw ObservationsDecodingError.invalidTimestamp(rawTimestamp)
        }

        return try Self(
            timestamp: timestamp,
            stations: element[CodingKeys.stations.stringValue].all.map(ObservationStation.deserialize)
        )
    }
}

// MARK: - ObservationStation

/// A station exactly as the feed reports it. Every value is optional because the feed leaves unreported values empty.
struct ObservationStation: XMLObjectDeserialization {
    let name: String?
    let wmoCode: String?
    let longitude: Double?
    let latitude: Double?
    let phenomenon: String?
    let visibility: Double?
    let precipitations: Double?
    let airPressure: Double?
    let relativeHumidity: Double?
    let airTemperature: Double?
    let windDirection: Double?
    let windSpeed: Double?
    let windSpeedMax: Double?
    let waterLevel: Double?
    let waterLevelEH2000: Double?
    let waterTemperature: Double?
    let uvIndex: Double?
    let sunshineDuration: Double?
    let globalRadiation: Double?

    enum CodingKeys: String, CodingKey {
        case name, longitude, latitude, phenomenon, visibility, precipitations
        case wmoCode = "wmocode"
        case airPressure = "airpressure"
        case relativeHumidity = "relativehumidity"
        case airTemperature = "airtemperature"
        case windDirection = "winddirection"
        case windSpeed = "windspeed"
        case windSpeedMax = "windspeedmax"
        case waterLevel = "waterlevel"
        case waterLevelEH2000 = "waterlevel_eh2000"
        case waterTemperature = "watertemperature"
        case uvIndex = "uvindex"
        case sunshineDuration = "sunshineduration"
        case globalRadiation = "globalradiation"
    }

    static func deserialize(_ element: XMLIndexer) throws -> ObservationStation {
        Self(
            name: element.optionalText(for: CodingKeys.name),
            wmoCode: element.optionalText(for: CodingKeys.wmoCode),
            longitude: element.optionalNumber(for: CodingKeys.longitude),
            latitude: element.optionalNumber(for: CodingKeys.latitude),
            phenomenon: element.optionalText(for: CodingKeys.phenomenon),
            visibility: element.optionalNumber(for: CodingKeys.visibility),
            precipitations: element.optionalNumber(for: CodingKeys.precipitations),
            airPressure: element.optionalNumber(for: CodingKeys.airPressure),
            relativeHumidity: element.optionalNumber(for: CodingKeys.relativeHumidity),
            airTemperature: element.optionalNumber(for: CodingKeys.airTemperature),
            windDirection: element.optionalNumber(for: CodingKeys.windDirection),
            windSpeed: element.optionalNumber(for: CodingKeys.windSpeed),
            windSpeedMax: element.optionalNumber(for: CodingKeys.windSpeedMax),
            waterLevel: element.optionalNumber(for: CodingKeys.waterLevel),
            waterLevelEH2000: element.optionalNumber(for: CodingKeys.waterLevelEH2000),
            waterTemperature: element.optionalNumber(for: CodingKeys.waterTemperature),
            uvIndex: element.optionalNumber(for: CodingKeys.uvIndex),
            sunshineDuration: element.optionalNumber(for: CodingKeys.sunshineDuration),
            globalRadiation: element.optionalNumber(for: CodingKeys.globalRadiation)
        )
    }
}

// MARK: - Errors

enum ObservationsDecodingError: Error, Equatable {
    /// The `<observations>` root element is missing.
    case missingObservations
    /// The `timestamp` attribute is missing or is not a Unix timestamp in seconds.
    case invalidTimestamp(String?)
}

// MARK: - XMLIndexer Helpers

private extension XMLIndexer {
    /// Trimmed text of the child element, or `nil` when the element is missing or empty.
    func optionalText(for key: some CodingKey) -> String? {
        guard let text = self[key.stringValue].element?.text.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty
        else {
            return nil
        }

        return text
    }

    /// Numeric value of the child element, or `nil` when the element is missing, empty, or not a finite number.
    ///
    /// Unreadable values become `nil` instead of throwing, so one bad measurement doesn't drop the whole feed.
    func optionalNumber(for key: some CodingKey) -> Double? {
        guard let text = self.optionalText(for: key), let value = Double(text), value.isFinite else {
            return nil
        }

        return value
    }
}
