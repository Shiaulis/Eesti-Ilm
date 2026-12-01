//
//  ForecastListViewModel.swift
//  EstonianWeather
//

import Foundation
import Observation
import UIKit
import WeatherCore

nonisolated struct CurrentObservation: Equatable, Sendable {
    let station: StationObservation
    let observedAt: Date
}

@MainActor
@Observable
final class ForecastListViewModel {
    enum State {
        case loading
        case loaded(forecasts: [ForecastConfiguration], observations: ObservationSnapshot?)
        case failed(String)
    }

    private(set) var state = State.loading
    private(set) var selectedStationName: String

    private let languageProvider: () -> WeatherLanguage
    private let fetchForecasts: (WeatherLanguage) async throws -> [ForecastConfiguration]
    private let fetchObservations: () async throws -> ObservationSnapshot
    private let stationStore: any StationPreferenceStoring
    private let now: () -> Date
    private let calendar: Calendar
    private var lastLoadDate: Date?
    private var loadTask: Task<Void, Never>?
    private var timeChangeTask: Task<Void, Never>?

    init(
        languageProvider: @escaping () -> WeatherLanguage = { .current },
        fetchForecasts: @escaping (WeatherLanguage) async throws -> [ForecastConfiguration] = { language in
            try await WeatherService().getForecasts(for: language)
        },
        fetchObservations: @escaping () async throws -> ObservationSnapshot = {
            try await WeatherService().getObservations()
        },
        stationStore: any StationPreferenceStoring = UserDefaultsStationPreferenceStore(),
        now: @escaping () -> Date = { .now },
        calendar: Calendar = .autoupdatingCurrent,
        significantTimeChanges: AsyncStream<Void> = ForecastListViewModel.makeSignificantTimeChangeStream()
    ) {
        self.languageProvider = languageProvider
        self.fetchForecasts = fetchForecasts
        self.fetchObservations = fetchObservations
        self.stationStore = stationStore
        self.selectedStationName = stationStore.selectedStationName
        self.now = now
        self.calendar = calendar
        self.timeChangeTask = Task { [weak self] in
            for await _ in significantTimeChanges {
                await self?.refresh()
            }
        }
    }

    isolated deinit {
        self.timeChangeTask?.cancel()
    }

    var currentObservation: CurrentObservation? {
        guard case let .loaded(_, observations?) = self.state,
              let station = ObservationStationSelector.resolveStation(
                  in: observations,
                  preferredName: self.selectedStationName
              )
        else {
            return nil
        }

        return CurrentObservation(station: station, observedAt: observations.date)
    }

    func selectableStations(locale: Locale = .autoupdatingCurrent) -> [StationObservation] {
        guard case let .loaded(_, observations?) = self.state else {
            return []
        }

        return ObservationStationSelector.selectableStations(in: observations, locale: locale)
    }

    func selectStation(named name: String) {
        self.stationStore.selectedStationName = name
        self.selectedStationName = self.stationStore.selectedStationName
    }

    func loadIfNeeded() async {
        guard case .loading = self.state else {
            return
        }

        await self.refresh()
    }

    func refreshIfStale() async {
        guard let lastLoadDate = self.lastLoadDate,
              !self.calendar.isDate(lastLoadDate, inSameDayAs: self.now())
        else {
            return
        }

        await self.refresh()
    }

    func refresh() async {
        // Overlapping callers join the load in flight. The fetch runs in a task owned by the model,
        // so cancelling a caller (e.g. the view's `.task`) cannot abort it or leave the state stale.
        if let loadTask = self.loadTask {
            await loadTask.value
            return
        }

        let language = self.languageProvider()
        let task = Task { @MainActor in
            let requestDate = self.now()

            async let forecastsResult = Self.loadResult {
                try await self.fetchForecasts(language)
            }
            async let observationsResult = Self.loadResult {
                try await self.fetchObservations()
            }

            let (forecasts, observations) = await (forecastsResult, observationsResult)

            switch (forecasts, observations) {
            case let (.success(forecasts), .success(observations)):
                self.state = .loaded(forecasts: forecasts, observations: observations)
                self.lastLoadDate = requestDate
            case let (.success(forecasts), .failure):
                self.state = .loaded(forecasts: forecasts, observations: nil)
                self.lastLoadDate = requestDate
            case let (.failure(forecastError), .success(observations)):
                if ObservationStationSelector.resolveStation(
                    in: observations,
                    preferredName: self.selectedStationName
                ) != nil {
                    self.state = .loaded(forecasts: [], observations: observations)
                    self.lastLoadDate = requestDate
                }
                else {
                    self.state = .failed(forecastError.localizedDescription)
                }
            case let (.failure(forecastError), .failure):
                self.state = .failed(forecastError.localizedDescription)
            }
            self.loadTask = nil
        }
        self.loadTask = task
        await task.value
    }

    private static func loadResult<T: Sendable>(
        _ operation: @MainActor () async throws -> T
    ) async -> Result<T, any Error> {
        do {
            return try await .success(operation())
        }
        catch {
            return .failure(error)
        }
    }

    static func makeSignificantTimeChangeStream() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let task = Task {
                for await _ in NotificationCenter.default.notifications(named: UIApplication.significantTimeChangeNotification) {
                    continuation.yield()
                }
                continuation.finish()
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
