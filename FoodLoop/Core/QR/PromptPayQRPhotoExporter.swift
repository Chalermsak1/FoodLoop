import Photos
import SwiftUI
import UIKit

/// Result of exporting a Thai PromptPay QR card to the user's iOS Photo Library.
public enum PromptPayPhotoSaveOutcome: Equatable, Sendable {
    case saved
    case permissionDenied
    case renderFailed
    case saveFailed(String)

    @MainActor
    public var localizedMessage: String {
        switch self {
        case .saved:
            return FL.t(
                "บันทึกภาพ QR ลงอัลบั้มรูปแล้ว · เปิดแอปธนาคารเพื่อสแกนได้เลย",
                "Saved PromptPay QR to Photos — import it in your banking app"
            )
        case .permissionDenied:
            return FL.t(
                "กรุณาอนุญาตการบันทึกรูปภาพใน Settings > FoodLoop > รูปภาพ",
                "Please enable Photos access in Settings > FoodLoop > Photos"
            )
        case .renderFailed:
            return FL.t(
                "ไม่สามารถสร้างภาพ QR ได้ กรุณาลองใหม่อีกครั้ง",
                "Could not render QR slip image. Please try again."
            )
        case .saveFailed(let detail):
            return FL.t(
                "บันทึกรูปภาพไม่สำเร็จ: \(detail)",
                "Failed to save QR image: \(detail)"
            )
        }
    }
}

/// High-contrast, authentic Thai QR Payment card rendered via `ImageRenderer` for direct import
/// inside K PLUS, SCB EASY, Krungthai NEXT, KMA, Bangkok Bank, and TrueMoney banking apps.
public struct ThaiPromptPayExportSlipView: View {
    public let transaction: PromptPayTransaction
    public let qrImage: UIImage

    public init(transaction: PromptPayTransaction, qrImage: UIImage) {
        self.transaction = transaction
        self.qrImage = qrImage
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Top Authentic Thai QR Payment Banner
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 40, height: 40)
                    Image(systemName: "qrcode.viewfinder")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(Color(hex: 0x113566))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("THAI QR PAYMENT · PROMPTPAY")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(0.5)
                        .foregroundStyle(Color(hex: 0x9AD1FF))
                    Text("FoodLoop Thailand (Escrow)")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                Text("฿0 Fee")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(Color(hex: 0x0E3D23))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color(hex: 0x8CF7AE))
                    .clipShape(Capsule())
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x0B2347), Color(hex: 0x113566), Color(hex: 0x0F5D33)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            // Crisp White Paper QR Body (generous quiet zone for reliable bank-app gallery scanning)
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text(transaction.listingTitle)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color(hex: 0x122219))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    Text("\(FL.providerName(transaction.providerName)) · \(transaction.quantity) \(transaction.quantity == 1 ? "set" : "sets")")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(hex: 0x4E6156))
                }

                Text(THBFormatter.format(satang: transaction.amountSatang))
                    .font(.system(size: 32, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: 0x113566))

                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 248, height: 248)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color(hex: 0x113566).opacity(0.18), lineWidth: 1.5)
                        )

                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 212, height: 212)

                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white)
                            .frame(width: 34, height: 34)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(hex: 0x113566))
                            .frame(width: 28, height: 28)
                        Image(systemName: "leaf.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color(hex: 0x7CFF9E))
                    }
                }

                VStack(spacing: 3) {
                    Text("PromptPay ID: \(transaction.promptPayProxyMasked)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color(hex: 0x4E6156))
                    Text("Ref: \(transaction.referenceCode)")
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(hex: 0x113566))
                    Text("Pay before \(BangkokDateFormatter.timeString(transaction.expiresAt)) · Works with all Thai bank apps")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color(hex: 0x166B3D))
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 22)
            .frame(maxWidth: .infinity)
            .background(Color.white)
        }
        .frame(width: 360)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color(hex: 0x113566).opacity(0.15), lineWidth: 1)
        )
        .padding(16)
        .background(Color(hex: 0xF3F7F4))
        .environment(\.colorScheme, .light)
    }
}

/// Renders and exports Thai PromptPay QR cards directly into the user's iOS Photo Library
/// using SwiftUI `ImageRenderer` and `PHPhotoLibrary` (`.addOnly` permission).
@MainActor
public enum PromptPayQRPhotoExporter {
    /// Renders a high-resolution `UIImage` of the branded Thai PromptPay slip card ready for banking app import.
    public static func renderSlipImage(
        for transaction: PromptPayTransaction,
        scale: CGFloat = 3.0
    ) -> UIImage? {
        guard let qrImg = QRCodeGenerator.generateImage(from: transaction.emvPayload, scale: 12) else {
            return nil
        }
        let slipView = ThaiPromptPayExportSlipView(transaction: transaction, qrImage: qrImg)
        let renderer = ImageRenderer(content: slipView)
        renderer.scale = max(1.0, scale)
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// Requests add-only Photos permission and saves the rendered PromptPay QR image to the photo gallery.
    public static func saveToPhotoLibrary(transaction: PromptPayTransaction) async -> PromptPayPhotoSaveOutcome {
        guard let renderedImage = renderSlipImage(for: transaction) else {
            return .renderFailed
        }

        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            return .permissionDenied
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: renderedImage)
            }
            return .saved
        } catch {
            return .saveFailed(error.localizedDescription)
        }
    }
}
