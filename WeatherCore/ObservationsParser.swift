//
//  ObservationsParser.swift
//  WeatherCore
//

import Foundation
import SWXMLHash

nonisolated protocol ObservationsParser {

    func decodeObservations(from xmlData: Data) async throws -> Observations
}

extension SWXMLHashXMLParser: ObservationsParser {

    func decodeObservations(from xmlData: Data) async throws -> Observations {
        let xml = self.parser.parse(xmlData)
        if case let .parsingError(error) = xml {
            throw error
        }

        let observations = xml["observations"]
        guard observations.element != nil else {
            throw ObservationsDecodingError.missingObservations
        }

        return try observations.value()
    }
}
