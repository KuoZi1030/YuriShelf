import AVFoundation
import SwiftUI
import UIKit
import Vision
import YuriShelfCore

/// 規格 5.2 原生 AVFoundation 即時 ISBN 條碼掃描元件：
/// - 高解析度後鏡頭 + 連續自動對焦
/// - 掃描框 ROI 裁切 + `.ean13` 專注解碼
/// - 自動排除日版價格條碼（`192...`）
/// - 無相機／拒絕權限時誠實顯示降級畫面，絕不假裝掃描成功
struct BarcodeCameraView: UIViewControllerRepresentable {
    var isScanningActive: Bool
    var onISBNDetected: (String) -> Void
    var onAvailabilityChanged: (CameraAvailability) -> Void

    enum CameraAvailability: Equatable {
        case ready
        case unavailable
        case denied
    }

    func makeUIViewController(context: Context) -> BarcodeScannerViewController {
        let vc = BarcodeScannerViewController()
        vc.onISBNDetected = onISBNDetected
        vc.onAvailabilityChanged = onAvailabilityChanged
        return vc
    }

    func updateUIViewController(_ uiViewController: BarcodeScannerViewController, context: Context) {
        uiViewController.isScanningActive = isScanningActive
        uiViewController.onISBNDetected = onISBNDetected
        uiViewController.onAvailabilityChanged = onAvailabilityChanged
    }
}

final class BarcodeScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onISBNDetected: ((String) -> Void)?
    var onAvailabilityChanged: ((BarcodeCameraView.CameraAvailability) -> Void)?
    var isScanningActive: Bool = true

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.yurishelf.camera.session")
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var metadataOutput: AVCaptureMetadataOutput?
    private var isConfigured = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        checkPermissionAndConfigure()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
        updateRegionOfInterest()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        sessionQueue.async { [weak self] in
            guard let self, self.isConfigured, !self.session.isRunning else { return }
            self.session.startRunning()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.updateRegionOfInterest()
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    private func checkPermissionAndConfigure() {
        guard AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil else {
            DispatchQueue.main.async { self.onAvailabilityChanged?(.unavailable) }
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard let self else { return }
                if granted {
                    self.configureSession()
                } else {
                    DispatchQueue.main.async { self.onAvailabilityChanged?(.denied) }
                }
            }
        default:
            DispatchQueue.main.async { self.onAvailabilityChanged?(.denied) }
        }
    }

    private func configureSession() {
        sessionQueue.async { [weak self] in
            guard let self, !self.isConfigured else { return }
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: device) else {
                DispatchQueue.main.async { self.onAvailabilityChanged?(.unavailable) }
                return
            }

            self.session.beginConfiguration()
            if self.session.canSetSessionPreset(.high) {
                self.session.sessionPreset = .high
            }
            if self.session.canAddInput(input) {
                self.session.addInput(input)
            }

            // 連續自動對焦與近距離條碼對焦優化
            if (try? device.lockForConfiguration()) != nil {
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                if device.isAutoFocusRangeRestrictionSupported {
                    device.autoFocusRangeRestriction = .near
                }
                device.unlockForConfiguration()
            }

            let output = AVCaptureMetadataOutput()
            if self.session.canAddOutput(output) {
                self.session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
                if output.availableMetadataObjectTypes.contains(.ean13) {
                    output.metadataObjectTypes = [.ean13]
                }
                self.metadataOutput = output
            }

            self.session.commitConfiguration()
            self.isConfigured = true

            DispatchQueue.main.async {
                let preview = AVCaptureVideoPreviewLayer(session: self.session)
                preview.videoGravity = .resizeAspectFill
                preview.frame = self.view.bounds
                self.view.layer.insertSublayer(preview, at: 0)
                self.previewLayer = preview
                self.updateRegionOfInterest()
                self.onAvailabilityChanged?(.ready)
            }

            self.session.startRunning()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.updateRegionOfInterest()
            }
        }
    }

    /// 將解碼範圍裁切至畫面中央掃描框 ROI，提升條碼辨識速度並避免誤讀其他條碼。
    private func updateRegionOfInterest() {
        guard let previewLayer, let metadataOutput, view.bounds.width > 0, view.bounds.height > 0 else { return }
        let roiWidth = view.bounds.width * 0.80
        let roiHeight = min(190, view.bounds.height * 0.32)
        let roiRect = CGRect(
            x: (view.bounds.width - roiWidth) / 2,
            y: (view.bounds.height - roiHeight) / 2,
            width: roiWidth,
            height: roiHeight
        )
        let converted = previewLayer.metadataOutputRectConverted(fromLayerRect: roiRect)
        if converted.width > 0 && converted.height > 0 {
            metadataOutput.rectOfInterest = converted
        }
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard isScanningActive else { return }
        let strings = metadataObjects
            .compactMap { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }
        if let validISBN = ISBNUtility.pickValidISBN13(from: strings) {
            onISBNDetected?(validISBN)
        }
    }
}

/// 規格 5.2 拍照掃描辨識引擎（多區域裁切＋多角度旋轉＋自動排除日版 192 價格條碼）。
enum PhotoISBNRecognizer {
    static func recognizeISBN(from image: UIImage) async -> String? {
        guard let cgImage = normalizedCGImage(from: image) else { return nil }
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)

        // 多區域裁切：全圖、中央、上半、下半、左下、右下（涵蓋台版／日版封底條碼常見位置）
        let cropRects: [CGRect] = [
            CGRect(x: 0, y: 0, width: width, height: height),
            CGRect(x: width * 0.10, y: height * 0.25, width: width * 0.80, height: height * 0.50),
            CGRect(x: 0, y: height * 0.50, width: width, height: height * 0.50),
            CGRect(x: 0, y: 0, width: width, height: height * 0.50),
            CGRect(x: width * 0.40, y: height * 0.55, width: width * 0.60, height: height * 0.45),
            CGRect(x: 0, y: height * 0.55, width: width * 0.60, height: height * 0.45)
        ]

        let orientations: [CGImagePropertyOrientation] = [.up, .right, .left, .down]

        return await Task.detached(priority: .userInitiated) {
            for rect in cropRects {
                guard let cropped = cgImage.cropping(to: rect) else { continue }
                for orientation in orientations {
                    let request = VNDetectBarcodesRequest()
                    request.symbologies = [.ean13]
                    let handler = VNImageRequestHandler(cgImage: cropped, orientation: orientation, options: [:])
                    try? handler.perform([request])
                    let payloads = (request.results ?? []).compactMap(\.payloadStringValue)
                    if let valid = ISBNUtility.pickValidISBN13(from: payloads) {
                        return valid
                    }
                }
            }
            return nil
        }.value
    }

    private static func normalizedCGImage(from image: UIImage) -> CGImage? {
        if image.imageOrientation == .up, let cg = image.cgImage {
            return cg
        }
        let renderer = UIGraphicsImageRenderer(size: image.size)
        let rendered = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
        return rendered.cgImage
    }
}

/// 原生相機拍照封裝（供 10 秒切換「拍照掃描」使用）。
struct NativeCameraPhotoPicker: UIViewControllerRepresentable {
    var onImagePicked: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: NativeCameraPhotoPicker
        init(_ parent: NativeCameraPhotoPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage {
                parent.onImagePicked(img)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

/// U4 升級版條碼掃描聚焦遮罩：半透明深灰濾鏡、四角對焦框、柔和雷射掃描動畫與辨識成功綠色呼吸光暈。
struct ScannerSpotlightOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let cutoutSize: CGSize
    var cornerRadius: CGFloat = 14
    var isSuccess: Bool = false

    @State private var laserAtBottom = false

    var body: some View {
        GeometryReader { geo in
            let safeW = min(cutoutSize.width, max(120, geo.size.width - 28))
            let safeH = min(cutoutSize.height, max(80, geo.size.height - 24))
            let cutoutRect = CGRect(
                x: (geo.size.width - safeW) / 2,
                y: (geo.size.height - safeH) / 2,
                width: safeW,
                height: safeH
            )
            ZStack {
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: geo.size))
                    path.addRoundedRect(in: cutoutRect, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))
                }
                .fill(Color(hex: 0x141211).opacity(0.56), style: FillStyle(eoFill: true))

                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(isSuccess ? YuriTheme.success.opacity(0.16) : Color.clear)

                    // 掃描雷射光帶（辨識成功時隱藏，尊重減少動態效果）
                    if !isSuccess && !reduceMotion {
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [YuriTheme.accent.opacity(0), YuriTheme.accent.opacity(0.85), YuriTheme.accent.opacity(0)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(height: 2)
                            .shadow(color: YuriTheme.accent.opacity(0.7), radius: 6)
                            .offset(y: laserAtBottom ? (safeH * 0.36) : -(safeH * 0.36))
                            .animation(
                                .easeInOut(duration: 1.55).repeatForever(autoreverses: true),
                                value: laserAtBottom
                            )
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(isSuccess ? YuriTheme.success : YuriTheme.accent, lineWidth: isSuccess ? 3 : 2)
                        .shadow(color: (isSuccess ? YuriTheme.success : YuriTheme.accent).opacity(isSuccess ? 0.55 : 0.25), radius: isSuccess ? 10 : 4)
                )
                .scaleEffect(isSuccess ? 1.02 : 1.0)
                .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: isSuccess)
                .frame(width: safeW, height: safeH)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            if !reduceMotion {
                laserAtBottom = true
            }
        }
    }
}
