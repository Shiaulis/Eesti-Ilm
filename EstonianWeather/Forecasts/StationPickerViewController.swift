//
//  StationPickerViewController.swift
//  EstonianWeather
//

import UIKit
import WeatherCore

nonisolated enum StationPickerSection: Hashable, Sendable {
    case stations
}

nonisolated enum StationPickerSnapshot {
    static func make(
        stations: [StationObservation]
    ) -> NSDiffableDataSourceSnapshot<StationPickerSection, String> {
        var snapshot = NSDiffableDataSourceSnapshot<StationPickerSection, String>()
        guard !stations.isEmpty else {
            return snapshot
        }

        snapshot.appendSections([.stations])
        snapshot.appendItems(stations.map(\.name))
        return snapshot
    }
}

/// Content configuration for a row in the weather station picker list.
struct StationRowContentConfiguration: UIContentConfiguration {
    let station: StationObservation
    let locale: Locale

    init(
        station: StationObservation,
        locale: Locale = .autoupdatingCurrent
    ) {
        self.station = station
        self.locale = locale
    }

    func makeContentView() -> any UIView & UIContentView {
        StationRowContentView(configuration: self)
    }

    func updated(for state: any UIConfigurationState) -> StationRowContentConfiguration {
        self
    }
}

private final class StationRowContentView: UIView, UIContentView {
    private static let iconColumnWidth = 22.0
    private static let temperatureMinimumWidth = 48.0

    var configuration: any UIContentConfiguration {
        didSet {
            self.apply()
        }
    }

    private let nameLabel = UILabel()
    private let iconView = UIImageView()
    private let temperatureLabel = UILabel()
    private let topRow = UIStackView()
    private let rootStack = UIStackView()
    private let iconMinimumWidth: NSLayoutConstraint
    private let iconMaximumWidth: NSLayoutConstraint
    private let temperatureMinimumWidth: NSLayoutConstraint

    init(configuration: StationRowContentConfiguration) {
        self.configuration = configuration
        self.iconMinimumWidth = self.iconView.widthAnchor.constraint(greaterThanOrEqualToConstant: Self.iconColumnWidth)
        self.iconMaximumWidth = self.iconView.widthAnchor.constraint(lessThanOrEqualToConstant: Self.iconColumnWidth)
        self.temperatureMinimumWidth = self.temperatureLabel.widthAnchor.constraint(
            greaterThanOrEqualToConstant: Self.temperatureMinimumWidth
        )
        super.init(frame: .zero)

        self.setUpViews()
        self.apply()

        self.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: Self, _) in
            view.updateAdaptiveLayout()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup

    private func setUpViews() {
        self.nameLabel.font = .preferredFont(forTextStyle: .body)
        self.nameLabel.adjustsFontForContentSizeCategory = true
        self.nameLabel.textColor = .label
        self.nameLabel.numberOfLines = 0
        self.nameLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        self.iconView.contentMode = .scaleAspectFit
        self.iconView.adjustsImageSizeForAccessibilityContentSizeCategory = true
        self.iconView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .body)
            .applying(UIImage.SymbolConfiguration.preferringMulticolor())
        self.iconView.isAccessibilityElement = false
        self.iconView.setContentHuggingPriority(UILayoutPriority.required - 1, for: .horizontal)
        self.iconView.setContentCompressionResistancePriority(UILayoutPriority.required - 1, for: .horizontal)

        self.temperatureLabel.font = .scaled(textStyle: .body, monospacedDigits: true)
        self.temperatureLabel.adjustsFontForContentSizeCategory = true
        self.temperatureLabel.textColor = .secondaryLabel
        self.temperatureLabel.numberOfLines = 0
        self.temperatureLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        self.topRow.axis = .horizontal
        self.topRow.alignment = .center
        self.topRow.spacing = 12
        self.topRow.addArrangedSubview(self.nameLabel)
        self.topRow.addArrangedSubview(self.iconView)

        self.rootStack.axis = .vertical
        self.rootStack.spacing = 4
        self.rootStack.addArrangedSubview(self.topRow)
        self.rootStack.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(self.rootStack)

        self.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 11, leading: 16, bottom: 11, trailing: 8)
        NSLayoutConstraint.activate([
            self.rootStack.topAnchor.constraint(equalTo: self.layoutMarginsGuide.topAnchor),
            self.rootStack.bottomAnchor.constraint(equalTo: self.layoutMarginsGuide.bottomAnchor),
            self.rootStack.leadingAnchor.constraint(equalTo: self.layoutMarginsGuide.leadingAnchor),
            self.rootStack.trailingAnchor.constraint(equalTo: self.layoutMarginsGuide.trailingAnchor),
            self.iconMinimumWidth,
        ])
    }

    // MARK: - Content

    private func apply() {
        guard let configuration = self.configuration as? StationRowContentConfiguration else {
            return
        }

        let station = configuration.station
        self.nameLabel.text = station.name

        if let phenomenon = station.phenomenon {
            self.iconView.image = UIImage(systemName: WeatherPhenomenonIcon.symbolName(for: phenomenon))
            self.iconView.isHidden = false
        }
        else {
            self.iconView.image = nil
            self.iconView.isHidden = true
        }

        if let airTemperature = station.airTemperature, airTemperature.isFinite {
            self.temperatureLabel.text = ObservationFormatter.temperatureText(
                for: airTemperature,
                locale: configuration.locale
            )
            self.temperatureLabel.isHidden = false
        }
        else {
            self.temperatureLabel.text = nil
            self.temperatureLabel.isHidden = true
        }

        self.updateAdaptiveLayout()
    }

    private func updateAdaptiveLayout() {
        let iconWidth = UIFontMetrics(forTextStyle: .body).scaledValue(
            for: Self.iconColumnWidth,
            compatibleWith: self.traitCollection
        )
        self.iconMinimumWidth.constant = iconWidth
        self.iconMaximumWidth.constant = iconWidth

        let isAccessibilityCategory = self.traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        self.iconMaximumWidth.isActive = !isAccessibilityCategory
        self.iconView.setContentCompressionResistancePriority(
            isAccessibilityCategory ? .required : UILayoutPriority.required - 1,
            for: .horizontal
        )

        self.temperatureLabel.removeFromSuperview()
        if isAccessibilityCategory {
            self.temperatureLabel.textAlignment = .natural
            self.temperatureLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)
            self.temperatureMinimumWidth.isActive = false
            self.rootStack.addArrangedSubview(self.temperatureLabel)
        }
        else {
            self.temperatureLabel.textAlignment = .right
            self.temperatureLabel.setContentHuggingPriority(.required, for: .horizontal)
            self.temperatureMinimumWidth.isActive = !self.temperatureLabel.isHidden
            self.topRow.addArrangedSubview(self.temperatureLabel)
        }
    }
}

/// Modal searchable list of Estonian weather stations reporting current air temperature.
final class StationPickerViewController: UIViewController, UICollectionViewDelegate, UISearchResultsUpdating {
    private let stations: [StationObservation]
    private let stationsByName: [String: StationObservation]
    private let locale: Locale
    private let onSelectStation: (String) -> Void
    private var selectedStationName: String

    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: self.makeLayout())
    private lazy var dataSource = self.makeDataSource()
    private lazy var searchController = self.makeSearchController()
    private lazy var contentUnavailableView = UIContentUnavailableView(configuration: .empty())

    init(
        stations: [StationObservation],
        selectedStationName: String,
        locale: Locale = .autoupdatingCurrent,
        onSelectStation: @escaping (String) -> Void
    ) {
        self.stations = stations
        self.stationsByName = Dictionary(stations.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        self.selectedStationName = selectedStationName
        self.locale = locale
        self.onSelectStation = onSelectStation
        super.init(nibName: nil, bundle: nil)

        self.title = String(
            localized: "Weather Station",
            comment: "Navigation title of the modal sheet for choosing a weather observation station."
        )
        self.navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        self.navigationItem.rightBarButtonItem = UIBarButtonItem(
            systemItem: .close,
            primaryAction: UIAction { [weak self] _ in
                self?.dismissPicker()
            }
        )
        self.navigationItem.searchController = self.searchController
        self.navigationItem.hidesSearchBarWhenScrolling = false
        self.definesPresentationContext = true

        self.collectionView.backgroundColor = .systemGroupedBackground
        self.collectionView.alwaysBounceVertical = true
        self.collectionView.keyboardDismissMode = .onDrag
        self.collectionView.delegate = self
        self.collectionView.frame = self.view.bounds
        self.collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.view.addSubview(self.collectionView)

        self.applyFilter(query: "")
    }

    // MARK: - Layout and data source

    private func makeLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { _, environment in
            let configuration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
            return NSCollectionLayoutSection.list(using: configuration, layoutEnvironment: environment)
        }
    }

    private func makeSearchController() -> UISearchController {
        let controller = UISearchController(searchResultsController: nil)
        controller.searchResultsUpdater = self
        controller.obscuresBackgroundDuringPresentation = false
        controller.searchBar.placeholder = String(
            localized: "Search stations",
            comment: "Placeholder text in the search field of the weather station picker."
        )
        return controller
    }

    private func makeDataSource() -> UICollectionViewDiffableDataSource<StationPickerSection, String> {
        let cellRegistration = UICollectionView.CellRegistration<UICollectionViewListCell, String> { [weak self] cell, _, stationName in
            guard let self, let station = self.stationsByName[stationName] else {
                return
            }

            cell.contentConfiguration = StationRowContentConfiguration(station: station, locale: self.locale)

            let isSelected = Self.normalizedName(station.name) == Self.normalizedName(self.selectedStationName)
            cell.accessories = isSelected ? [.checkmark()] : []
            cell.isAccessibilityElement = true
            cell.accessibilityLabel = station.name
            cell.accessibilityValue = self.accessibilityValue(for: station)
            cell.accessibilityTraits = isSelected ? [.button, .selected] : [.button]
        }

        return UICollectionViewDiffableDataSource<StationPickerSection, String>(
            collectionView: self.collectionView
        ) { collectionView, indexPath, stationName in
            collectionView.dequeueConfiguredReusableCell(
                using: cellRegistration,
                for: indexPath,
                item: stationName
            )
        }
    }

    // MARK: - Filtering

    private func applyFilter(query: String) {
        let filtered = ObservationStationSelector.filterStations(
            self.stations,
            matching: query,
            locale: self.locale
        )
        let snapshot = StationPickerSnapshot.make(stations: filtered)
        self.dataSource.apply(snapshot, animatingDifferences: false)

        if filtered.isEmpty {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                var emptyConfiguration = UIContentUnavailableConfiguration.empty()
                emptyConfiguration.text = String(localized: "No data available")
                self.showContentUnavailable(emptyConfiguration)
            }
            else {
                self.showContentUnavailable(UIContentUnavailableConfiguration.search())
            }
        }
        else {
            self.showContentUnavailable(nil)
        }
    }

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

    // MARK: - UISearchResultsUpdating

    func updateSearchResults(for searchController: UISearchController) {
        self.applyFilter(query: searchController.searchBar.text ?? "")
    }

    // MARK: - UICollectionViewDelegate

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)

        guard let stationName = self.dataSource.itemIdentifier(for: indexPath) else {
            return
        }

        self.selectedStationName = stationName
        self.onSelectStation(stationName)
        self.dismissPicker()
    }

    // MARK: - Helpers

    private func dismissPicker() {
        let presenter = (self.navigationController ?? self).presentingViewController
        presenter?.dismiss(animated: true)
    }

    private func accessibilityValue(for station: StationObservation) -> String? {
        let temperatureText = station.airTemperature.flatMap {
            $0.isFinite ? ObservationFormatter.temperatureAccessibilityText(for: $0, locale: self.locale) : nil
        }
        let phenomenonText = station.phenomenon.map { WeatherPhenomenonIcon.localizedName(for: $0) }

        switch (temperatureText, phenomenonText) {
        case let (temperature?, phenomenon?):
            return String(
                localized: "\(temperature), \(phenomenon)",
                comment: "VoiceOver value for a station row in the station picker. The first placeholder is the formatted temperature and the second is the localized weather phenomenon name, e.g. '3.1 degrees Celsius, Light shower'."
            )
        case let (temperature?, nil):
            return temperature
        case let (nil, phenomenon?):
            return phenomenon
        case (nil, nil):
            return nil
        }
    }

    private static func normalizedName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
