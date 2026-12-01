//
//  CurrentWeatherContentView.swift
//  EstonianWeather
//

import UIKit
import WeatherCore

/// Live weather conditions for the selected station: station switcher, observation time,
/// temperature, weather symbol and phenomenon, plus available secondary metrics.
struct CurrentWeatherContentConfiguration: UIContentConfiguration {
    let observation: CurrentObservation
    let canSelectStation: Bool
    let locale: Locale
    let calendar: Calendar
    let now: Date
    let onSelectStationTap: () -> Void

    init(
        observation: CurrentObservation,
        canSelectStation: Bool,
        locale: Locale = .autoupdatingCurrent,
        calendar: Calendar = .autoupdatingCurrent,
        now: Date = .now,
        onSelectStationTap: @escaping () -> Void
    ) {
        self.observation = observation
        self.canSelectStation = canSelectStation
        self.locale = locale
        self.calendar = calendar
        self.now = now
        self.onSelectStationTap = onSelectStationTap
    }

    func makeContentView() -> any UIView & UIContentView {
        CurrentWeatherContentView(configuration: self)
    }

    func updated(for state: any UIConfigurationState) -> CurrentWeatherContentConfiguration {
        self
    }
}

final class CurrentWeatherContentView: UIView, UIContentView {
    var configuration: any UIContentConfiguration {
        didSet {
            self.apply()
        }
    }

    /// A fixed identifier makes `addAction` replace the previous handler when a reused cell is reconfigured.
    private static let selectStationActionIdentifier = UIAction.Identifier("CurrentWeatherContentView.selectStation")

    private let stationButton = UIButton(type: .system)
    private let headerSpacer = UIView()
    private let updatedLabel = UILabel()
    private let headerStack = UIStackView()

    private let temperatureLabel = UILabel()
    private let phenomenonLabel = UILabel()
    private let primaryStack = UIStackView()
    private let iconView = UIImageView()
    private let heroStack = UIStackView()

    private let separator = UIView()
    private let metricsStack = UIStackView()
    private lazy var separatorHeight = self.separator.heightAnchor.constraint(equalToConstant: 0.5)

    private var currentMetrics = [ObservationMetric]()

    init(configuration: CurrentWeatherContentConfiguration) {
        self.configuration = configuration
        super.init(frame: .zero)

        self.setUpViews()
        self.apply()

        self.registerForTraitChanges([
            UITraitPreferredContentSizeCategory.self,
            UITraitHorizontalSizeClass.self,
            UITraitDisplayScale.self,
        ]) { (view: Self, _) in
            view.updateAdaptiveLayout()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()

        // `displayScale` is 0 until the view is in a window.
        self.updateAdaptiveLayout()
    }

    // MARK: - Setup

    private func setUpViews() {
        self.stationButton.setContentHuggingPriority(.required, for: .horizontal)
        self.stationButton.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        self.headerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        self.headerSpacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.headerSpacer.isAccessibilityElement = false

        self.updatedLabel.font = .preferredFont(forTextStyle: .footnote)
        self.updatedLabel.adjustsFontForContentSizeCategory = true
        self.updatedLabel.textColor = .secondaryLabel
        self.updatedLabel.numberOfLines = 0
        self.updatedLabel.setContentHuggingPriority(.required, for: .horizontal)
        self.updatedLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        self.headerStack.addArrangedSubview(self.stationButton)
        self.headerStack.addArrangedSubview(self.headerSpacer)
        self.headerStack.addArrangedSubview(self.updatedLabel)

        self.temperatureLabel.font = .scaled(textStyle: .largeTitle, weight: .semibold, monospacedDigits: true)
        self.temperatureLabel.adjustsFontForContentSizeCategory = true
        self.temperatureLabel.textColor = .label
        self.temperatureLabel.numberOfLines = 0

        self.phenomenonLabel.font = .preferredFont(forTextStyle: .subheadline)
        self.phenomenonLabel.adjustsFontForContentSizeCategory = true
        self.phenomenonLabel.textColor = .secondaryLabel
        self.phenomenonLabel.numberOfLines = 0

        self.primaryStack.axis = .vertical
        self.primaryStack.alignment = .leading
        self.primaryStack.spacing = 2
        self.primaryStack.addArrangedSubview(self.temperatureLabel)
        self.primaryStack.addArrangedSubview(self.phenomenonLabel)
        self.primaryStack.setContentHuggingPriority(.defaultLow, for: .horizontal)

        self.iconView.contentMode = .scaleAspectFit
        self.iconView.adjustsImageSizeForAccessibilityContentSizeCategory = true
        self.iconView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .largeTitle)
            .applying(UIImage.SymbolConfiguration.preferringMulticolor())
        self.iconView.isAccessibilityElement = false
        self.iconView.setContentHuggingPriority(.required, for: .horizontal)
        self.iconView.setContentCompressionResistancePriority(.required, for: .horizontal)

        self.heroStack.addArrangedSubview(self.primaryStack)
        self.heroStack.addArrangedSubview(self.iconView)

        self.separator.backgroundColor = .separator
        self.separatorHeight.isActive = true

        self.metricsStack.axis = .vertical
        self.metricsStack.spacing = 12

        let rootStack = UIStackView(arrangedSubviews: [
            self.headerStack,
            self.heroStack,
            self.separator,
            self.metricsStack,
        ])
        rootStack.axis = .vertical
        rootStack.spacing = 12
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(rootStack)

        self.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20)
        NSLayoutConstraint.activate([
            rootStack.topAnchor.constraint(equalTo: self.layoutMarginsGuide.topAnchor),
            rootStack.bottomAnchor.constraint(equalTo: self.layoutMarginsGuide.bottomAnchor),
            rootStack.leadingAnchor.constraint(equalTo: self.layoutMarginsGuide.leadingAnchor),
            rootStack.trailingAnchor.constraint(equalTo: self.layoutMarginsGuide.trailingAnchor),
        ])
    }

    // MARK: - Content

    private func apply() {
        guard let configuration = self.configuration as? CurrentWeatherContentConfiguration else {
            return
        }

        let station = configuration.observation.station
        let locale = configuration.locale

        self.applyStationButtonConfiguration(
            stationName: station.name,
            canSelectStation: configuration.canSelectStation,
            onTap: configuration.onSelectStationTap
        )

        self.updatedLabel.text = ObservationFormatter.observationTimeText(
            for: configuration.observation.observedAt,
            now: configuration.now,
            locale: locale,
            calendar: configuration.calendar
        )

        if let airTemperature = station.airTemperature, airTemperature.isFinite {
            self.temperatureLabel.text = ObservationFormatter.temperatureText(for: airTemperature, locale: locale)
            self.temperatureLabel.accessibilityLabel = ObservationFormatter.temperatureAccessibilityText(
                for: airTemperature,
                locale: locale
            )
            self.temperatureLabel.isHidden = false
        }
        else {
            self.temperatureLabel.text = nil
            self.temperatureLabel.accessibilityLabel = nil
            self.temperatureLabel.isHidden = true
        }

        if let phenomenon = station.phenomenon {
            self.phenomenonLabel.text = WeatherPhenomenonIcon.localizedName(for: phenomenon)
            self.phenomenonLabel.isHidden = false
            self.iconView.image = UIImage(systemName: WeatherPhenomenonIcon.symbolName(for: phenomenon))
            self.iconView.isHidden = false
        }
        else {
            self.phenomenonLabel.text = nil
            self.phenomenonLabel.isHidden = true
            self.iconView.image = nil
            self.iconView.isHidden = true
        }

        self.heroStack.isHidden = self.temperatureLabel.isHidden && self.phenomenonLabel.isHidden

        self.currentMetrics = ObservationFormatter.metrics(for: station, locale: locale)
        self.separator.isHidden = self.currentMetrics.isEmpty || self.heroStack.isHidden
        self.metricsStack.isHidden = self.currentMetrics.isEmpty

        self.updateAdaptiveLayout()
    }

    private func applyStationButtonConfiguration(
        stationName: String,
        canSelectStation: Bool,
        onTap: @escaping () -> Void
    ) {
        var buttonConfiguration = UIButton.Configuration.tinted()
        buttonConfiguration.cornerStyle = .capsule
        buttonConfiguration.title = stationName
        buttonConfiguration.titleLineBreakMode = .byWordWrapping
        buttonConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 10)
        buttonConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = UIFont.scaled(textStyle: .subheadline, weight: .semibold)
            return attributes
        }
        if canSelectStation {
            buttonConfiguration.image = UIImage(systemName: "chevron.up.chevron.down")
            buttonConfiguration.imagePlacement = .trailing
            buttonConfiguration.imagePadding = 6
            buttonConfiguration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(
                textStyle: .caption1,
                scale: .small
            )
        }

        self.stationButton.configuration = buttonConfiguration
        self.stationButton.isEnabled = canSelectStation
        self.stationButton.accessibilityLabel = stationName
        self.stationButton.accessibilityHint = canSelectStation
            ? String(
                localized: "Opens the list of weather stations",
                comment: "Accessibility hint for the station selector button in the current weather card."
            )
            : nil
        self.stationButton.addAction(
            UIAction(identifier: Self.selectStationActionIdentifier) { _ in
                onTap()
            },
            for: .primaryActionTriggered
        )
    }

    private func updateAdaptiveLayout() {
        let displayScale = self.traitCollection.displayScale
        self.separatorHeight.constant = displayScale > 0 ? 1 / displayScale : 0.5

        let isAccessibilityCategory = self.traitCollection.preferredContentSizeCategory.isAccessibilityCategory

        if isAccessibilityCategory {
            self.headerStack.axis = .vertical
            self.headerStack.alignment = .leading
            self.headerStack.spacing = 6
            self.headerSpacer.isHidden = true

            self.heroStack.axis = .vertical
            self.heroStack.alignment = .leading
            self.heroStack.spacing = 8
        }
        else {
            self.headerStack.axis = .horizontal
            self.headerStack.alignment = .center
            self.headerStack.spacing = 8
            self.headerSpacer.isHidden = false

            self.heroStack.axis = .horizontal
            self.heroStack.alignment = .center
            self.heroStack.spacing = 12
        }

        self.rebuildMetricsGrid(isAccessibilityCategory: isAccessibilityCategory)
    }

    private func rebuildMetricsGrid(isAccessibilityCategory: Bool) {
        for view in self.metricsStack.arrangedSubviews {
            view.removeFromSuperview()
        }

        guard !self.currentMetrics.isEmpty else {
            return
        }

        let columns = if isAccessibilityCategory {
            1
        }
        else if self.traitCollection.horizontalSizeClass == .regular {
            3
        }
        else {
            2
        }

        var index = 0
        while index < self.currentMetrics.count {
            let endIndex = min(index + columns, self.currentMetrics.count)
            let rowMetrics = self.currentMetrics[index ..< endIndex]

            if columns == 1 {
                for metric in rowMetrics {
                    self.metricsStack.addArrangedSubview(ObservationMetricView(metric: metric))
                }
            }
            else {
                let rowStack = UIStackView()
                rowStack.axis = .horizontal
                rowStack.alignment = .top
                rowStack.distribution = .fillEqually
                rowStack.spacing = 12

                for metric in rowMetrics {
                    rowStack.addArrangedSubview(ObservationMetricView(metric: metric))
                }

                for _ in rowMetrics.count ..< columns {
                    let spacer = UIView()
                    spacer.isAccessibilityElement = false
                    rowStack.addArrangedSubview(spacer)
                }

                self.metricsStack.addArrangedSubview(rowStack)
            }

            index = endIndex
        }
    }
}

/// Compact secondary measurement tile (icon + title, value, and optional detail line).
private final class ObservationMetricView: UIView {
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let valueLabel = UILabel()
    private let detailLabel = UILabel()

    init(metric: ObservationMetric) {
        super.init(frame: .zero)

        self.isAccessibilityElement = true
        self.accessibilityLabel = metric.title
        self.accessibilityValue = metric.accessibilityValue

        self.iconView.image = UIImage(systemName: metric.symbolName)
        self.iconView.tintColor = .secondaryLabel
        self.iconView.contentMode = .scaleAspectFit
        self.iconView.adjustsImageSizeForAccessibilityContentSizeCategory = true
        self.iconView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .caption1)
        self.iconView.setContentHuggingPriority(.required, for: .horizontal)
        self.iconView.setContentCompressionResistancePriority(.required, for: .horizontal)

        self.titleLabel.font = .preferredFont(forTextStyle: .caption1)
        self.titleLabel.adjustsFontForContentSizeCategory = true
        self.titleLabel.textColor = .secondaryLabel
        self.titleLabel.numberOfLines = 0
        self.titleLabel.text = metric.title

        let titleRow = UIStackView(arrangedSubviews: [self.iconView, self.titleLabel])
        titleRow.axis = .horizontal
        titleRow.alignment = .center
        titleRow.spacing = 5

        self.valueLabel.font = .scaled(textStyle: .subheadline, weight: .medium, monospacedDigits: true)
        self.valueLabel.adjustsFontForContentSizeCategory = true
        self.valueLabel.textColor = .label
        self.valueLabel.numberOfLines = 0
        self.valueLabel.text = metric.value

        var arrangedSubviews: [UIView] = [titleRow, self.valueLabel]
        if let detail = metric.detail {
            self.detailLabel.font = .scaled(textStyle: .caption1, monospacedDigits: true)
            self.detailLabel.adjustsFontForContentSizeCategory = true
            self.detailLabel.textColor = .secondaryLabel
            self.detailLabel.numberOfLines = 0
            self.detailLabel.text = detail
            arrangedSubviews.append(self.detailLabel)
        }

        let stack = UIStackView(arrangedSubviews: arrangedSubviews)
        stack.axis = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: self.topAnchor),
            stack.bottomAnchor.constraint(equalTo: self.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: self.trailingAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
