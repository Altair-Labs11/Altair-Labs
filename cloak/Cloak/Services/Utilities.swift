import Foundation
import CoreImage.CIFilterBuiltins
import CoreLocation
import UIKit

/// What the internet currently thinks your location is, based on your IP address.
struct IPInfo: Decodable, Equatable {
    let ip: String
    let city: String?
    let region: String?
    let country: String?
    let org: String?

    var place: String {
        [city, country].compactMap { $0 }.joined(separator: ", ")
    }
}

enum IPLocationService {
    static func fetch() async throws -> IPInfo {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.timeoutIntervalForRequest = 8
        let session = URLSession(configuration: config)
        var request = URLRequest(url: URL(string: "https://ipinfo.io/json")!)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(IPInfo.self, from: data)
    }
}

enum QRCode {
    static func image(for string: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cgImage = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// GPX waypoint files: Xcode and pymobiledevice3 use these to move a connected iPhone's GPS.
enum GPXExporter {
    static func gpx(name: String, coordinate: CLLocationCoordinate2D) -> String {
        let safeName = name
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.1" creator="Cloak" xmlns="http://www.topografix.com/GPX/1/1">
          <wpt lat="\(String(format: "%.6f", coordinate.latitude))" lon="\(String(format: "%.6f", coordinate.longitude))">
            <name>\(safeName)</name>
          </wpt>
        </gpx>

        """
    }

    static func file(name: String, coordinate: CLLocationCoordinate2D) throws -> URL {
        let fileName = name.filter { $0.isLetter || $0.isNumber || $0 == " " }
            .trimmingCharacters(in: .whitespaces)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(fileName.isEmpty ? "Location" : fileName)
            .appendingPathExtension("gpx")
        try gpx(name: name, coordinate: coordinate).write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}
