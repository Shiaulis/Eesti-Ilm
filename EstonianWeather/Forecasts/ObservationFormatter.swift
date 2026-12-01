//
//  ObservationFormatter.swift
//  EstonianWeather
//

import Foundation
import WeatherCore

nonisolated enum CompassDirection: Int, CaseIterable, Equatable, Sendable {
    case north = 0
    case northeast = 1
    case east = 2
    case southeast = 3
    case south = 4
    case southwest = 5
    case west = 6
    case northwest = 7

    init?(degrees: Double) {
        guard degrees.isFinite else {
            return nil
        }

        let remainder = degrees.truncatingRemainder(dividingBy: 360)
        let normalized = remainder < 0 ? remainder + 360 : remainder
        let sector = Int(((normalized + 22.5) / 45.0).truncatingRemainder(dividingBy: 8))
        self.init(rawValue: sector)
    }

    var abbreviation: String {
        switch self {
        case .north:
            String(localized: "N", comment: "Compass direction abbreviation for north, shown next to wind speed.")
        case .northeast:
            String(localized: "NE", comment: "Compass direction abbreviation for northeast, shown next to wind speed.")
        case .east:
            String(localized: "E", comment: "Compass direction abbreviation for east, shown next to wind speed.")
        case .southeast:
            String(localized: "SE", comment: "Compass direction abbreviation for southeast, shown next to wind speed.")
        case .south:
            String(localized: "S", comment: "Compass direction abbreviation for south, shown next to wind speed.")
        case .southwest:
            String(localized: "SW", comment: "Compass direction abbreviation for southwest, shown next to wind speed.")
        case .west:
            String(localized: "W", comment: "Compass direction abbreviation for west, shown next to wind speed.")
        case .northwest:
            String(localized: "NW", comment: "Compass direction abbreviation for northwest, shown next to wind speed.")
        }
    }

    var accessibilityName: String {
        switch self {
        case .north:
            String(localized: "North", comment: "Full compass direction name for VoiceOver wind descriptions.")
        case .northeast:
            String(localized: "Northeast", comment: "Full compass direction name for VoiceOver wind descriptions.")
        case .east:
            String(localized: "East", comment: "Full compass direction name for VoiceOver wind descriptions.")
        case .southeast:
            String(localized: "Southeast", comment: "Full compass direction name for VoiceOver wind descriptions.")
        case .south:
            String(localized: "South", comment: "Full compass direction name for VoiceOver wind descriptions.")
        case .southwest:
            String(localized: "Southwest", comment: "Full compass direction name for VoiceOver wind descriptions.")
        case .west:
            String(localized: "West", comment: "Full compass direction name for VoiceOver wind descriptions.")
        case .northwest:
            String(localized: "Northwest", comment: "Full compass direction name for VoiceOver wind descriptions.")
        }
    }
}

nonisolated struct ObservationMetric: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case wind
        case humidity
        case pressure
        case visibility
        case precipitation
        case waterTemperature
    }

    let kind: Kind
    let symbolName: String
    let title: String
    let value: String
    let detail: String?
    let accessibilityValue: String
}

nonisolated enum ObservationFormatter {
    static func temperatureText(
        for temperature: Double,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let normalized = self.rounded(temperature, decimalPlaces: 1)
        let number = normalized.formatted(
            FloatingPointFormatStyle<Double>(locale: locale)
                .precision(.fractionLength(1))
                .grouping(.never)
        )
        return "\(number)°"
    }

    static func temperatureAccessibilityText(
        for temperature: Double,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let normalized = self.rounded(temperature, decimalPlaces: 1)
        return Measurement(value: normalized, unit: UnitTemperature.celsius).formatted(
            .measurement(
                width: .wide,
                usage: .asProvided,
                numberFormatStyle: .number.precision(.fractionLength(1)).grouping(.never)
            )
            .locale(locale)
        )
    }

    static func observationTimeText(
        for date: Date,
        now: Date = .now,
        locale: Locale = .autoupdatingCurrent,
        calendar: Calendar = .autoupdatingCurrent
    ) -> String {
        let timeText: String = if calendar.isDate(date, inSameDayAs: now) {
            date.formatted(
                Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                    .hour()
                    .minute()
            )
        }
        else {
            date.formatted(
                Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                    .month(.abbreviated)
                    .day()
                    .hour()
                    .minute()
            )
        }

        return String(
            localized: "Updated \(timeText)",
            comment: "Timestamp label in the current weather card showing when live observations were recorded. The placeholder is a formatted time (e.g. '14:00') or short date and time."
        )
    }

    static func compassDirection(for degrees: Double?) -> CompassDirection? {
        guard let degrees else {
            return nil
        }

        return CompassDirection(degrees: degrees)
    }

    static func windMetric(
        speed: Double?,
        maximumSpeed: Double?,
        direction: Double?,
        locale: Locale = .autoupdatingCurrent
    ) -> ObservationMetric? {
        let validSpeed = speed.flatMap { $0.isFinite ? self.rounded($0, decimalPlaces: 1) : nil }
        let validMaximumSpeed = maximumSpeed.flatMap { $0.isFinite ? self.rounded($0, decimalPlaces: 1) : nil }
        let compass = self.compassDirection(for: direction)

        let title = String(
            localized: "Wind",
            comment: "Metric label for wind speed and direction in the current weather card."
        )

        if let validSpeed {
            let speedText = self.compactDecimal(validSpeed, locale: locale)
            let value = if let compass {
                String(
                    localized: "\(speedText) m/s \(compass.abbreviation)",
                    comment: "Wind speed and compass direction in the current weather card. The first placeholder is the formatted speed number and the second is the compass direction abbreviation, e.g. '3.6 m/s SW'."
                )
            }
            else {
                String(
                    localized: "\(speedText) m/s",
                    comment: "Wind speed in meters per second in the current weather card. The placeholder is the formatted speed number, e.g. '3.6 m/s'."
                )
            }

            let gustsText: String? = if let validMaximumSpeed, validMaximumSpeed > validSpeed {
                self.compactDecimal(validMaximumSpeed, locale: locale)
            }
            else {
                nil
            }

            let detail = gustsText.map {
                String(
                    localized: "Gusts \($0) m/s",
                    comment: "Maximum wind gust speed in meters per second in the current weather card. The placeholder is the formatted gust speed number, e.g. 'Gusts 5.5 m/s'."
                )
            }

            let accessibilityValue: String = switch (compass, gustsText) {
            case let (compass?, gustsText?):
                String(
                    localized: "\(speedText) m/s, \(compass.accessibilityName), gusts \(gustsText) m/s",
                    comment: "VoiceOver description for wind with gusts in the current weather card. The placeholders are the formatted wind speed, the full compass direction name, and the formatted gust speed."
                )
            case let (compass?, nil):
                String(
                    localized: "\(speedText) m/s, \(compass.accessibilityName)",
                    comment: "VoiceOver description for wind in the current weather card. The first placeholder is the formatted speed number and the second is the full compass direction name."
                )
            case let (nil, gustsText?):
                String(
                    localized: "\(speedText) m/s, gusts \(gustsText) m/s",
                    comment: "VoiceOver description for wind with gusts in the current weather card. The first placeholder is the formatted wind speed and the second is the formatted gust speed."
                )
            case (nil, nil):
                value
            }

            return ObservationMetric(
                kind: .wind,
                symbolName: "wind",
                title: title,
                value: value,
                detail: detail,
                accessibilityValue: accessibilityValue
            )
        }

        if let validMaximumSpeed {
            let gustsText = self.compactDecimal(validMaximumSpeed, locale: locale)
            let value = String(
                localized: "Gusts \(gustsText) m/s",
                comment: "Maximum wind gust speed in meters per second in the current weather card. The placeholder is the formatted gust speed number, e.g. 'Gusts 5.5 m/s'."
            )
            let accessibilityValue: String = if let compass {
                String(
                    localized: "Gusts \(gustsText) m/s, \(compass.accessibilityName)",
                    comment: "VoiceOver description for wind gusts in the current weather card when average wind speed is unavailable. The first placeholder is the formatted gust speed and the second is the full compass direction name."
                )
            }
            else {
                value
            }

            return ObservationMetric(
                kind: .wind,
                symbolName: "wind",
                title: title,
                value: value,
                detail: compass?.abbreviation,
                accessibilityValue: accessibilityValue
            )
        }

        if let compass {
            return ObservationMetric(
                kind: .wind,
                symbolName: "wind",
                title: title,
                value: compass.abbreviation,
                detail: nil,
                accessibilityValue: compass.accessibilityName
            )
        }

        return nil
    }

    static func humidityText(
        for relativeHumidity: Double,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let roundedPercent = self.rounded(relativeHumidity, decimalPlaces: 0)
        return (roundedPercent / 100.0).formatted(
            FloatingPointFormatStyle<Double>.Percent(locale: locale)
                .precision(.fractionLength(0))
        )
    }

    static func airPressureText(
        for airPressure: Double,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let number = self.compactDecimal(airPressure, locale: locale)
        return String(
            localized: "\(number) hPa",
            comment: "Atmospheric air pressure value in hectopascals in the current weather card. The placeholder is the formatted pressure number, e.g. '1022.7 hPa'."
        )
    }

    static func visibilityText(
        for visibility: Double,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let number = self.compactDecimal(visibility, locale: locale)
        return String(
            localized: "\(number) km",
            comment: "Horizontal visibility distance in kilometers in the current weather card. The placeholder is the formatted distance number, e.g. '5 km'."
        )
    }

    static func precipitationText(
        for precipitation: Double,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let number = self.compactDecimal(precipitation, locale: locale)
        return String(
            localized: "\(number) mm",
            comment: "Measured precipitation amount in millimeters in the current weather card. The placeholder is the formatted precipitation number, e.g. '0.1 mm'."
        )
    }

    /// Builds the ordered list of compact secondary metrics for measurements reported by a station.
    static func metrics(
        for station: StationObservation,
        locale: Locale = .autoupdatingCurrent
    ) -> [ObservationMetric] {
        var result = [ObservationMetric]()

        if let wind = self.windMetric(
            speed: station.windSpeed,
            maximumSpeed: station.maximumWindSpeed,
            direction: station.windDirection,
            locale: locale
        ) {
            result.append(wind)
        }

        if let relativeHumidity = station.relativeHumidity, relativeHumidity.isFinite {
            let value = self.humidityText(for: relativeHumidity, locale: locale)
            result.append(
                ObservationMetric(
                    kind: .humidity,
                    symbolName: "humidity",
                    title: String(
                        localized: "Humidity",
                        comment: "Metric label for relative humidity percentage in the current weather card."
                    ),
                    value: value,
                    detail: nil,
                    accessibilityValue: value
                )
            )
        }

        if let airPressure = station.airPressure, airPressure.isFinite {
            let value = self.airPressureText(for: airPressure, locale: locale)
            result.append(
                ObservationMetric(
                    kind: .pressure,
                    symbolName: "barometer",
                    title: String(
                        localized: "Pressure",
                        comment: "Metric label for atmospheric air pressure in the current weather card."
                    ),
                    value: value,
                    detail: nil,
                    accessibilityValue: value
                )
            )
        }

        if let visibility = station.visibility, visibility.isFinite {
            let value = self.visibilityText(for: visibility, locale: locale)
            result.append(
                ObservationMetric(
                    kind: .visibility,
                    symbolName: "eye",
                    title: String(
                        localized: "Visibility",
                        comment: "Metric label for horizontal visibility distance in the current weather card."
                    ),
                    value: value,
                    detail: nil,
                    accessibilityValue: value
                )
            )
        }

        if let precipitation = station.precipitation, precipitation.isFinite {
            let value = self.precipitationText(for: precipitation, locale: locale)
            result.append(
                ObservationMetric(
                    kind: .precipitation,
                    symbolName: "drop",
                    title: String(
                        localized: "Precipitation",
                        comment: "Metric label for measured precipitation amount in the current weather card."
                    ),
                    value: value,
                    detail: nil,
                    accessibilityValue: value
                )
            )
        }

        if let waterTemperature = station.waterTemperature, waterTemperature.isFinite {
            result.append(
                ObservationMetric(
                    kind: .waterTemperature,
                    symbolName: "water.waves",
                    title: String(
                        localized: "Water",
                        comment: "Metric label for water temperature in the current weather card."
                    ),
                    value: self.temperatureText(for: waterTemperature, locale: locale),
                    detail: nil,
                    accessibilityValue: self.temperatureAccessibilityText(for: waterTemperature, locale: locale)
                )
            )
        }

        return result
    }

    // MARK: - Private

    private static func compactDecimal(_ value: Double, locale: Locale) -> String {
        let normalized = self.rounded(value, decimalPlaces: 1)
        return normalized.formatted(
            FloatingPointFormatStyle<Double>(locale: locale)
                .precision(.fractionLength(0 ... 1))
                .grouping(.never)
        )
    }

    private static func rounded(_ value: Double, decimalPlaces: Int) -> Double {
        let factor = pow(10.0, Double(decimalPlaces))
        let rounded = (value * factor).rounded() / factor
        return rounded == 0 ? 0 : rounded
    }
}
