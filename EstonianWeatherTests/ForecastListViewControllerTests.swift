//
//  ForecastListViewControllerTests.swift
//  EstonianWeatherTests
//

@testable import EstonianWeather
import Foundation
import Testing
import UIKit
import WeatherCore

@MainActor
struct ForecastListViewControllerTests {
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

    /// Guards EES-94: a new background view on every `updateProperties()` pass made UIKit loop on Mac and stop updating the screen.
    @Test func reusesOneBackgroundViewAndRemovesItWhenForecastsLoad() async throws {
        var fetchCount = 0
        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in
                fetchCount += 1
                if fetchCount == 1 {
                    throw TestError.networkUnavailable
                }
                return [self.makeSampleForecast()]
            },
            fetchObservations: {
                throw TestError.observationsUnavailable
            },
            stationStore: InMemoryStationStore()
        )
        let controller = ForecastListViewController(viewModel: viewModel, preferredLocalizations: ["en"])
        let collectionView = try self.collectionView(in: controller)

        let loadingView = try #require(collectionView.backgroundView as? UIContentUnavailableView)
        #expect((loadingView.configuration as? UIContentUnavailableConfiguration)?.text == String(localized: "Loading"))

        await viewModel.refresh()
        controller.updatePropertiesIfNeeded()

        #expect(collectionView.backgroundView === loadingView)
        #expect(
            (loadingView.configuration as? UIContentUnavailableConfiguration)?.text
                == String(localized: "Error: \(TestError.networkUnavailable.localizedDescription)")
        )

        await viewModel.refresh()
        controller.updatePropertiesIfNeeded()

        #expect(collectionView.backgroundView == nil)
        #expect(collectionView.numberOfSections == 2)
    }

    @Test func rendersNowSectionAtTopAndUpdatesInPlaceWhenStationChanges() async throws {
        let store = InMemoryStationStore()
        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in [self.makeSampleForecast()] },
            fetchObservations: { self.makeSampleObservations() },
            stationStore: store
        )
        let controller = ForecastListViewController(
            viewModel: viewModel,
            preferredLocalizations: ["en"],
            locale: Locale(identifier: "en_US")
        )
        let collectionView = try self.collectionView(in: controller)

        await viewModel.refresh()
        controller.updatePropertiesIfNeeded()
        collectionView.layoutIfNeeded()

        #expect(collectionView.backgroundView == nil)
        #expect(collectionView.numberOfSections == 3)
        #expect(collectionView.numberOfItems(inSection: 0) == 1)

        let initialCell = try #require(
            collectionView.cellForItem(at: IndexPath(item: 0, section: 0)) as? UICollectionViewListCell
        )
        let initialConfig = try #require(initialCell.contentConfiguration as? CurrentWeatherContentConfiguration)
        #expect(initialConfig.observation.station.name == "Tallinn-Harku")
        #expect(initialConfig.canSelectStation)

        viewModel.selectStation(named: "Pärnu")
        controller.updatePropertiesIfNeeded()
        collectionView.layoutIfNeeded()

        let updatedCell = try #require(
            collectionView.cellForItem(at: IndexPath(item: 0, section: 0)) as? UICollectionViewListCell
        )
        let updatedConfig = try #require(updatedCell.contentConfiguration as? CurrentWeatherContentConfiguration)
        #expect(updatedConfig.observation.station.name == "Pärnu")
    }

    @Test func rendersNowSectionGracefullyWhenForecastsFail() async throws {
        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in throw TestError.networkUnavailable },
            fetchObservations: { self.makeSampleObservations() },
            stationStore: InMemoryStationStore()
        )
        let controller = ForecastListViewController(viewModel: viewModel, preferredLocalizations: ["en"])
        let collectionView = try self.collectionView(in: controller)

        await viewModel.refresh()
        controller.updatePropertiesIfNeeded()
        collectionView.layoutIfNeeded()

        #expect(collectionView.backgroundView == nil)
        #expect(collectionView.numberOfSections == 2)
        let cell = try #require(
            collectionView.cellForItem(at: IndexPath(item: 0, section: 0)) as? UICollectionViewListCell
        )
        let config = try #require(cell.contentConfiguration as? CurrentWeatherContentConfiguration)
        #expect(config.observation.station.name == "Tallinn-Harku")
    }

    @Test func tappingStationActionPresentsStationPickerSheet() async throws {
        let viewModel = ForecastListViewModel(
            languageProvider: { .english },
            fetchForecasts: { _ in [self.makeSampleForecast()] },
            fetchObservations: { self.makeSampleObservations() },
            stationStore: InMemoryStationStore()
        )
        let controller = ForecastListViewController(viewModel: viewModel, preferredLocalizations: ["en"])
        let windowScene = try #require(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        )
        let window = UIWindow(windowScene: windowScene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer {
            controller.dismiss(animated: false)
            window.isHidden = true
            window.rootViewController = nil
        }

        let collectionView = try self.collectionView(in: controller)
        await viewModel.refresh()
        controller.updatePropertiesIfNeeded()
        collectionView.layoutIfNeeded()

        let nowCell = try #require(
            collectionView.cellForItem(at: IndexPath(item: 0, section: 0)) as? UICollectionViewListCell
        )
        let config = try #require(nowCell.contentConfiguration as? CurrentWeatherContentConfiguration)
        config.onSelectStationTap()

        let presentedNav = try #require(controller.presentedViewController as? UINavigationController)
        #expect(presentedNav.modalPresentationStyle == .pageSheet)
        #expect(presentedNav.topViewController is StationPickerViewController)
    }

    // MARK: - Helpers

    private func collectionView(in controller: ForecastListViewController) throws -> UICollectionView {
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        controller.updatePropertiesIfNeeded()
        controller.view.layoutIfNeeded()

        return try #require(
            controller.view.subviews.first(where: { $0 is UICollectionView }) as? UICollectionView
        )
    }

    private func makeSampleForecast() -> ForecastConfiguration {
        ForecastConfiguration(
            date: Date(timeIntervalSince1970: 1_764_028_800),
            night: DayPartConfiguration(
                phenomenon: "Clear",
                temperatureRange: TemperatureRange(minimum: -2, maximum: 3),
                description: "Clear night.",
                places: []
            ),
            day: DayPartConfiguration(
                phenomenon: "Few clouds",
                temperatureRange: TemperatureRange(minimum: 5, maximum: 10),
                description: "Sunny intervals.",
                places: []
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
private final class InMemoryStationStore: StationPreferenceStoring {
    var selectedStationName: String

    init(selectedStationName: String = UserDefaultsStationPreferenceStore.defaultStationName) {
        self.selectedStationName = selectedStationName
    }
}
