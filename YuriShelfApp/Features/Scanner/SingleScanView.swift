import SwiftUI
import UIKit
import YuriShelfCore

/// 規格 5.2 單本即時 ISBN 掃描頁：
/// - 綠色成功狀態 + 觸覺震動 +「已掃到 ISBN」提示
/// - 約 10 秒掃不到時提示切換「拍照掃描」（多區域裁切＋旋轉＋排除日版價格條碼）
/// - 保留手動輸入 ISBN；無相機環境顯示降級畫面
struct SingleScanView: View {
    var destination: BookSaveDestination = .bookshelf

    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var cameraAvailability: BarcodeCameraView.CameraAvailability = .ready
    @State private var isScanningActive = true
    @State private var scannedISBN: String?
    @State private var isLookingUp = false
    @State private var showPhotoSuggestion = false
    @State private var showPhotoPicker = false
    @State private var photoNotice: String?
    @State private var manualISBN = ""
    @State private var formPrefill: BookLookupResult?

    var body: some View {
        NavigationStack {
            ZStack {
                YuriTheme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    scannerViewport
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    bottomControls
                }
            }
            .navigationTitle(destination == .toBuy ? "掃描加入待買" : "掃描 ISBN")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("關閉") { dismiss() }
                        .foregroundStyle(YuriTheme.textPrimary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showPhotoPicker = true
                    } label: {
                        Label("拍照掃描", systemImage: "camera")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(YuriTheme.accent)
                    }
                }
            }
            .task {
                // 約 10 秒未掃到時提示切換「拍照掃描」
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                if scannedISBN == nil && !isLookingUp {
                    withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                        showPhotoSuggestion = true
                    }
                }
            }
            .sheet(isPresented: $showPhotoPicker) {
                NativeCameraPhotoPicker { image in
                    Task { await handlePickedPhoto(image) }
                }
            }
            .sheet(item: $formPrefill, onDismiss: {
                dismiss()
            }) { prefill in
                BookFormView(mode: .create(prefill: prefill), destination: destination)
                    .environmentObject(env)
            }
        }
        .preferredColorScheme(env.appearanceMode.colorScheme)
        .tint(YuriTheme.accent)
    }

    @ViewBuilder
    private var scannerViewport: some View {
        ZStack {
            if cameraAvailability == .ready {
                BarcodeCameraView(
                    isScanningActive: isScanningActive,
                    onISBNDetected: { isbn in
                        handleDetectedISBN(isbn)
                    },
                    onAvailabilityChanged: { state in
                        cameraAvailability = state
                    }
                )

                // ROI 專注掃描框（外部半透明深灰濾鏡聚焦，成功時轉綠）
                ScannerSpotlightOverlay(
                    cutoutSize: CGSize(width: 280, height: 150),
                    cornerRadius: 16,
                    isSuccess: scannedISBN != nil
                )
                .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: scannedISBN)
            } else {
                // 無相機／無權限降級備援畫面（絕不假裝掃描成功）
                VStack(spacing: 12) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(YuriTheme.textTertiary)
                    Text(cameraAvailability == .denied ? "未授權相機權限" : "此裝置無法使用相機")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(YuriTheme.textPrimary)
                    Text("可使用下方手動輸入 ISBN 或拍照／相簿辨識條碼")
                        .font(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(24)
            }

            VStack {
                if let scannedISBN {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(YuriTheme.success)
                        Text("已掃到 ISBN：\(scannedISBN)")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(YuriTheme.textPrimary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(YuriTheme.background.opacity(0.88), in: Capsule())
                    .overlay(Capsule().strokeBorder(YuriTheme.success, lineWidth: 1))
                    .padding(.top, 16)
                } else if showPhotoSuggestion {
                    Button {
                        showPhotoPicker = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "camera.viewfinder")
                            Text("掃不太到嗎？改用拍照掃描")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YuriTheme.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(YuriTheme.accent, in: Capsule())
                    }
                    .padding(.top, 16)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                Spacer()

                if isLookingUp {
                    HStack(spacing: 8) {
                        ProgressView().tint(YuriTheme.accent)
                        Text("查詢台灣書目中…")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(YuriTheme.textPrimary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(YuriTheme.background.opacity(0.88), in: Capsule())
                    .padding(.bottom, 16)
                } else if let photoNotice {
                    Text(photoNotice)
                        .font(.caption)
                        .foregroundStyle(YuriTheme.warning)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(YuriTheme.background.opacity(0.88), in: Capsule())
                        .padding(.bottom, 16)
                }
            }
        }
        .clipped()
    }

    private var bottomControls: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                TextField("手動輸入 13 碼 ISBN", text: $manualISBN)
                    .keyboardType(.numberPad)
                    .font(.subheadline.monospaced())
                    .foregroundStyle(YuriTheme.textPrimary)
                    .padding(11)
                    .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                Button("查詢") {
                    let digits = ISBNUtility.digitsOnly(manualISBN)
                    guard !digits.isEmpty else { return }
                    handleDetectedISBN(digits)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(YuriTheme.onAccent)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(YuriTheme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .disabled(isLookingUp || ISBNUtility.digitsOnly(manualISBN).isEmpty)
            }
        }
        .padding(16)
        .background(YuriTheme.background)
    }

    private func handleDetectedISBN(_ isbn: String) {
        guard !isLookingUp else { return }
        isScanningActive = false
        scannedISBN = isbn
        photoNotice = nil
        YuriHaptics.scanSuccess()

        Task {
            isLookingUp = true
            let result = await env.lookupService.lookupIsbn(isbn)
            isLookingUp = false
            formPrefill = result
        }
    }

    private func handlePickedPhoto(_ image: UIImage) async {
        photoNotice = nil
        isLookingUp = true
        let found = await PhotoISBNRecognizer.recognizeISBN(from: image)
        isLookingUp = false
        if let found {
            handleDetectedISBN(found)
        } else {
            photoNotice = "照片中未偵測到有效 ISBN 條碼，請重拍或手動輸入。"
        }
    }
}
