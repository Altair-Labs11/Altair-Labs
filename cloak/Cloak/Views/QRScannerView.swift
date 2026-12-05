import SwiftUI
import VisionKit

/// Full-screen camera that reads the QR code `setup-cloak-server.sh` prints
/// and adds that location.
struct ScanServerView: View {
    @EnvironmentObject private var store: CloakStore
    @Environment(\.dismiss) private var dismiss
    /// Called after a location was added, so the caller can close too.
    var onAdded: () -> Void = {}

    @State private var error: String?
    @State private var lastRejected: String?

    static var isSupported: Bool { DataScannerViewController.isSupported }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                if DataScannerViewController.isAvailable {
                    QRScanner { payload in handle(payload) }
                        .ignoresSafeArea()
                } else {
                    ContentUnavailableView {
                        Label("Camera not available", systemImage: "camera.fill")
                    } description: {
                        Text("Allow camera access for Cloak in Settings ▸ Privacy & Security ▸ Camera.")
                    } actions: {
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    }
                }

                VStack(spacing: 6) {
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color.cloakWarn)
                    } else {
                        Text("Point the camera at the QR code your server printed.")
                    }
                    Text("Show it again on the server with: sudo cloak qr")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .padding(16)
                .frame(maxWidth: .infinity)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .padding(16)
            }
            .navigationTitle("Scan server QR code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }

    private func handle(_ payload: String) {
        guard payload != lastRejected else { return }
        do {
            try store.importServer(text: payload)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
            onAdded()
        } catch {
            lastRejected = payload
            self.error = error.localizedDescription
        }
    }
}

private struct QRScanner: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .accurate,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onScan: (String) -> Void
        init(onScan: @escaping (String) -> Void) { self.onScan = onScan }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let code) in items {
                if let payload = code.payloadStringValue {
                    onScan(payload)
                    return
                }
            }
        }
    }
}
