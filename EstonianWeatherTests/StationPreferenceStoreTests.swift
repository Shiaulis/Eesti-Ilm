//
//  StationPreferenceStoreTests.swift
//  EstonianWeatherTests
//

@testable import EstonianWeather
import Foundation
import Testing
import WeatherCore

@MainActor
final class StationPreferenceStoreTests {
    private let suiteName: String
    private let userDefaults: UserDefaults

    init() throws {
        self.suiteName = "com.shiaulis.EstonianWeatherTests.StationPreferenceStore.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: self.suiteName))
        defaults.removePersistentDomain(forName: self.suiteName)
        self.userDefaults = defaults
    }

    deinit {
        UserDefaults(suiteName: self.suiteName)?.removePersistentDomain(forName: self.suiteName)
    }

    // MARK: - Persistence Tests

    @Test func defaultsToTallinnHarkuOnFirstLaunch() {
        let store = UserDefaultsStationPreferenceStore(userDefaults: self.userDefaults)

        #expect(store.selectedStationName == "Tallinn-Harku")
    }

    @Test func persistsSelectedStationAcrossInstances() {
        let firstStore = UserDefaultsStationPreferenceStore(userDefaults: self.userDefaults)
        firstStore.selectedStationName = "Tartu-Tõravere"

        let secondStore = UserDefaultsStationPreferenceStore(userDefaults: self.userDefaults)
        #expect(secondStore.selectedStationName == "Tartu-Tõravere")
        #expect(
            self.userDefaults.string(forKey: UserDefaultsStationPreferenceStore.DefaultsKey.selectedStationName)
                == "Tartu-Tõravere"
        )
    }

    @Test func trimsWhitespaceAndResetsBlankValuesToDefault() {
        let store = UserDefaultsStationPreferenceStore(userDefaults: self.userDefaults)
        store.selectedStationName = "  Pärnu \n"

        #expect(store.selectedStationName == "Pärnu")

        store.selectedStationName = "   "

        #expect(store.selectedStationName == "Tallinn-Harku")
        #expect(
            self.userDefaults.string(forKey: UserDefaultsStationPreferenceStore.DefaultsKey.selectedStationName) == nil
        )
    }

    @Test func treatsStoredBlankStringAsDefault() {
        self.userDefaults.set("   ", forKey: UserDefaultsStationPreferenceStore.DefaultsKey.selectedStationName)
        let store = UserDefaultsStationPreferenceStore(userDefaults: self.userDefaults)

        #expect(store.selectedStationName == "Tallinn-Harku")
    }

    // MARK: - Station Resolution Tests

    @Test func resolvesPreferredStationWhenAvailableWithAirTemperature() {
        let snapshot = ObservationSnapshot(
            date: Date(timeIntervalSince1970: 1_796_124_818),
            stations: [
                StationObservation(name: "Tallinn-Harku", airTemperature: 3.1),
                StationObservation(name: "Pärnu", airTemperature: 2.5),
            ]
        )

        let resolved = ObservationStationSelector.resolveStation(in: snapshot, preferredName: "  pärnu ")

        #expect(resolved?.name == "Pärnu")
    }

    @Test func fallsBackToTallinnHarkuWhenPreferredStationIsMissing() {
        let snapshot = ObservationSnapshot(
            date: Date(timeIntervalSince1970: 1_796_124_818),
            stations: [
                StationObservation(name: "Kuressaare linn", airTemperature: 4.0),
                StationObservation(name: "Tallinn-Harku", airTemperature: 3.1),
            ]
        )

        let resolved = ObservationStationSelector.resolveStation(in: snapshot, preferredName: "Removed Station")

        #expect(resolved?.name == "Tallinn-Harku")
    }

    @Test func fallsBackToTallinnHarkuWhenPreferredStationLacksAirTemperature() {
        let snapshot = ObservationSnapshot(
            date: Date(timeIntervalSince1970: 1_796_124_818),
            stations: [
                StationObservation(name: "Pirita", waterTemperature: 3.3),
                StationObservation(name: "Tallinn-Harku", airTemperature: 3.1),
            ]
        )

        let resolved = ObservationStationSelector.resolveStation(in: snapshot, preferredName: "Pirita")

        #expect(resolved?.name == "Tallinn-Harku")
    }

    @Test func fallsBackToFirstAirTemperatureStationWhenPreferredAndDefaultAreMissing() {
        let snapshot = ObservationSnapshot(
            date: Date(timeIntervalSince1970: 1_796_124_818),
            stations: [
                StationObservation(name: "Water Only", waterTemperature: 4.5),
                StationObservation(name: "Võru", airTemperature: 1.2),
                StationObservation(name: "Narva", airTemperature: 0.8),
            ]
        )

        let resolved = ObservationStationSelector.resolveStation(in: snapshot, preferredName: "Missing")

        #expect(resolved?.name == "Võru")
    }

    @Test func fallsBackToStationWithoutAirTemperatureWhenNoStationReportsAirTemperature() {
        let snapshot = ObservationSnapshot(
            date: Date(timeIntervalSince1970: 1_796_124_818),
            stations: [
                StationObservation(name: "Pirita", waterTemperature: 3.3),
                StationObservation(name: "Tallinn-Harku", windSpeed: 4.0),
            ]
        )

        let preferred = ObservationStationSelector.resolveStation(in: snapshot, preferredName: "Pirita")
        let fallback = ObservationStationSelector.resolveStation(in: snapshot, preferredName: "Missing")

        #expect(preferred?.name == "Pirita")
        #expect(fallback?.name == "Tallinn-Harku")
    }

    @Test func returnsNilForEmptySnapshot() {
        let snapshot = ObservationSnapshot(date: Date(timeIntervalSince1970: 1_796_124_818), stations: [])

        #expect(ObservationStationSelector.resolveStation(in: snapshot, preferredName: "Tallinn-Harku") == nil)
    }

    // MARK: - Selectable & Filtering Tests

    @Test func selectableStationsFiltersToAirTemperatureDeduplicatesAndSorts() {
        let snapshot = ObservationSnapshot(
            date: Date(timeIntervalSince1970: 1_796_124_818),
            stations: [
                StationObservation(name: "Tallinn-Harku", airTemperature: 3.1),
                StationObservation(name: "Water Only", waterTemperature: 5.0),
                StationObservation(name: "Kuressaare linn", airTemperature: 4.2),
                StationObservation(name: "Pärnu", airTemperature: 2.5),
                StationObservation(name: "Pärnu", airTemperature: 2.8),
            ]
        )

        let selectable = ObservationStationSelector.selectableStations(
            in: snapshot,
            locale: Locale(identifier: "en_US")
        )

        #expect(selectable.map(\.name) == ["Kuressaare linn", "Pärnu", "Tallinn-Harku"])
        #expect(selectable[1].airTemperature == 2.5)
    }

    @Test func filterStationsIgnoresCaseAndDiacritics() {
        let stations = [
            StationObservation(name: "Kuressaare linn", airTemperature: 4.2),
            StationObservation(name: "Pärnu", airTemperature: 2.5),
            StationObservation(name: "Tallinn-Harku", airTemperature: 3.1),
            StationObservation(name: "Tartu-Tõravere", airTemperature: 1.9),
        ]
        let locale = Locale(identifier: "et_EE")

        #expect(ObservationStationSelector.filterStations(stations, matching: "   ", locale: locale).count == 4)
        #expect(
            ObservationStationSelector.filterStations(stations, matching: "parnu", locale: locale).map(\.name)
                == ["Pärnu"]
        )
        #expect(
            ObservationStationSelector.filterStations(stations, matching: "TORAVERE", locale: locale).map(\.name)
                == ["Tartu-Tõravere"]
        )
        #expect(ObservationStationSelector.filterStations(stations, matching: "Riga", locale: locale).isEmpty)
    }
}
