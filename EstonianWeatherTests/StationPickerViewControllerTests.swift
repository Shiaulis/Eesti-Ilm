//
//  StationPickerViewControllerTests.swift
//  EstonianWeatherTests
//

@testable import EstonianWeather
import Foundation
import Testing
import UIKit
import WeatherCore

@MainActor
struct StationPickerViewControllerTests {
    @Test func listsStationsWithCheckmarkOnSelectedStation() throws {
        let stations = [
            StationObservation(name: "Kuressaare linn", phenomenon: "Clear", airTemperature: 4.2),
            StationObservation(name: "Pärnu", phenomenon: "Light rain", airTemperature: 2.5),
            StationObservation(name: "Tallinn-Harku", phenomenon: "Light shower", airTemperature: 3.1),
        ]
        let controller = StationPickerViewController(
            stations: stations,
            selectedStationName: "Tallinn-Harku",
            locale: Locale(identifier: "en_US"),
            onSelectStation: { _ in }
        )
        let collectionView = try self.collectionView(in: controller)

        #expect(controller.title == String(localized: "Weather Station"))
        #expect(controller.navigationItem.largeTitleDisplayMode == .never)
        #expect(controller.navigationItem.searchController != nil)
        #expect(collectionView.numberOfSections == 1)
        #expect(collectionView.numberOfItems(inSection: 0) == 3)

        let parnuCell = try #require(
            collectionView.cellForItem(at: IndexPath(item: 1, section: 0)) as? UICollectionViewListCell
        )
        let parnuConfig = try #require(parnuCell.contentConfiguration as? StationRowContentConfiguration)
        #expect(parnuConfig.station.name == "Pärnu")
        #expect(parnuCell.accessories.isEmpty)
        #expect(!parnuCell.accessibilityTraits.contains(.selected))

        let tallinnCell = try #require(
            collectionView.cellForItem(at: IndexPath(item: 2, section: 0)) as? UICollectionViewListCell
        )
        let tallinnConfig = try #require(tallinnCell.contentConfiguration as? StationRowContentConfiguration)
        #expect(tallinnConfig.station.name == "Tallinn-Harku")
        #expect(tallinnCell.accessories.count == 1)
        #expect(tallinnCell.accessibilityTraits.contains(.selected))
        #expect(tallinnCell.accessibilityLabel == "Tallinn-Harku")
    }

    @Test func searchFiltersStationsAndShowsContentUnavailableWhenEmpty() throws {
        let stations = [
            StationObservation(name: "Kuressaare linn", airTemperature: 4.2),
            StationObservation(name: "Pärnu", airTemperature: 2.5),
            StationObservation(name: "Tallinn-Harku", airTemperature: 3.1),
        ]
        let controller = StationPickerViewController(
            stations: stations,
            selectedStationName: "Tallinn-Harku",
            locale: Locale(identifier: "et_EE"),
            onSelectStation: { _ in }
        )
        let collectionView = try self.collectionView(in: controller)
        let searchController = try #require(controller.navigationItem.searchController)

        searchController.searchBar.text = "parnu"
        controller.updateSearchResults(for: searchController)
        collectionView.layoutIfNeeded()

        #expect(collectionView.numberOfSections == 1)
        #expect(collectionView.numberOfItems(inSection: 0) == 1)
        #expect(collectionView.backgroundView == nil)

        searchController.searchBar.text = "NoSuchStation"
        controller.updateSearchResults(for: searchController)
        collectionView.layoutIfNeeded()

        #expect(collectionView.numberOfSections == 0)
        #expect(collectionView.backgroundView is UIContentUnavailableView)

        searchController.searchBar.text = ""
        controller.updateSearchResults(for: searchController)
        collectionView.layoutIfNeeded()

        #expect(collectionView.numberOfSections == 1)
        #expect(collectionView.numberOfItems(inSection: 0) == 3)
        #expect(collectionView.backgroundView == nil)
    }

    @Test func selectingStationInvokesCallback() throws {
        var selectedName: String?
        let stations = [
            StationObservation(name: "Pärnu", airTemperature: 2.5),
            StationObservation(name: "Tallinn-Harku", airTemperature: 3.1),
        ]
        let controller = StationPickerViewController(
            stations: stations,
            selectedStationName: "Tallinn-Harku",
            locale: Locale(identifier: "en_US"),
            onSelectStation: { selectedName = $0 }
        )
        let collectionView = try self.collectionView(in: controller)
        let delegate = try #require(collectionView.delegate)

        let parnuIndexPath = IndexPath(item: 0, section: 0)
        collectionView.selectItem(at: parnuIndexPath, animated: false, scrollPosition: [])
        delegate.collectionView?(collectionView, didSelectItemAt: parnuIndexPath)

        #expect(selectedName == "Pärnu")
        #expect(collectionView.indexPathsForSelectedItems?.isEmpty == true)
    }

    // MARK: - Helpers

    private func collectionView(in controller: StationPickerViewController) throws -> UICollectionView {
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        controller.view.layoutIfNeeded()

        let collectionView = try #require(
            controller.view.subviews.first(where: { $0 is UICollectionView }) as? UICollectionView
        )
        collectionView.layoutIfNeeded()
        return collectionView
    }
}
