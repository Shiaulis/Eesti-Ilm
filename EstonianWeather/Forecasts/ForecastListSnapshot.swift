//
//  ForecastListSnapshot.swift
//  EstonianWeather
//

import UIKit
import WeatherCore

nonisolated enum ForecastListSection: Hashable, Sendable {
    case currentWeather
    /// A forecast day, identified by `ForecastConfiguration.id`.
    case forecast(UUID)
    case disclaimer
}

nonisolated enum ForecastListItem: Hashable, Sendable {
    case currentWeather
    /// The night part of the forecast with this `ForecastConfiguration.id`.
    case night(UUID)
    /// The day part of the forecast with this `ForecastConfiguration.id`.
    case day(UUID)
    case disclaimer
}

nonisolated enum ForecastListSnapshot {
    /// Optional current-weather section at the top, followed by one section per forecast day (night, then day),
    /// and the disclaimer section if requested.
    static func make(
        includesCurrentWeather: Bool = false,
        forecasts: [ForecastConfiguration],
        includesDisclaimer: Bool
    ) -> NSDiffableDataSourceSnapshot<ForecastListSection, ForecastListItem> {
        var snapshot = NSDiffableDataSourceSnapshot<ForecastListSection, ForecastListItem>()

        if includesCurrentWeather {
            snapshot.appendSections([.currentWeather])
            snapshot.appendItems([.currentWeather])
        }

        for forecast in forecasts {
            snapshot.appendSections([.forecast(forecast.id)])
            snapshot.appendItems([.night(forecast.id), .day(forecast.id)])
        }

        if includesDisclaimer {
            snapshot.appendSections([.disclaimer])
            snapshot.appendItems([.disclaimer])
        }

        return snapshot
    }
}
