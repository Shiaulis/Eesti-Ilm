//
//  ForecastListViewModelTests.swift
//  EstonianWeatherTests
//

@testable import EstonianWeather
import Foundation
import Testing
import WeatherCore

struct ForecastListViewModelTests {
    private enum TestError: LocalizedError {
        case networkUnavailable
        case observationsUnavailable

        var errorDescription: String? {
            switch self {
            case .networkUnavailable:
                "Network unavailable"
            case .observationsUnavailable:
                "Observations unavailable"
            }
        }
    }

    @Test
    @MainActor
    func initialStateIsLoading() {
        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in [] },
            fetchObservations: { self.makeSampleObservations() },
            stationStore: InMemoryStationPreferenceStore()
        )

        guard case .loading = viewModel.state else {
            Issue.record("Expected initial state to be .loading")
            return
        }
    }

    @Test
    @MainActor
    func loadIfNeededFetchesForecastsUsingProvidedLanguage() async {
        let expectedForecast = self.makeSampleForecast()
        let expectedObservations = self.makeSampleObservations()
        var requestedLanguages = [WeatherLanguage]()

        let viewModel = ForecastListViewModel(
            languageProvider: { .estonian },
            fetchForecasts: { language in
                requestedLanguages.append(language)
                return [expectedForecast]
            },
            fetchObservations: { expectedObservations },
            stationStore: InMemoryStationPreferenceStore()
        )

        await viewModel.loadIfNeeded()

        #expect(requestedLanguages == [.estonian])

        guard case let .loaded(forecasts, observations) = viewModel.state else {
            Issue.record("Expected state to be .loaded")
            return
        }

        #expect(forecasts.count == 1)
        #expect(forecasts.first?.id == expectedForecast.id)
        #expect(observations == expectedObservations)
        #expect(viewModel.currentObservation?.station.name == "Tallinn-Harku")
    }

    @Test
    @MainActor
    func loadIfNeededDoesNotRefetchOnceLoaded() async {
        var forecastFetchCount = 0
        var observationFetchCount = 0

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in
                forecastFetchCount += 1
                return [self.makeSampleForecast()]
            },
            fetchObservations: {
                observationFetchCount += 1
                return self.makeSampleObservations()
            },
            stationStore: InMemoryStationPreferenceStore()
        )

        await viewModel.loadIfNeeded()
        await viewModel.loadIfNeeded()

        #expect(forecastFetchCount == 1)
        #expect(observationFetchCount == 1)
    }

    @Test
    @MainActor
    func refreshTransitionsToFailedOnErrorAndRecoversOnRetry() async {
        var shouldFail = true
        var fetchCount = 0
        let recoveredForecast = self.makeSampleForecast()

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in
                fetchCount += 1
                if shouldFail {
                    throw TestError.networkUnavailable
                }
                return [recoveredForecast]
            },
            fetchObservations: {
                if shouldFail {
                    throw TestError.observationsUnavailable
                }
                return self.makeSampleObservations()
            },
            stationStore: InMemoryStationPreferenceStore()
        )

        await viewModel.loadIfNeeded()

        guard case let .failed(errorMessage) = viewModel.state else {
            Issue.record("Expected state to be .failed")
            return
        }

        #expect(errorMessage == "Network unavailable")

        // loadIfNeeded should not automatically retry a failed state
        await viewModel.loadIfNeeded()
        #expect(fetchCount == 1)

        // Explicit refresh (retry / pull-to-refresh) should recover
        shouldFail = false
        await viewModel.refresh()

        #expect(fetchCount == 2)
        guard case let .loaded(forecasts, observations) = viewModel.state else {
            Issue.record("Expected state to recover to .loaded")
            return
        }

        #expect(forecasts.count == 1)
        #expect(forecasts.first?.id == recoveredForecast.id)
        #expect(observations != nil)
    }

    @Test
    @MainActor
    func refreshFetchesForecastsAndObservationsConcurrently() async {
        let forecastGate = Gate()
        let observationGate = Gate()
        var forecastsStarted = false
        var observationsStarted = false

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in
                forecastsStarted = true
                await forecastGate.wait()
                return [self.makeSampleForecast()]
            },
            fetchObservations: {
                observationsStarted = true
                await observationGate.wait()
                return self.makeSampleObservations()
            },
            stationStore: InMemoryStationPreferenceStore()
        )

        let refreshTask = Task { @MainActor in
            await viewModel.refresh()
        }

        while !forecastsStarted || !observationsStarted {
            await Task.yield()
        }

        // Both fetches are in flight simultaneously before either gate opens.
        #expect(forecastsStarted)
        #expect(observationsStarted)

        forecastGate.open()
        observationGate.open()
        await refreshTask.value

        guard case let .loaded(forecasts, observations) = viewModel.state else {
            Issue.record("Expected state to be .loaded")
            return
        }

        #expect(forecasts.count == 1)
        #expect(observations?.stations.count == 2)
    }

    @Test
    @MainActor
    func forecastsStillLoadWhenObservationsFail() async {
        let expectedForecast = self.makeSampleForecast()

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in [expectedForecast] },
            fetchObservations: { throw TestError.observationsUnavailable },
            stationStore: InMemoryStationPreferenceStore()
        )

        await viewModel.loadIfNeeded()

        guard case let .loaded(forecasts, observations) = viewModel.state else {
            Issue.record("Expected forecasts to load even when observations fail")
            return
        }

        #expect(forecasts.map(\.id) == [expectedForecast.id])
        #expect(observations == nil)
        #expect(viewModel.currentObservation == nil)
        #expect(viewModel.selectableStations().isEmpty)
    }

    @Test
    @MainActor
    func observationsStillLoadWhenForecastsFail() async {
        let expectedObservations = self.makeSampleObservations()

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in throw TestError.networkUnavailable },
            fetchObservations: { expectedObservations },
            stationStore: InMemoryStationPreferenceStore()
        )

        await viewModel.loadIfNeeded()

        guard case let .loaded(forecasts, observations) = viewModel.state else {
            Issue.record("Expected observations to load even when forecasts fail")
            return
        }

        #expect(forecasts.isEmpty)
        #expect(observations == expectedObservations)
        #expect(viewModel.currentObservation?.station.name == "Tallinn-Harku")
    }

    @Test
    @MainActor
    func failsWhenForecastsFailAndObservationsContainNoStations() async {
        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in throw TestError.networkUnavailable },
            fetchObservations: { ObservationSnapshot(date: Date(timeIntervalSince1970: 1_796_124_818), stations: []) },
            stationStore: InMemoryStationPreferenceStore()
        )

        await viewModel.loadIfNeeded()

        guard case let .failed(message) = viewModel.state else {
            Issue.record("Expected .failed when forecasts fail and observations have no stations")
            return
        }

        #expect(message == "Network unavailable")
    }

    @Test
    @MainActor
    func selectStationPersistsPreferenceAndUpdatesCurrentObservationWithoutRefetching() async {
        let store = InMemoryStationPreferenceStore()
        var observationFetchCount = 0

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in [self.makeSampleForecast()] },
            fetchObservations: {
                observationFetchCount += 1
                return self.makeSampleObservations()
            },
            stationStore: store
        )

        await viewModel.loadIfNeeded()
        #expect(viewModel.currentObservation?.station.name == "Tallinn-Harku")

        viewModel.selectStation(named: "Pärnu")

        #expect(store.selectedStationName == "Pärnu")
        #expect(viewModel.selectedStationName == "Pärnu")
        #expect(viewModel.currentObservation?.station.name == "Pärnu")
        #expect(observationFetchCount == 1)
    }

    @Test
    @MainActor
    func fallsBackToTallinnHarkuWithoutOverwritingMissingSavedStation() async {
        let store = InMemoryStationPreferenceStore(selectedStationName: "Temporary Offline Station")

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in [self.makeSampleForecast()] },
            fetchObservations: { self.makeSampleObservations() },
            stationStore: store
        )

        await viewModel.loadIfNeeded()

        #expect(viewModel.currentObservation?.station.name == "Tallinn-Harku")
        #expect(store.selectedStationName == "Temporary Offline Station")
    }

    @Test
    @MainActor
    func cancelledCallerDoesNotLeaveOverlappingLoadStuck() async {
        let gate = Gate()
        var fetchCount = 0

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in
                fetchCount += 1
                await gate.wait()
                try Task.checkCancellation()
                return [self.makeSampleForecast()]
            },
            fetchObservations: { self.makeSampleObservations() },
            stationStore: InMemoryStationPreferenceStore()
        )

        let first = Task { @MainActor in
            await viewModel.loadIfNeeded()
        }
        while fetchCount == 0 {
            await Task.yield()
        }

        // The view disappears (cancelling its task) and reappears while the fetch is still running.
        first.cancel()
        let second = Task { @MainActor in
            await viewModel.loadIfNeeded()
        }
        await Task.yield()

        gate.open()
        await first.value
        await second.value

        #expect(fetchCount == 1)
        guard case .loaded = viewModel.state else {
            Issue.record("Expected state to be .loaded after overlapping cancelled load")
            return
        }
    }

    @Test
    @MainActor
    func refreshReplacesLoadedForecasts() async {
        let firstForecast = self.makeSampleForecast()
        let secondForecast = self.makeSampleForecast()
        var responses: [[ForecastConfiguration]] = [[firstForecast], [secondForecast]]

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in
                responses.removeFirst()
            },
            fetchObservations: { self.makeSampleObservations() },
            stationStore: InMemoryStationPreferenceStore()
        )

        await viewModel.loadIfNeeded()
        await viewModel.refresh()

        guard case let .loaded(forecasts, _) = viewModel.state else {
            Issue.record("Expected state to be .loaded")
            return
        }

        #expect(forecasts.first?.id == secondForecast.id)
    }

    @Test
    @MainActor
    func concurrentRefreshCallsAreCoalesced() async {
        var forecastFetchCount = 0
        var observationFetchCount = 0
        let sampleForecast = self.makeSampleForecast()

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in
                forecastFetchCount += 1
                try await Task.sleep(for: .milliseconds(50))
                return [sampleForecast]
            },
            fetchObservations: {
                observationFetchCount += 1
                return self.makeSampleObservations()
            },
            stationStore: InMemoryStationPreferenceStore()
        )

        async let firstRefresh: Void = viewModel.refresh()
        async let secondRefresh: Void = viewModel.refresh()
        _ = await (firstRefresh, secondRefresh)

        #expect(forecastFetchCount == 1)
        #expect(observationFetchCount == 1)
    }

    @Test
    @MainActor
    func significantTimeChangeRefreshesForecasts() async {
        let firstForecast = self.makeSampleForecast()
        let secondForecast = self.makeSampleForecast()
        var responses: [[ForecastConfiguration]] = [[firstForecast], [secondForecast]]
        var fetchCount = 0
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self)
        defer { continuation.finish() }

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in
                fetchCount += 1
                return responses.removeFirst()
            },
            fetchObservations: { self.makeSampleObservations() },
            stationStore: InMemoryStationPreferenceStore(),
            significantTimeChanges: stream
        )

        await viewModel.loadIfNeeded()
        #expect(fetchCount == 1)

        continuation.yield()
        while case let .loaded(forecasts, _) = viewModel.state, forecasts.first?.id != secondForecast.id {
            await Task.yield()
        }

        #expect(fetchCount == 2)
        guard case let .loaded(forecasts, _) = viewModel.state else {
            Issue.record("Expected state to be .loaded")
            return
        }

        #expect(forecasts.first?.id == secondForecast.id)
    }

    @Test
    @MainActor
    func significantTimeChangeCoalescesWithInFlightLoad() async {
        let gate = Gate()
        var fetchCount = 0
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self)
        defer { continuation.finish() }

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in
                fetchCount += 1
                await gate.wait()
                return [self.makeSampleForecast()]
            },
            fetchObservations: { self.makeSampleObservations() },
            stationStore: InMemoryStationPreferenceStore(),
            significantTimeChanges: stream
        )

        let loadTask = Task { @MainActor in
            await viewModel.loadIfNeeded()
        }
        while fetchCount == 0 {
            await Task.yield()
        }

        continuation.yield()
        await Task.yield()

        gate.open()
        await loadTask.value

        #expect(fetchCount == 1)
    }

    @Test
    @MainActor
    func refreshIfStaleDoesNothingBeforeInitialLoad() async {
        var fetchCount = 0
        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in
                fetchCount += 1
                return [self.makeSampleForecast()]
            },
            fetchObservations: { self.makeSampleObservations() },
            stationStore: InMemoryStationPreferenceStore()
        )

        await viewModel.refreshIfStale()

        #expect(fetchCount == 0)
        guard case .loading = viewModel.state else {
            Issue.record("Expected state to remain .loading")
            return
        }
    }

    @Test
    @MainActor
    func refreshIfStaleDoesNotRefetchOnSameCalendarDay() async {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        var currentDate = Date(timeIntervalSince1970: 1_764_064_800) // 2025-11-25 10:00:00 UTC
        var fetchCount = 0

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in
                fetchCount += 1
                return [self.makeSampleForecast()]
            },
            fetchObservations: { self.makeSampleObservations() },
            stationStore: InMemoryStationPreferenceStore(),
            now: { currentDate },
            calendar: calendar
        )

        await viewModel.loadIfNeeded()
        #expect(fetchCount == 1)

        currentDate = Date(timeIntervalSince1970: 1_764_115_140) // 2025-11-25 23:59:00 UTC
        await viewModel.refreshIfStale()

        #expect(fetchCount == 1)
    }

    @Test
    @MainActor
    func refreshIfStaleRefreshesForecastsAndObservationsOnLaterCalendarDay() async {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        var currentDate = Date(timeIntervalSince1970: 1_764_114_600) // 2025-11-25 23:50:00 UTC
        let firstForecast = self.makeSampleForecast()
        let secondForecast = self.makeSampleForecast()
        var responses: [[ForecastConfiguration]] = [[firstForecast], [secondForecast]]
        var forecastFetchCount = 0
        var observationFetchCount = 0

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in
                forecastFetchCount += 1
                return responses.removeFirst()
            },
            fetchObservations: {
                observationFetchCount += 1
                return self.makeSampleObservations()
            },
            stationStore: InMemoryStationPreferenceStore(),
            now: { currentDate },
            calendar: calendar
        )

        await viewModel.loadIfNeeded()
        #expect(forecastFetchCount == 1)
        #expect(observationFetchCount == 1)

        currentDate = Date(timeIntervalSince1970: 1_764_115_500) // 2025-11-26 00:05:00 UTC
        await viewModel.refreshIfStale()

        #expect(forecastFetchCount == 2)
        #expect(observationFetchCount == 2)
        guard case let .loaded(forecasts, _) = viewModel.state else {
            Issue.record("Expected state to be .loaded")
            return
        }

        #expect(forecasts.first?.id == secondForecast.id)

        // Subsequent active check on the same day should not refetch again.
        currentDate = Date(timeIntervalSince1970: 1_764_144_000) // 2025-11-26 08:00:00 UTC
        await viewModel.refreshIfStale()
        #expect(forecastFetchCount == 2)
        #expect(observationFetchCount == 2)
    }

    @Test
    @MainActor
    func refreshRecordsRequestStartDateAcrossMidnight() async {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        var currentDate = Date(timeIntervalSince1970: 1_764_115_195) // 2025-11-25 23:59:55 UTC
        let gate = Gate()
        var fetchCount = 0

        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in
                fetchCount += 1
                if fetchCount == 1 {
                    await gate.wait()
                }
                return [self.makeSampleForecast()]
            },
            fetchObservations: { self.makeSampleObservations() },
            stationStore: InMemoryStationPreferenceStore(),
            now: { currentDate },
            calendar: calendar
        )

        let loadTask = Task { @MainActor in
            await viewModel.loadIfNeeded()
        }
        while fetchCount == 0 {
            await Task.yield()
        }

        // Midnight passes while the initial fetch is in flight.
        currentDate = Date(timeIntervalSince1970: 1_764_115_205) // 2025-11-26 00:00:05 UTC
        gate.open()
        await loadTask.value

        #expect(fetchCount == 1)

        // Because the first request started before midnight, the foreground check on the new day refreshes.
        await viewModel.refreshIfStale()
        #expect(fetchCount == 2)
    }

    // MARK: - Helpers

    private func makeSampleForecast() -> ForecastConfiguration {
        ForecastConfiguration(
            date: Date(timeIntervalSince1970: 1_764_028_800),
            night: DayPartConfiguration(
                phenomenon: "Clear",
                temperatureRange: TemperatureRange(minimum: -2, maximum: 3),
                description: "Clear night.",
                places: [
                    PlaceConfiguration(
                        name: "Tallinn",
                        phenomenon: "Clear",
                        temperature: .minimum(0)
                    ),
                ]
            ),
            day: DayPartConfiguration(
                phenomenon: "Few clouds",
                temperatureRange: TemperatureRange(minimum: 5, maximum: 10),
                description: "Sunny intervals.",
                places: [
                    PlaceConfiguration(
                        name: "Tallinn",
                        phenomenon: "Few clouds",
                        temperature: .maximum(9)
                    ),
                ]
            )
        )
    }

    private func makeSampleObservations() -> ObservationSnapshot {
        ObservationSnapshot(
            date: Date(timeIntervalSince1970: 1_796_124_818),
            stations: [
                StationObservation(
                    name: "Tallinn-Harku",
                    phenomenon: "Light shower",
                    visibility: 5,
                    precipitation: 0.1,
                    airPressure: 1022.7,
                    relativeHumidity: 96.3,
                    airTemperature: 3.1,
                    windDirection: 214,
                    windSpeed: 3.6,
                    maximumWindSpeed: 5.5
                ),
                StationObservation(
                    name: "Pärnu",
                    phenomenon: "Light rain",
                    airTemperature: 2.5,
                    waterTemperature: 0.7
                ),
            ]
        )
    }
}

@MainActor
private final class InMemoryStationPreferenceStore: StationPreferenceStoring {
    var selectedStationName: String

    init(selectedStationName: String = UserDefaultsStationPreferenceStore.defaultStationName) {
        self.selectedStationName = selectedStationName
    }
}

@MainActor
private final class Gate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var isOpen = false

    func wait() async {
        guard !self.isOpen else {
            return
        }

        await withCheckedContinuation { self.continuation = $0 }
    }

    func open() {
        self.isOpen = true
        self.continuation?.resume()
        self.continuation = nil
    }
}
