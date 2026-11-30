//
//  ReceiptScannerView.swift
//  ReturnClock
//

import AVFoundation
import SwiftUI
import UIKit

/// The document camera the add-purchase form opens to scan a receipt. The photo is read on this
/// device with Vision, then handed back to the form with whatever was recognised.
struct ReceiptScannerView: View {
    let knownStores: [String]
    let onFinish: (ReceiptScanResult) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = ReceiptCameraController()
    @State private var isReading = false
    @State private var captureMessage: String?

    private let accent = Color(red: 0.88, green: 0.32, blue: 0.25)
    private let readingTint = Color(red: 0.35, green: 0.85, blue: 0.45)

    var body: some View {
        ZStack {
            backdrop

            VStack(spacing: 0) {
                header
                content
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 14)

            if isReading {
                readingOverlay
            }
        }
        .task { await camera.start() }
        .onDisappear { camera.stop() }
    }

    // MARK: Backdrop and header

    private var backdrop: some View {
        ZStack {
            Color(red: 0.09, green: 0.07, blue: 0.06)

            if camera.availability == .ready {
                CameraPreview(session: camera.session)
                    .ignoresSafeArea()
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
            }
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        ZStack {
            Text("Scan Receipt")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)

            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(accent)
                        .frame(width: 38, height: 38)
                        .background(Color.black.opacity(0.4), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close the scanner")

                Spacer()
            }
        }
        .padding(.top, 8)
    }

    // MARK: Body per camera state

    @ViewBuilder
    private var content: some View {
        switch camera.availability {
        case .ready:
            Spacer(minLength: 10)

            guide

            Text("Line up the whole receipt")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.75))
                .padding(.top, 16)

            featureRow
                .padding(.top, 20)

            if let captureMessage {
                Text(captureMessage)
                    .font(.footnote)
                    .foregroundStyle(accent)
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
            }

            Spacer(minLength: 14)

            privacyLine
                .padding(.bottom, 20)

            shutter

            manualEntryButton

        case .checking:
            Spacer()

            VStack(spacing: 12) {
                ProgressView()
                    .tint(.white)
                Text("Opening the camera…")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }

            Spacer()

            manualEntryButton

        case .denied:
            Spacer()

            messageBlock(
                title: "Camera access is off",
                message: "Turn on Camera for ReturnClock in Settings, then come back and scan the receipt.",
                showsSettingsButton: true
            )

            Spacer()

            manualEntryButton

        case .unavailable:
            Spacer()

            messageBlock(
                title: "No camera to scan with",
                message: "This device has no camera. You can attach a receipt photo from your library in the form instead.",
                showsSettingsButton: false
            )

            Spacer()

            manualEntryButton
        }
    }

    private var guide: some View {
        Color.clear
            .aspectRatio(0.72, contentMode: .fit)
            .overlay {
                CornerBracketFrame(cornerRadius: 24, armLength: 34)
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
            .accessibilityHidden(true)
    }

    private var featureRow: some View {
        HStack(alignment: .top, spacing: 10) {
            feature(icon: "storefront", title: "Store", subtitle: "Finds the retailer")
            feature(icon: "dollarsign", title: "Total", subtitle: "Reads the amount")
            feature(icon: "calendar", title: "Date", subtitle: "Gets the purchase date")
        }
        .padding(.horizontal, 4)
    }

    private func feature(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Color.black.opacity(0.38), in: Circle())

            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(1.1)
                .foregroundStyle(.white.opacity(0.7))

            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private var privacyLine: some View {
        HStack(spacing: 7) {
            Image(systemName: "lock.fill")
                .font(.system(size: 12, weight: .semibold))
            Text("Reading on your device")
                .font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(readingTint)
    }

    private var shutter: some View {
        Button {
            capture()
        } label: {
            ZStack {
                Circle()
                    .stroke(accent, lineWidth: 5)
                    .frame(width: 84, height: 84)
                Circle()
                    .fill(.white)
                    .frame(width: 68, height: 68)
            }
            .frame(width: 84, height: 84)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isReading)
        .accessibilityLabel("Capture the receipt")
    }

    private var manualEntryButton: some View {
        Button {
            dismiss()
        } label: {
            Text("Enter it by hand")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    private func messageBlock(title: String, message: String, showsSettingsButton: Bool) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.metering.unknown")
                .font(.system(size: 36, weight: .regular))
                .foregroundStyle(.white.opacity(0.8))

            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)

            if showsSettingsButton {
                Button {
                    openSettings()
                } label: {
                    Text("Open Settings")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(.white.opacity(0.15), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var readingOverlay: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.2)
                Text("Reading the receipt…")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("Everything happens on this iPhone.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .transition(.opacity)
    }

    // MARK: Actions

    private func capture() {
        guard !isReading, camera.availability == .ready else { return }
        captureMessage = nil

        Task { @MainActor in
            guard let image = await camera.capturePhoto() else {
                captureMessage = "The photo didn't come out. Hold still and tap the shutter again."
                return
            }

            isReading = true
            let fields = await ReceiptReader.fields(in: image, knownStores: knownStores)
            isReading = false

            onFinish(ReceiptScanResult(image: image, fields: fields))
            dismiss()
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

// MARK: - Scan frame

/// The four rounded corners of the area the receipt has to sit inside.
struct CornerBracketFrame: Shape {
    var cornerRadius: CGFloat = 24
    var armLength: CGFloat = 34

    func path(in rect: CGRect) -> Path {
        var path = Path()

        let limit = min(rect.width, rect.height) / 3
        let radius = min(cornerRadius, limit)
        let arm = min(armLength, limit)

        let minX = rect.minX, maxX = rect.maxX
        let minY = rect.minY, maxY = rect.maxY

        // Top left
        path.move(to: CGPoint(x: minX, y: minY + radius + arm))
        path.addLine(to: CGPoint(x: minX, y: minY + radius))
        path.addQuadCurve(
            to: CGPoint(x: minX + radius, y: minY),
            control: CGPoint(x: minX, y: minY)
        )
        path.addLine(to: CGPoint(x: minX + radius + arm, y: minY))

        // Top right
        path.move(to: CGPoint(x: maxX - radius - arm, y: minY))
        path.addLine(to: CGPoint(x: maxX - radius, y: minY))
        path.addQuadCurve(
            to: CGPoint(x: maxX, y: minY + radius),
            control: CGPoint(x: maxX, y: minY)
        )
        path.addLine(to: CGPoint(x: maxX, y: minY + radius + arm))

        // Bottom right
        path.move(to: CGPoint(x: maxX, y: maxY - radius - arm))
        path.addLine(to: CGPoint(x: maxX, y: maxY - radius))
        path.addQuadCurve(
            to: CGPoint(x: maxX - radius, y: maxY),
            control: CGPoint(x: maxX, y: maxY)
        )
        path.addLine(to: CGPoint(x: maxX - radius - arm, y: maxY))

        // Bottom left
        path.move(to: CGPoint(x: minX + radius + arm, y: maxY))
        path.addLine(to: CGPoint(x: minX + radius, y: maxY))
        path.addQuadCurve(
            to: CGPoint(x: minX, y: maxY - radius),
            control: CGPoint(x: minX, y: maxY)
        )
        path.addLine(to: CGPoint(x: minX, y: maxY - radius - arm))

        return path
    }
}

// MARK: - Camera preview

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> CameraPreviewView {
        let view = CameraPreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: CameraPreviewView, context: Context) {
        if uiView.previewLayer.session !== session {
            uiView.previewLayer.session = session
        }
    }
}

final class CameraPreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let connection = previewLayer.connection, connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
    }
}

// MARK: - Camera session

/// Keeps the capture session the scanner uses, asks for the camera, and takes the photo.
final class ReceiptCameraController: NSObject, ObservableObject {
    enum Availability: Equatable {
        case checking
        case ready
        case denied
        case unavailable
    }

    @Published private(set) var availability: Availability = .checking

    let session = AVCaptureSession()

    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "ReturnClock.receipt-camera")
    private var isConfigured = false
    private var hasVideoInput = false
    private var pendingContinuation: CheckedContinuation<UIImage?, Never>?

    /// Asks for the camera the first time and starts the preview once it is allowed.
    func start() async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            guard granted else {
                setAvailability(.denied)
                return
            }
        default:
            setAvailability(.denied)
            return
        }

        guard configureSession() else {
            setAvailability(.unavailable)
            return
        }

        setAvailability(.ready)

        sessionQueue.async { [session] in
            if !session.isRunning {
                session.startRunning()
            }
        }
    }

    func stop() {
        sessionQueue.async { [session] in
            if session.isRunning {
                session.stopRunning()
            }
        }
    }

    /// Takes one photo, or nil when the camera could not deliver it.
    func capturePhoto() async -> UIImage? {
        await withCheckedContinuation { continuation in
            guard photoOutput.connection(with: .video) != nil else {
                continuation.resume(returning: nil)
                return
            }

            self.pendingContinuation = continuation
            let settings = AVCapturePhotoSettings()
            photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func setAvailability(_ value: Availability) {
        if Thread.isMainThread {
            availability = value
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.availability = value
            }
        }
    }

    /// Builds the session once, returning whether a camera was actually found.
    private func configureSession() -> Bool {
        var hasCamera = false

        sessionQueue.sync {
            if isConfigured {
                hasCamera = hasVideoInput
                return
            }
            isConfigured = true

            session.beginConfiguration()
            session.sessionPreset = .photo

            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(for: .video)

            if let device,
               let input = try? AVCaptureDeviceInput(device: device),
               session.canAddInput(input) {
                session.addInput(input)
                hasVideoInput = true
            }

            if session.canAddOutput(photoOutput) {
                session.addOutput(photoOutput)
                photoOutput.maxPhotoQualityPrioritization = .quality
            }

            session.commitConfiguration()

            // The receipt is held upright, so the photo is taken in portrait.
            if let connection = photoOutput.connection(with: .video),
               connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }

            hasCamera = hasVideoInput
        }

        return hasCamera
    }
}

extension ReceiptCameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        var image: UIImage?
        if error == nil, let data = photo.fileDataRepresentation() {
            image = UIImage(data: data)
        }

        pendingContinuation?.resume(returning: image)
        pendingContinuation = nil
    }
}
