import AVFoundation
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit
import VisionKit

/// Encodes/decodes opaque FoodLoop QR payloads (ZERO PII — Spec Section 10.2).
public enum PickupQRPayload {
    public static let scheme = "foodloop"
    public static let host = "pickup"

    /// Builds an opaque deep link containing ONLY the 256-bit single-use token.
    public static func encode(rawToken: String) -> String {
        "foodloop://pickup?t=\(rawToken)"
    }

    /// Extracts raw token from either `foodloop://pickup?t=...` or a bare opaque token string.
    public static func extractToken(from scannedText: String) -> String? {
        let trimmed = scannedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let url = URL(string: trimmed),
           url.scheme?.lowercased() == scheme,
           let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let token = components.queryItems?.first(where: { $0.name == "t" })?.value,
           !token.isEmpty
        {
            return token
        }

        // If the scanned text is not a #FL reference code, treat as raw opaque token
        if !trimmed.hasPrefix("#FL") && !trimmed.hasPrefix("FL") {
            return trimmed
        }
        return nil
    }
}

/// Generates crisp high-contrast QR Code UIImages for Pickup Pass display.
public enum QRCodeGenerator {
    private static let context = CIContext()

    public static func generateImage(from payload: String, scale: CGFloat = 10) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "M"

        guard let outputImage = filter.outputImage else { return nil }
        let transformed = outputImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cgImage = context.createCGImage(transformed, from: transformed.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// SwiftUI QR Code card view.
public struct PickupQRCodeView: View {
    let rawToken: String
    var size: CGFloat = 210

    public init(rawToken: String, size: CGFloat = 210) {
        self.rawToken = rawToken
        self.size = size
    }

    public var body: some View {
        let payload = PickupQRPayload.encode(rawToken: rawToken)
        if let uiImage = QRCodeGenerator.generateImage(from: payload) {
            Image(uiImage: uiImage)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .padding(14)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(FoodLoopColors.border, lineWidth: 1)
                )
                .accessibilityLabel(FL.t("คิวอาร์โค้ดสำหรับยืนยันการรับอาหาร", "Single-use pickup verification QR code"))
        } else {
            RoundedRectangle(cornerRadius: 16)
                .fill(FoodLoopColors.mutedSurface)
                .frame(width: size, height: size)
                .overlay(Text(FL.t("ไม่สามารถสร้าง QR ได้", "Unable to generate QR")).font(.caption))
        }
    }
}

/// VisionKit DataScanner wrapper for physical devices with graceful simulator fallback.
public struct QRScannerCameraView: UIViewControllerRepresentable {
    let onScannedCode: (String) -> Void

    public init(onScannedCode: @escaping (String) -> Void) {
        self.onScannedCode = onScannedCode
    }

    public static var isHardwareScannerSupported: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    public static var isTorchAvailable: Bool {
        guard let device = AVCaptureDevice.default(for: .video) else { return false }
        return device.hasTorch
    }

    public static func setTorch(enabled: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = enabled ? .on : .off
            device.unlockForConfiguration()
        } catch {}
    }

    public func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .accurate,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        try? controller.startScanning()
        return controller
    }

    public func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {}

    public static func dismantleUIViewController(_ uiViewController: DataScannerViewController, coordinator: Coordinator) {
        uiViewController.stopScanning()
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(onScannedCode: onScannedCode)
    }

    public final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private let onScannedCode: (String) -> Void
        private var lastScannedPayload: String?
        private var lastScanTime: Date = .distantPast

        init(onScannedCode: @escaping (String) -> Void) {
            self.onScannedCode = onScannedCode
        }

        public func dataScanner(
            _ dataScanner: DataScannerViewController,
            didAdd addedItems: [RecognizedItem],
            allItems: [RecognizedItem]
        ) {
            for item in addedItems {
                if case .barcode(let barcode) = item,
                   let payload = barcode.payloadStringValue,
                   !payload.isEmpty
                {
                    let now = Date()
                    if payload != lastScannedPayload || now.timeIntervalSince(lastScanTime) > 2.5 {
                        lastScannedPayload = payload
                        lastScanTime = now
                        onScannedCode(payload)
                    }
                    break
                }
            }
        }
    }
}

/// Perfectly symmetrical 4-corner L-shaped optical camera viewfinder brackets (no uneven dashed lines).
public struct ScannerCornerBracketsShape: Shape {
    public var cornerRadius: CGFloat
    public var armLength: CGFloat

    public init(cornerRadius: CGFloat = 16, armLength: CGFloat = 28) {
        self.cornerRadius = cornerRadius
        self.armLength = armLength
    }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let r = min(cornerRadius, min(rect.width, rect.height) / 4)
        let arm = min(armLength, min(rect.width, rect.height) / 2.6)

        // Top-left corner
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addArc(
            center: CGPoint(x: rect.minX + r, y: rect.minY + r),
            radius: r,
            startAngle: .degrees(180),
            endAngle: .degrees(270),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))

        // Top-right corner
        path.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addArc(
            center: CGPoint(x: rect.maxX - r, y: rect.minY + r),
            radius: r,
            startAngle: .degrees(270),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))

        // Bottom-right corner
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addArc(
            center: CGPoint(x: rect.maxX - r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(0),
            endAngle: .degrees(90),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))

        // Bottom-left corner
        path.move(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addArc(
            center: CGPoint(x: rect.minX + r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(90),
            endAngle: .degrees(180),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - arm))

        return path
    }
}
