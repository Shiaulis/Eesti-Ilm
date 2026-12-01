//
//  ObservationFormatterTests.swift
//  EstonianWeatherTests
//

@testable import EstonianWeather
import Foundation
import Testing
import WeatherCore

struct ObservationFormatterTests {

    // MARK: - Temperature Tests

    @Test func temperatureTextFormatsInEnglishAndEstonianLocales() {
        let english = Locale(identifier: "en_US")
        let estonian = Locale(identifier: "et_EE")

        #expect(ObservationFormatter.temperatureText(for: 3.1, locale: english) == "3.1°")
        #expect(ObservationFormatter.temperatureText(for: 2.0, locale: english) == "2.0°")
        #expect(ObservationFormatter.temperatureText(for: -3.4, locale: english) == "-3.4°")

        #expect(ObservationFormatter.temperatureText(for: 3.1, locale: estonian) == "3,1°")
        #expect(ObservationFormatter.temperatureText(for: -3.4, locale: estonian) == "\u{2212}3,4°")
    }

    @Test func temperatureTextNormalizesNegativeZero() {
        let english = Locale(identifier: "en_US")

        #expect(ObservationFormatter.temperatureText(for: -0.0, locale: english) == "0.0°")
        #expect(ObservationFormatter.temperatureText(for: -0.04, locale: english) == "0.0°")
    }

    @Test func temperatureAccessibilityTextIncludesCelsiusUnit() {
        let text = ObservationFormatter.temperatureAccessibilityText(for: 3.1, locale: Locale(identifier: "en_US"))

        #expect(text.contains("3.1"))
        #expect(text.localizedCaseInsensitiveContains("celsius"))
    }

    // MARK: - Compass Direction Tests

    @Test(arguments: [
        (0.0, CompassDirection.north),
        (22.4, CompassDirection.north),
        (22.5, CompassDirection.northeast),
        (45.0, CompassDirection.northeast),
        (90.0, CompassDirection.east),
        (135.0, CompassDirection.southeast),
        (180.0, CompassDirection.south),
        (214.0, CompassDirection.southwest),
        (225.0, CompassDirection.southwest),
        (270.0, CompassDirection.west),
        (315.0, CompassDirection.northwest),
        (337.4, CompassDirection.northwest),
        (337.5, CompassDirection.north),
        (360.0, CompassDirection.north),
        (-90.0, CompassDirection.west),
        (450.0, CompassDirection.east),
    ])
    func compassDirectionMapsDegreesAcrossAllSectors(degrees: Double, expected: CompassDirection) {
        #expect(ObservationFormatter.compassDirection(for: degrees) == expected)
    }

    @Test func compassDirectionReturnsNilForMissingOrNonFiniteValues() {
        #expect(ObservationFormatter.compassDirection(for: nil) == nil)
        #expect(ObservationFormatter.compassDirection(for: .nan) == nil)
        #expect(ObservationFormatter.compassDirection(for: .infinity) == nil)
    }

    // MARK: - Wind Tests

    @Test func windMetricFormatsSpeedGustsAndCompassDirection() throws {
        let locale = Locale(identifier: "en_US")
        let metric = try #require(
            ObservationFormatter.windMetric(
                speed: 3.6,
                maximumSpeed: 5.5,
                direction: 214,
                locale: locale
            )
        )

        #expect(metric.kind == .wind)
        #expect(metric.symbolName == "wind")
        #expect(metric.value == String(localized: "3.6 m/s \(CompassDirection.southwest.abbreviation)"))
        #expect(metric.detail == String(localized: "Gusts 5.5 m/s"))
        #expect(
            metric.accessibilityValue
                == String(localized: "3.6 m/s, \(CompassDirection.southwest.accessibilityName), gusts 5.5 m/s")
        )
    }

    @Test func windMetricOmitsGustsWhenNotGreaterThanWindSpeed() throws {
        let locale = Locale(identifier: "en_US")
        let metric = try #require(
            ObservationFormatter.windMetric(
                speed: 5.0,
                maximumSpeed: 5.0,
                direction: 90,
                locale: locale
            )
        )

        #expect(metric.value == String(localized: "5 m/s \(CompassDirection.east.abbreviation)"))
        #expect(metric.detail == nil)
    }

    @Test func windMetricHandlesPartialAndMissingWindValues() throws {
        let locale = Locale(identifier: "en_US")

        let speedOnly = try #require(
            ObservationFormatter.windMetric(speed: 4.2, maximumSpeed: nil, direction: nil, locale: locale)
        )
        #expect(speedOnly.value == String(localized: "4.2 m/s"))
        #expect(speedOnly.detail == nil)

        let gustsWithDirection = try #require(
            ObservationFormatter.windMetric(speed: nil, maximumSpeed: 9.1, direction: 0, locale: locale)
        )
        #expect(gustsWithDirection.value == String(localized: "Gusts 9.1 m/s"))
        #expect(gustsWithDirection.detail == CompassDirection.north.abbreviation)

        let directionOnly = try #require(
            ObservationFormatter.windMetric(speed: nil, maximumSpeed: nil, direction: 270, locale: locale)
        )
        #expect(directionOnly.value == CompassDirection.west.abbreviation)
        #expect(directionOnly.accessibilityValue == CompassDirection.west.accessibilityName)

        #expect(ObservationFormatter.windMetric(speed: nil, maximumSpeed: nil, direction: nil, locale: locale) == nil)
    }

    // MARK: - Secondary Metrics Tests

    @Test func metricsIncludesAllAvailableMeasurementsInOrder() {
        let station = StationObservation(
            name: "Pärnu",
            phenomenon: "Light rain",
            visibility: 2,
            precipitation: 0.1,
            airPressure: 1025,
            relativeHumidity: 97.4,
            airTemperature: 2.5,
            windDirection: 176,
            windSpeed: 6.5,
            maximumWindSpeed: 10.6,
            waterTemperature: 0.7
        )

        let metrics = ObservationFormatter.metrics(for: station, locale: Locale(identifier: "en_US"))

        #expect(metrics.map(\.kind) == [
            .wind,
            .humidity,
            .pressure,
            .visibility,
            .precipitation,
            .waterTemperature,
        ])
        #expect(metrics[1].value == "97%")
        #expect(metrics[2].value == String(localized: "1025 hPa"))
        #expect(metrics[3].value == String(localized: "2 km"))
        #expect(metrics[4].value == String(localized: "0.1 mm"))
        #expect(metrics[5].value == "0.7°")
    }

    @Test func metricsOmitsMissingMeasurementsAndUsesLocaleDecimals() {
        let station = StationObservation(
            name: "Pirita",
            airPressure: 1022.7,
            airTemperature: 3.2,
            windDirection: 204,
            windSpeed: 5.8,
            maximumWindSpeed: 8.1,
            waterTemperature: 3.3
        )

        let metrics = ObservationFormatter.metrics(for: station, locale: Locale(identifier: "et_EE"))

        #expect(metrics.map(\.kind) == [.wind, .pressure, .waterTemperature])
        #expect(metrics[0].value.contains("5,8"))
        #expect(metrics[0].detail?.contains("8,1") == true)
        #expect(metrics[1].value == String(localized: "1022,7 hPa"))
        #expect(metrics[2].value == "3,3°")
    }

    @Test func metricsIsEmptyWhenStationReportsOnlyAirTemperature() {
        let station = StationObservation(name: "Minimal", airTemperature: 4.0)

        #expect(ObservationFormatter.metrics(for: station, locale: Locale(identifier: "en_US")).isEmpty)
    }

    // MARK: - Observation Time Tests

    @Test func observationTimeTextShowsTimeOnlyForSameDayAndDateTimeForEarlierDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 2 * 3600))
        let locale = Locale(identifier: "en_GB")

        let now = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 14, minute: 15))
        )
        let sameDayObservation = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 14, minute: 0))
        )
        let previousDayObservation = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 23, minute: 45))
        )

        let sameDayText = ObservationFormatter.observationTimeText(
            for: sameDayObservation,
            now: now,
            locale: locale,
            calendar: calendar
        )
        let previousDayText = ObservationFormatter.observationTimeText(
            for: previousDayObservation,
            now: now,
            locale: locale,
            calendar: calendar
        )

        #expect(sameDayText == String(localized: "Updated 14:00"))
        #expect(previousDayText.contains("Nov"))
        #expect(previousDayText.contains("30"))
        #expect(previousDayText.contains("23:45"))
    }
}
