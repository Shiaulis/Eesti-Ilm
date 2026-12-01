//
//  ForecastListViewController.swift
//  EstonianWeather
//

import UIKit
import WeatherCore

final class ForecastListViewController: UIViewController {
    private let viewModel: ForecastListViewModel
    private let disclaimerURL: URL?
    private let locale: Locale
    private let calendar: Calendar
    private let now: () -> Date
    private var forecastsByID = [UUID: ForecastConfiguration]()
    private var currentObservation: CurrentObservation?
    private var appActivationObserver: (any NSObjectProtocol)?

    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: self.makeLayout())
    private lazy var dataSource = self.makeDataSource()
    private lazy var contentUnavailableView = UIContentUnavailableView(configuration: .empty())

    init(
        viewModel: ForecastListViewModel = ForecastListViewModel(),
        preferredLocalizations: [String] = Bundle.main.preferredLocalizations,
        locale: Locale = .autoupdatingCurrent,
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping () -> Date = { .now }
    ) {
        self.viewModel = viewModel
        self.locale = locale
        self.calendar = calendar
        self.now = now
        self.disclaimerURL = SettingsConfiguration.sourceDisclaimerURL(
            locale: locale,
            preferredLocalizations: preferredLocalizations
        )
        super.init(nibName: nil, bundle: nil)

        self.title = String(localized: "Forecasts")
        self.navigationItem.largeTitleDisplayMode = .always
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    isolated deinit {
        if let appActivationObserver {
            NotificationCenter.default.removeObserver(appActivationObserver)
        }
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        self.collectionView.backgroundColor = .systemGroupedBackground
        self.collectionView.alwaysBounceVertical = true
        self.collectionView.allowsSelection = false
        self.collectionView.refreshControl = UIRefreshControl(
            frame: .zero,
            primaryAction: UIAction { [weak self] _ in
                Task {
                    await self?.refresh()
                }
            }
        )
        self.collectionView.frame = self.view.bounds
        self.collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.view.addSubview(self.collectionView)

        // Replaces the SwiftUI `.task(id: scenePhase)`: refresh when the app becomes active on a later day.
        self.appActivationObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.appDidBecomeActive()
            }
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        // Also covers a day change while this tab was not on screen when the scene activated.
        Task { [weak self] in
            await self?.viewModel.loadIfNeeded()
            await self?.viewModel.refreshIfStale()
        }
    }

    /// UIKit tracks the `@Observable` properties read here and calls this method again when they change.
    override func updateProperties() {
        super.updateProperties()

        let currentObservation = self.viewModel.currentObservation
        switch self.viewModel.state {
        case .loading:
            self.show(currentObservation: nil, forecasts: [])
            self.showContentUnavailable(self.loadingConfiguration())
        case let .loaded(forecasts, _):
            self.show(currentObservation: currentObservation, forecasts: forecasts)
            self.showContentUnavailable(nil)
        case let .failed(message):
            self.show(currentObservation: nil, forecasts: [])
            self.showContentUnavailable(self.errorConfiguration(message: message))
        }
    }

    // MARK: - State

    private func appDidBecomeActive() {
        Task {
            await self.viewModel.refreshIfStale()
        }
    }

    private func refresh() async {
        await self.viewModel.refresh()
        self.collectionView.refreshControl?.endRefreshing()
    }

    private func show(currentObservation: CurrentObservation?, forecasts: [ForecastConfiguration]) {
        self.currentObservation = currentObservation
        self.forecastsByID = Dictionary(forecasts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let hasContent = currentObservation != nil || !forecasts.isEmpty
        var snapshot = ForecastListSnapshot.make(
            includesCurrentWeather: currentObservation != nil,
            forecasts: forecasts,
            includesDisclaimer: hasContent && self.disclaimerURL != nil
        )
        if currentObservation != nil, self.dataSource.indexPath(for: .currentWeather) != nil {
            snapshot.reconfigureItems([.currentWeather])
        }
        self.dataSource.apply(snapshot, animatingDifferences: false)
    }

    private func presentStationPicker() {
        guard self.presentedViewController == nil else {
            return
        }

        let stations = self.viewModel.selectableStations(locale: self.locale)
        guard !stations.isEmpty else {
            return
        }

        let selectedName = self.currentObservation?.station.name ?? self.viewModel.selectedStationName
        let picker = StationPickerViewController(
            stations: stations,
            selectedStationName: selectedName,
            locale: self.locale
        ) { [weak self] stationName in
            self?.viewModel.selectStation(named: stationName)
        }
        let navigationController = UINavigationController(rootViewController: picker)
        navigationController.modalPresentationStyle = .pageSheet
        self.present(navigationController, animated: true)
    }

    /// Reuses one background view. Attaching a new view on every pass made UIKit re-run `updateProperties()`
    /// in a loop on Mac, and after detecting the loop UIKit stopped updating the screen (EES-94).
    private func showContentUnavailable(_ configuration: UIContentUnavailableConfiguration?) {
        guard let configuration else {
            self.collectionView.backgroundView = nil
            return
        }

        self.contentUnavailableView.configuration = configuration
        if self.collectionView.backgroundView !== self.contentUnavailableView {
            self.collectionView.backgroundView = self.contentUnavailableView
        }
    }

    private func loadingConfiguration() -> UIContentUnavailableConfiguration {
        var configuration = UIContentUnavailableConfiguration.loading()
        configuration.text = String(localized: "Loading")
        configuration.textProperties.font = .preferredFont(forTextStyle: .headline)
        return configuration
    }

    private func errorConfiguration(message: String) -> UIContentUnavailableConfiguration {
        var configuration = UIContentUnavailableConfiguration.empty()
        configuration.text = String(localized: "Error: \(message)")
        configuration.textProperties.font = .preferredFont(forTextStyle: .headline)

        var button = UIButton.Configuration.borderedProminent()
        button.title = String(localized: "Retry")
        configuration.button = button
        configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in
            Task {
                await self?.refresh()
            }
        }
        return configuration
    }

    // MARK: - Layout and data source

    private func makeLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { [weak self] sectionIndex, environment in
            var configuration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
            let section = self?.dataSource.sectionIdentifier(for: sectionIndex)
            configuration.headerMode = section == .disclaimer ? .none : .supplementary
            return NSCollectionLayoutSection.list(using: configuration, layoutEnvironment: environment)
        }
    }

    private func makeDataSource() -> UICollectionViewDiffableDataSource<ForecastListSection, ForecastListItem> {
        let currentWeatherRegistration = UICollectionView.CellRegistration<UICollectionViewListCell, ForecastListItem> { [weak self] cell, _, _ in
            guard let self, let observation = self.currentObservation else {
                cell.contentConfiguration = nil
                return
            }

            let selectableStations = self.viewModel.selectableStations(locale: self.locale)
            cell.contentConfiguration = CurrentWeatherContentConfiguration(
                observation: observation,
                canSelectStation: !selectableStations.isEmpty,
                locale: self.locale,
                calendar: self.calendar,
                now: self.now(),
                onSelectStationTap: { [weak self] in
                    self?.presentStationPicker()
                }
            )
        }
        let dayPartRegistration = UICollectionView.CellRegistration<UICollectionViewListCell, ForecastListItem> { [weak self] cell, _, item in
            cell.contentConfiguration = self?.dayPartConfiguration(for: item)
        }
        let disclaimerRegistration = UICollectionView.CellRegistration<UICollectionViewListCell, ForecastListItem> { [weak self] cell, _, _ in
            cell.contentConfiguration = self?.disclaimerURL.map {
                SourceDisclaimerContentConfiguration(url: $0, urlDescription: SettingsConfiguration.sourceDisclaimerHost)
            }
        }
        let headerRegistration = UICollectionView.SupplementaryRegistration<UICollectionViewListCell>(
            elementKind: UICollectionView.elementKindSectionHeader
        ) { [weak self] header, _, indexPath in
            var configuration = UIListContentConfiguration.header()
            switch self?.dataSource.sectionIdentifier(for: indexPath.section) {
            case .currentWeather:
                configuration.text = String(
                    localized: "Now",
                    comment: "Section header at the top of the Forecasts screen for live current weather observations."
                )
            case let .forecast(id):
                if let self, let forecast = self.forecastsByID[id] {
                    configuration.text = ForecastFormatter.sectionTitle(
                        for: forecast.date,
                        locale: self.locale,
                        calendar: self.calendar,
                        now: self.now()
                    )
                }
            case .disclaimer, nil:
                break
            }
            configuration.textProperties.font = .preferredFont(forTextStyle: .headline)
            configuration.textProperties.transform = .none
            configuration.textProperties.numberOfLines = 0
            header.contentConfiguration = configuration
        }

        let dataSource = UICollectionViewDiffableDataSource<ForecastListSection, ForecastListItem>(
            collectionView: self.collectionView
        ) { collectionView, indexPath, item in
            switch item {
            case .currentWeather:
                collectionView.dequeueConfiguredReusableCell(
                    using: currentWeatherRegistration,
                    for: indexPath,
                    item: item
                )
            case .night, .day:
                collectionView.dequeueConfiguredReusableCell(using: dayPartRegistration, for: indexPath, item: item)
            case .disclaimer:
                collectionView.dequeueConfiguredReusableCell(using: disclaimerRegistration, for: indexPath, item: item)
            }
        }
        dataSource.supplementaryViewProvider = { collectionView, _, indexPath in
            collectionView.dequeueConfiguredReusableSupplementary(using: headerRegistration, for: indexPath)
        }
        return dataSource
    }

    private func dayPartConfiguration(for item: ForecastListItem) -> DayPartContentConfiguration? {
        switch item {
        case let .night(id):
            self.forecastsByID[id].map { DayPartContentConfiguration(kind: .night, dayPart: $0.night) }
        case let .day(id):
            self.forecastsByID[id].map { DayPartContentConfiguration(kind: .day, dayPart: $0.day) }
        case .currentWeather, .disclaimer:
            nil
        }
    }
}

#Preview("Loaded") {
    let viewModel = ForecastListViewModel(
        fetchForecasts: { _ in
            [
                ForecastConfiguration(
                    date: .now,
                    night: DayPartConfiguration(
                        phenomenon: "Clear",
                        temperatureRange: TemperatureRange(minimum: 4, maximum: 9),
                        description: "Clear and calm night.",
                        places: [
                            PlaceConfiguration(name: "Tallinn", phenomenon: "Clear", temperature: .minimum(6)),
                        ]
                    ),
                    day: DayPartConfiguration(
                        phenomenon: "Few clouds",
                        temperatureRange: TemperatureRange(minimum: 14, maximum: 20),
                        description: "Mostly sunny with light southerly wind.",
                        places: [
                            PlaceConfiguration(name: "Tallinn", phenomenon: "Few clouds", temperature: .maximum(18)),
                        ]
                    )
                ),
            ]
        },
        fetchObservations: {
            ObservationSnapshot(
                date: .now,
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
    )
    let navigationController = UINavigationController(rootViewController: ForecastListViewController(viewModel: viewModel))
    navigationController.navigationBar.prefersLargeTitles = true
    return navigationController
}
