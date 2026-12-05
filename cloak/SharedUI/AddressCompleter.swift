import Foundation
import MapKit

/// Suggests addresses and places as you type, like Apple Maps' search box.
/// Used by Cloak's GPS screen on iPhone and by the Cloak GPS Mac app.
@MainActor
final class AddressCompleter: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    /// Bind the search field to this; suggestions update as it changes.
    @Published var query = "" {
        didSet { update() }
    }
    @Published private(set) var suggestions: [MKLocalSearchCompletion] = []

    private let completer = MKLocalSearchCompleter()
    /// Set after a suggestion is picked, so late results don't pop the list back open.
    private var dismissed = false

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    /// Hides the suggestions without clearing what was typed (after picking one).
    func dismiss() {
        dismissed = true
        suggestions = []
    }

    /// Turns a suggestion into a coordinate and a short name for the pin.
    func resolve(_ suggestion: MKLocalSearchCompletion) async -> (coordinate: CLLocationCoordinate2D, name: String)? {
        let search = MKLocalSearch(request: MKLocalSearch.Request(completion: suggestion))
        guard let item = try? await search.start().mapItems.first else { return nil }
        return (Self.coordinate(of: item), suggestion.title)
    }

    /// For pressing Return: resolves the top suggestion, or searches the raw text.
    func resolveTyped() async -> (coordinate: CLLocationCoordinate2D, name: String)? {
        if let first = suggestions.first { return await resolve(first) }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        guard let item = try? await MKLocalSearch(request: request).start().mapItems.first else { return nil }
        return (Self.coordinate(of: item), item.name ?? text)
    }

    private func update() {
        dismissed = false
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            completer.cancel()
            suggestions = []
        } else {
            completer.queryFragment = text
        }
    }

    private static func coordinate(of item: MKMapItem) -> CLLocationCoordinate2D {
        if #available(iOS 26, macOS 26, *) {
            return item.location.coordinate
        } else {
            return item.placemark.coordinate
        }
    }

    // MARK: MKLocalSearchCompleterDelegate (called on the main thread)

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        MainActor.assumeIsolated {
            guard !dismissed, !query.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            suggestions = Array(completer.results.prefix(8))
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        MainActor.assumeIsolated { suggestions = [] }
    }
}
