//
//  ObservationsParserTests.swift
//  WeatherCoreTests
//

import Foundation
import Networking
import os
import Testing
@testable import WeatherCore

struct ObservationsParserTests {

    // MARK: - Parser Tests

    @Test
    func decodeObservations_parsesTimestampAndAllStations() async throws {
        let observations = try await Self.decode(Self.sampleObservationsXML)

        #expect(observations.timestamp == 1_796_124_818)
        #expect(observations.stations.count == 8)
        #expect(observations.stations.map(\.name) == [
            "Tallinn-Harku",
            "Pärnu",
            "Pirita",
            "Kuressaare linn",
            "Peipsi poijaam",
            "Peipsi poijaam",
            "Uue-Lõve",
            "Uue-Lõve",
        ])
    }

    @Test
    func decodeObservations_parsesStationWithEmptyWaterTags() async throws {
        let observations = try await Self.decode(Self.sampleObservationsXML)
        let station = try #require(observations.stations.first)

        #expect(station.name == "Tallinn-Harku")
        #expect(station.wmoCode == "26038")
        #expect(station.longitude == 24.602891666624284)
        #expect(station.latitude == 59.398122222355134)
        #expect(station.phenomenon == "Light shower")
        #expect(station.visibility == 5)
        #expect(station.precipitations == 0.1)
        #expect(station.airPressure == 1022.7)
        #expect(station.relativeHumidity == 96.3)
        #expect(station.airTemperature == 3.1)
        #expect(station.windDirection == 214)
        #expect(station.windSpeed == 3.6)
        #expect(station.windSpeedMax == 5.5)
        #expect(station.waterLevel == nil)
        #expect(station.waterLevelEH2000 == nil)
        #expect(station.waterTemperature == nil)
        #expect(station.uvIndex == nil)
        #expect(station.sunshineDuration == 0)
        #expect(station.globalRadiation == 11)
    }

    @Test
    func decodeObservations_parsesEmptyAndMissingTagsAsNil() async throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <observations timestamp="1796124818">
            <station>
                <name>Partial</name>
                <wmocode></wmocode>
                <phenomenon>   </phenomenon>
                <airtemperature></airtemperature>
                <watertemperature/>
            </station>
        </observations>
        """

        let observations = try await Self.decode(xml)
        let station = try #require(observations.stations.first)

        #expect(station.name == "Partial")
        #expect(station.wmoCode == nil)
        #expect(station.longitude == nil)
        #expect(station.latitude == nil)
        #expect(station.phenomenon == nil)
        #expect(station.airTemperature == nil)
        #expect(station.waterTemperature == nil)
        #expect(station.globalRadiation == nil)
    }

    @Test
    func decodeObservations_trimsWhitespaceAroundValues() async throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <observations timestamp=" 1796124818 ">
            <station>
                <name>
                    Tallinn-Harku
                </name>
                <phenomenon> Light shower </phenomenon>
                <airtemperature> -3.4 </airtemperature>
            </station>
        </observations>
        """

        let observations = try await Self.decode(xml)
        let station = try #require(observations.stations.first)

        #expect(observations.timestamp == 1_796_124_818)
        #expect(station.name == "Tallinn-Harku")
        #expect(station.phenomenon == "Light shower")
        #expect(station.airTemperature == -3.4)
    }

    @Test
    func decodeObservations_turnsUnreadableNumbersIntoNil() async throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <observations timestamp="1796124818">
            <station>
                <name>Broken sensor</name>
                <airtemperature>n/a</airtemperature>
                <windspeed>nan</windspeed>
                <airpressure>inf</airpressure>
                <relativehumidity>81</relativehumidity>
            </station>
        </observations>
        """

        let observations = try await Self.decode(xml)
        let station = try #require(observations.stations.first)

        #expect(station.airTemperature == nil)
        #expect(station.windSpeed == nil)
        #expect(station.airPressure == nil)
        #expect(station.relativeHumidity == 81)
    }

    @Test
    func decodeObservations_parsesFeedWithoutStations() async throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <observations timestamp="1796124818"></observations>
        """

        let observations = try await Self.decode(xml)

        #expect(observations.timestamp == 1_796_124_818)
        #expect(observations.stations.isEmpty)
    }

    // MARK: - Parser Error Tests

    @Test(arguments: [
        "",
        "Not XML at all",
        "<observations timestamp=\"1796124818\"><station><name>Tallinn-Harku</station></observations>",
    ])
    func decodeObservations_throwsForMalformedXML(xml: String) async {
        await #expect(throws: (any Error).self) {
            try await Self.decode(xml)
        }
    }

    @Test
    func decodeObservations_throwsWhenRootElementIsMissing() async {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <forecasts><forecast date="2026-11-25"></forecast></forecasts>
        """

        await #expect(throws: ObservationsDecodingError.missingObservations) {
            try await Self.decode(xml)
        }
    }

    @Test
    func decodeObservations_throwsWhenTimestampIsMissing() async {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <observations><station><name>Tallinn-Harku</name></station></observations>
        """

        await #expect(throws: ObservationsDecodingError.invalidTimestamp(nil)) {
            try await Self.decode(xml)
        }
    }

    @Test(arguments: ["", "yesterday", "2026-12-01T13:00:00Z", "inf"])
    func decodeObservations_throwsWhenTimestampIsInvalid(timestamp: String) async {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <observations timestamp="\(timestamp)"><station><name>Tallinn-Harku</name></station></observations>
        """

        await #expect(throws: ObservationsDecodingError.invalidTimestamp(timestamp)) {
            try await Self.decode(xml)
        }
    }

    // MARK: - Conversion Tests

    @Test
    func snapshot_convertsTimestampToDate() async throws {
        let snapshot = try await Self.snapshot(Self.sampleObservationsXML)

        #expect(snapshot.date == Date(timeIntervalSince1970: 1_796_124_818))
    }

    @Test
    func snapshot_convertsFullyReportingStation() async throws {
        let snapshot = try await Self.snapshot(Self.sampleObservationsXML)
        let station = try #require(snapshot.station(named: "Pärnu"))

        #expect(station == StationObservation(
            name: "Pärnu",
            wmoCode: "41803",
            coordinates: StationCoordinates(latitude: 58.38456666634923, longitude: 24.485197221899487),
            phenomenon: "Light rain",
            visibility: 2,
            precipitation: 0.1,
            airPressure: 1025,
            relativeHumidity: 97.4,
            airTemperature: 2.5,
            windDirection: 176,
            windSpeed: 6.5,
            maximumWindSpeed: 10.6,
            waterLevel: 3,
            waterLevelEH2000: 48,
            waterTemperature: 0.7,
            uvIndex: 0,
            sunshineDuration: 0,
            globalRadiation: 7.21
        ))
    }

    @Test
    func snapshot_convertsCoastalStationWithEmptyTags() async throws {
        let snapshot = try await Self.snapshot(Self.sampleObservationsXML)
        let station = try #require(snapshot.station(named: "Pirita"))

        #expect(station.wmoCode == "86094")
        #expect(station.coordinates == StationCoordinates(latitude: 59.46884166597881, longitude: 24.820755554963064))
        #expect(station.phenomenon == nil)
        #expect(station.visibility == nil)
        #expect(station.precipitation == nil)
        #expect(station.airPressure == nil)
        #expect(station.relativeHumidity == nil)
        #expect(station.airTemperature == 3.2)
        #expect(station.windDirection == 204)
        #expect(station.windSpeed == 5.8)
        #expect(station.maximumWindSpeed == 8.1)
        #expect(station.waterLevel == nil)
        #expect(station.waterLevelEH2000 == 30)
        #expect(station.waterTemperature == 3.3)
        #expect(station.uvIndex == nil)
        #expect(station.sunshineDuration == nil)
        #expect(station.globalRadiation == nil)
    }

    @Test
    func snapshot_treatsEmptyAndZeroWMOCodesAsMissing() async throws {
        let snapshot = try await Self.snapshot(Self.sampleObservationsXML)

        let emptyCodeStation = try #require(snapshot.station(named: "Kuressaare linn"))
        let zeroCodeStation = try #require(snapshot.station(named: "Peipsi poijaam"))

        #expect(emptyCodeStation.wmoCode == nil)
        #expect(zeroCodeStation.wmoCode == nil)
        #expect(snapshot.station(named: "Tallinn-Harku")?.wmoCode == "26038")
    }

    @Test
    func snapshot_removesExactDuplicatesAndKeepsFeedOrder() async throws {
        let snapshot = try await Self.snapshot(Self.sampleObservationsXML)

        #expect(snapshot.stations.map(\.name) == [
            "Tallinn-Harku",
            "Pärnu",
            "Pirita",
            "Kuressaare linn",
            "Peipsi poijaam",
            "Uue-Lõve",
            "Uue-Lõve",
        ])
    }

    @Test
    func snapshot_dropsStationsWithoutNameAndInvalidCoordinates() async throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <observations timestamp="1796124818">
            <station>
                <name></name>
                <airtemperature>1.5</airtemperature>
            </station>
            <station>
                <airtemperature>2.5</airtemperature>
            </station>
            <station>
                <name>Out of range</name>
                <longitude>24.6</longitude>
                <latitude>95.0</latitude>
            </station>
            <station>
                <name>Missing longitude</name>
                <longitude></longitude>
                <latitude>59.4</latitude>
            </station>
        </observations>
        """

        let snapshot = try await Self.snapshot(xml)

        #expect(snapshot.stations.map(\.name) == ["Out of range", "Missing longitude"])
        #expect(snapshot.stations.allSatisfy { $0.coordinates == nil })
    }

    // MARK: - Snapshot Helper Tests

    @Test
    func stationsWithAirTemperature_keepsOnlyStationsReportingAirTemperature() async throws {
        let snapshot = try await Self.snapshot(Self.sampleObservationsXML)

        #expect(snapshot.stationsWithAirTemperature.map(\.name) == [
            "Tallinn-Harku",
            "Pärnu",
            "Pirita",
            "Kuressaare linn",
            "Uue-Lõve",
        ])
        #expect(snapshot.stationsWithAirTemperature.allSatisfy { $0.airTemperature != nil })
    }

    @Test
    func stationsWithWaterTemperature_keepsOnlyStationsReportingWaterTemperature() async throws {
        let snapshot = try await Self.snapshot(Self.sampleObservationsXML)

        #expect(snapshot.stationsWithWaterTemperature.map(\.name) == ["Pärnu", "Pirita", "Uue-Lõve"])
    }

    @Test
    func stationNamed_ignoresCaseAndSurroundingWhitespace() async throws {
        let snapshot = try await Self.snapshot(Self.sampleObservationsXML)

        #expect(snapshot.station(named: "Tallinn-Harku")?.airTemperature == 3.1)
        #expect(snapshot.station(named: "  tallinn-harku \n")?.airTemperature == 3.1)
        #expect(snapshot.station(named: "PÄRNU")?.wmoCode == "41803")
    }

    @Test
    func stationNamed_prefersDuplicateReportingAirTemperature() async throws {
        let snapshot = try await Self.snapshot(Self.sampleObservationsXML)
        let station = try #require(snapshot.station(named: "Uue-Lõve"))

        #expect(station.wmoCode == "41080")
        #expect(station.airTemperature == 4.1)
    }

    @Test
    func stationNamed_fallsBackToFirstMatchWithoutAirTemperature() async throws {
        let snapshot = try await Self.snapshot(Self.sampleObservationsXML)
        let station = try #require(snapshot.station(named: "Peipsi poijaam"))

        #expect(station.airTemperature == nil)
        #expect(station.coordinates == StationCoordinates(latitude: 58.83444444411111, longitude: 27.323611110444443))
    }

    @Test(arguments: ["", "   ", "Tallinn", "Unknown station"])
    func stationNamed_returnsNilForUnknownOrBlankNames(name: String) async throws {
        let snapshot = try await Self.snapshot(Self.sampleObservationsXML)

        #expect(snapshot.station(named: name) == nil)
    }

    @Test
    func stationWMOCode_returnsFirstMatchingStation() async throws {
        let snapshot = try await Self.snapshot(Self.sampleObservationsXML)

        #expect(snapshot.station(wmoCode: "26038")?.name == "Tallinn-Harku")
        #expect(snapshot.station(wmoCode: " 41803 ")?.name == "Pärnu")
        #expect(snapshot.station(wmoCode: "41156")?.coordinates?.longitude == 22.834081944092567)
    }

    @Test(arguments: ["", "0", "00", "99999"])
    func stationWMOCode_returnsNilForUnknownOrPlaceholderCodes(wmoCode: String) async throws {
        let snapshot = try await Self.snapshot(Self.sampleObservationsXML)

        #expect(snapshot.station(wmoCode: wmoCode) == nil)
    }

    // MARK: - Weather Service Tests

    @Test
    func weatherService_returnsObservationSnapshot() async throws {
        let client = StubObservationsNetworkClient(result: .success(Data(Self.sampleObservationsXML.utf8)))
        let service = WeatherService(networkClient: client, forecastsParser: SWXMLHashXMLParser())

        let snapshot = try await service.getObservations()

        #expect(snapshot.date == Date(timeIntervalSince1970: 1_796_124_818))
        #expect(snapshot.stations.count == 7)
        #expect(snapshot.station(named: "Tallinn-Harku")?.phenomenon == "Light shower")
    }

    @Test
    func weatherService_propagatesNetworkErrors() async {
        let client = StubObservationsNetworkClient(result: .failure(.offline))
        let service = WeatherService(networkClient: client, forecastsParser: SWXMLHashXMLParser())

        await #expect(throws: StubNetworkError.offline) {
            try await service.getObservations()
        }
    }

    @Test
    func weatherService_propagatesParsingErrors() async {
        let xml = "<observations><station><name>Tallinn-Harku</name></station></observations>"
        let client = StubObservationsNetworkClient(result: .success(Data(xml.utf8)))
        let service = WeatherService(networkClient: client, forecastsParser: SWXMLHashXMLParser())

        await #expect(throws: ObservationsDecodingError.invalidTimestamp(nil)) {
            try await service.getObservations()
        }
    }

    // MARK: - Helpers

    private static func decode(_ xml: String) async throws -> Observations {
        try await SWXMLHashXMLParser().decodeObservations(from: Data(xml.utf8))
    }

    private static func snapshot(_ xml: String) async throws -> ObservationSnapshot {
        try await ObservationSnapshot(from: self.decode(xml))
    }

    // MARK: - Sample Data

    private static let sampleObservationsXML = """
    <?xml version="1.0" encoding="UTF-8"?>
    <observations timestamp="1796124818">
        <station>
            <name>Tallinn-Harku</name>
            <wmocode>26038</wmocode>
            <longitude>24.602891666624284</longitude>
            <latitude>59.398122222355134</latitude>
            <phenomenon>Light shower</phenomenon>
            <visibility>5</visibility>
            <precipitations>0.1</precipitations>
            <airpressure>1022.7</airpressure>
            <relativehumidity>96.3</relativehumidity>
            <airtemperature>3.1</airtemperature>
            <winddirection>214</winddirection>
            <windspeed>3.6</windspeed>
            <windspeedmax>5.5</windspeedmax>
            <waterlevel></waterlevel>
            <waterlevel_eh2000></waterlevel_eh2000>
            <watertemperature></watertemperature>
            <uvindex></uvindex>
            <sunshineduration>0</sunshineduration>
            <globalradiation>11</globalradiation>
        </station>
        <station>
            <name>Pärnu</name>
            <wmocode>41803</wmocode>
            <longitude>24.485197221899487</longitude>
            <latitude>58.38456666634923</latitude>
            <phenomenon>Light rain</phenomenon>
            <visibility>2</visibility>
            <precipitations>0.1</precipitations>
            <airpressure>1025</airpressure>
            <relativehumidity>97.4</relativehumidity>
            <airtemperature>2.5</airtemperature>
            <winddirection>176</winddirection>
            <windspeed>6.5</windspeed>
            <windspeedmax>10.6</windspeedmax>
            <waterlevel>3</waterlevel>
            <waterlevel_eh2000>48</waterlevel_eh2000>
            <watertemperature>0.7</watertemperature>
            <uvindex>0</uvindex>
            <sunshineduration>0</sunshineduration>
            <globalradiation>7.21</globalradiation>
        </station>
        <station>
            <name>Pirita</name>
            <wmocode>86094</wmocode>
            <longitude>24.820755554963064</longitude>
            <latitude>59.46884166597881</latitude>
            <phenomenon></phenomenon>
            <visibility></visibility>
            <precipitations></precipitations>
            <airpressure></airpressure>
            <relativehumidity></relativehumidity>
            <airtemperature>3.2</airtemperature>
            <winddirection>204</winddirection>
            <windspeed>5.8</windspeed>
            <windspeedmax>8.1</windspeedmax>
            <waterlevel></waterlevel>
            <waterlevel_eh2000>30</waterlevel_eh2000>
            <watertemperature>3.3</watertemperature>
            <uvindex></uvindex>
            <sunshineduration></sunshineduration>
            <globalradiation></globalradiation>
        </station>
        <station>
            <name>Kuressaare linn</name>
            <wmocode></wmocode>
            <longitude>22.48944444411111</longitude>
            <latitude>58.26416666666667</latitude>
            <phenomenon></phenomenon>
            <visibility></visibility>
            <precipitations></precipitations>
            <airpressure></airpressure>
            <relativehumidity>94</relativehumidity>
            <airtemperature>4</airtemperature>
            <winddirection></winddirection>
            <windspeed></windspeed>
            <windspeedmax></windspeedmax>
            <waterlevel></waterlevel>
            <waterlevel_eh2000></waterlevel_eh2000>
            <watertemperature></watertemperature>
            <uvindex></uvindex>
            <sunshineduration></sunshineduration>
            <globalradiation></globalradiation>
        </station>
        <station>
            <name>Peipsi poijaam</name>
            <wmocode>0</wmocode>
            <longitude>27.323611110444443</longitude>
            <latitude>58.83444444411111</latitude>
            <phenomenon></phenomenon>
            <visibility></visibility>
            <precipitations></precipitations>
            <airpressure></airpressure>
            <relativehumidity></relativehumidity>
            <airtemperature></airtemperature>
            <winddirection></winddirection>
            <windspeed></windspeed>
            <windspeedmax></windspeedmax>
            <waterlevel></waterlevel>
            <waterlevel_eh2000></waterlevel_eh2000>
            <watertemperature></watertemperature>
            <uvindex></uvindex>
            <sunshineduration></sunshineduration>
            <globalradiation></globalradiation>
        </station>
        <station>
            <name>Peipsi poijaam</name>
            <wmocode>0</wmocode>
            <longitude>27.323611110444443</longitude>
            <latitude>58.83444444411111</latitude>
            <phenomenon></phenomenon>
            <visibility></visibility>
            <precipitations></precipitations>
            <airpressure></airpressure>
            <relativehumidity></relativehumidity>
            <airtemperature></airtemperature>
            <winddirection></winddirection>
            <windspeed></windspeed>
            <windspeedmax></windspeedmax>
            <waterlevel></waterlevel>
            <waterlevel_eh2000></waterlevel_eh2000>
            <watertemperature></watertemperature>
            <uvindex></uvindex>
            <sunshineduration></sunshineduration>
            <globalradiation></globalradiation>
        </station>
        <station>
            <name>Uue-Lõve</name>
            <wmocode>41156</wmocode>
            <longitude>22.834081944092567</longitude>
            <latitude>58.35654388904572</latitude>
            <phenomenon></phenomenon>
            <visibility></visibility>
            <precipitations></precipitations>
            <airpressure></airpressure>
            <relativehumidity></relativehumidity>
            <airtemperature></airtemperature>
            <winddirection></winddirection>
            <windspeed></windspeed>
            <windspeedmax></windspeedmax>
            <waterlevel></waterlevel>
            <waterlevel_eh2000></waterlevel_eh2000>
            <watertemperature></watertemperature>
            <uvindex></uvindex>
            <sunshineduration></sunshineduration>
            <globalradiation></globalradiation>
        </station>
        <station>
            <name>Uue-Lõve</name>
            <wmocode>41080</wmocode>
            <longitude>23.425647222064182</longitude>
            <latitude>58.90451111104753</latitude>
            <phenomenon></phenomenon>
            <visibility></visibility>
            <precipitations></precipitations>
            <airpressure></airpressure>
            <relativehumidity></relativehumidity>
            <airtemperature>4.1</airtemperature>
            <winddirection></winddirection>
            <windspeed></windspeed>
            <windspeedmax></windspeedmax>
            <waterlevel>58</waterlevel>
            <waterlevel_eh2000></waterlevel_eh2000>
            <watertemperature>3.9</watertemperature>
            <uvindex></uvindex>
            <sunshineduration></sunshineduration>
            <globalradiation></globalradiation>
        </station>
    </observations>
    """
}

// MARK: - Endpoint Tests

@Suite(.serialized)
struct ObservationsEndpointTests {

    @Test
    func getObservationData_requestsObservationsFeedEndpoint() async throws {
        ObservationsCapturingURLProtocol.reset()
        defer { ObservationsCapturingURLProtocol.reset() }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ObservationsCapturingURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = URLSessionNetworkClient(urlSession: session)

        let data = try await client.getObservationData()
        #expect(data == ObservationsCapturingURLProtocol.stubBody)

        let capturedRequest = try #require(ObservationsCapturingURLProtocol.lastRequest)
        let url = try #require(capturedRequest.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))

        #expect(capturedRequest.httpMethod == "GET")
        #expect(components.scheme == "https")
        #expect(components.host == "ilmateenistus.ee")
        #expect(components.path == "/ilma_andmed/xml/observations.php")
        #expect(components.queryItems == nil)
    }
}

// MARK: - Stubs

private final class ObservationsCapturingURLProtocol: URLProtocol {
    static let stubBody = Data("<observations timestamp=\"1796124818\"/>".utf8)

    private static let storage = OSAllocatedUnfairLock<URLRequest?>(initialState: nil)

    static var lastRequest: URLRequest? {
        self.storage.withLock { $0 }
    }

    static func reset() {
        self.storage.withLock { $0 = nil }
    }

    override class func canInit(with _: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let capturedRequest = self.request
        Self.storage.withLock { $0 = capturedRequest }

        guard let url = capturedRequest.url,
              let response = HTTPURLResponse(
                  url: url,
                  statusCode: 200,
                  httpVersion: "HTTP/1.1",
                  headerFields: ["Content-Type": "text/xml; charset=UTF-8"]
              )
        else {
            self.client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        self.client?.urlProtocol(self, didLoad: Self.stubBody)
        self.client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private enum StubNetworkError: Error {
    case offline
}

private nonisolated struct StubObservationsNetworkClient: WeatherNetworkClient, Sendable {
    let result: Result<Data, StubNetworkError>

    func getForecastData(for _: WeatherLanguage) async throws -> Data {
        try self.result.get()
    }

    func getObservationData() async throws -> Data {
        try self.result.get()
    }
}
