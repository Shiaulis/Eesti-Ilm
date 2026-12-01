import Testing
@testable import WeatherCore

struct WeatherServiceTests {
    private let sut: WeatherService

    init() {
        self.sut = WeatherService()
    }

    @Test
    func example() async throws {
        _ = try await self.sut.getForecasts(for: .estonian)
    }

    @Test
    func observations() async throws {
        let snapshot = try await self.sut.getObservations()
        #expect(!snapshot.stations.isEmpty)
    }
}
