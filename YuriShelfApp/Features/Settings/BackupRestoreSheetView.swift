import SwiftUI
import UIKit
import UniformTypeIdentifiers
import YuriShelfCore

/// 供 SwiftUI `.fileExporter` 使用的完整 JSON 備份文件包裝（相容 iOS 檔案、iCloud 雲碟與 AirDrop）。
struct YuriBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    static var writableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// #11：一鍵匯出／還原完整備份介面（書架＋待買清單＋本機自訂／快取封面）。
struct BackupRestoreSheetView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isPreparingExport = false
    @State private var exportDocument: YuriBackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false

    @State private var pendingImportData: Data?
    @State private var pendingPreview: LibraryBackupArchive?
    @State private var showReplaceConfirm = false

    @State private var feedbackMessage: String?
    @State private var isFeedbackError = false

    private var defaultExportFilename: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hant_TW")
        formatter.dateFormat = "yyyyMMdd-HHmm"
        return "YuriShelf-備份-\(formatter.string(from: Date()))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    currentLibrarySummaryCard

                    exportCard

                    importCard

                    if let preview = pendingPreview {
                        pendingRestorePreviewCard(preview)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    if let feedbackMessage {
                        feedbackBanner(message: feedbackMessage, isError: isFeedbackError)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }

                    Text("備份檔為純本機 JSON 檔案（內含已下載與自訂封面），不經由任何第三方伺服器。建議可存至「iCloud 雲碟」以便 SideStore 重簽或換機時一鍵還原。")
                        .font(.caption2)
                        .foregroundStyle(YuriTheme.textTertiary)
                        .lineSpacing(4)
                        .padding(.horizontal, 4)
                }
                .padding(16)
            }
            .background(YuriTheme.background)
            .navigationTitle("備份與還原")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                    .foregroundStyle(YuriTheme.accent)
                }
            }
            .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: pendingPreview != nil)
            .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: feedbackMessage)
            .fileExporter(
                isPresented: $showExporter,
                document: exportDocument,
                contentType: .json,
                defaultFilename: defaultExportFilename
            ) { result in
                switch result {
                case .success:
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    showFeedback("已完成備份檔匯出，可隨時於「檔案／iCloud 雲碟」取用。", isError: false)
                case .failure(let error):
                    if (error as NSError).code != NSUserCancelledError {
                        showFeedback("匯出失敗：\(error.localizedDescription)", isError: true)
                    }
                }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleImportSelection(result)
            }
            .alert("確定要完整覆蓋現有書庫？", isPresented: $showReplaceConfirm) {
                Button("取消", role: .cancel) {}
                Button("完整覆蓋還原", role: .destructive) {
                    executeRestore(mode: .replace)
                }
            } message: {
                Text("此操作會清除目前書架與待買清單，並完全替換為備份檔內的資料。")
            }
        }
        .preferredColorScheme(.dark)
    }

    private var currentLibrarySummaryCard: some View {
        HStack(spacing: 12) {
            statCell(title: "我的書架", value: "\(env.books.count)", unit: "本")
            Divider().frame(height: 30).overlay(YuriTheme.border)
            statCell(title: "待買清單", value: "\(env.toBuyItems.count)", unit: "本")
            Divider().frame(height: 30).overlay(YuriTheme.border)
            statCell(title: "本機封面", value: "\(env.localCoverCount)", unit: "張")
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 12)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(YuriTheme.border.opacity(0.7), lineWidth: 0.75)
        )
    }

    private func statCell(title: String, value: String, unit: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(YuriTheme.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .serif).monospacedDigit())
                    .foregroundStyle(YuriTheme.textPrimary)
                Text(unit)
                    .font(.caption2)
                    .foregroundStyle(YuriTheme.textTertiary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var exportCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "square.and.arrow.up.on.square")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(YuriTheme.accent)
                Text("匯出完整備份")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(YuriTheme.textPrimary)
            }

            Text("將書架、待買清單與本機封面打包成單一備份檔，直接存到「檔案」或 iCloud 雲碟。")
                .font(.caption)
                .foregroundStyle(YuriTheme.textSecondary)
                .lineSpacing(3)

            Button {
                prepareAndExportBackup()
            } label: {
                HStack(spacing: 8) {
                    if isPreparingExport {
                        ProgressView()
                            .tint(YuriTheme.background)
                    } else {
                        Image(systemName: "icloud.and.arrow.up")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    Text(isPreparingExport ? "正在打包封面與書單…" : "一鍵匯出備份檔")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(YuriTheme.background)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(YuriTheme.accent, in: Capsule())
            }
            .buttonStyle(YuriPressButtonStyle())
            .disabled(isPreparingExport)
        }
        .padding(14)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(YuriTheme.border.opacity(0.7), lineWidth: 0.75)
        )
    }

    private var importCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.doc")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(YuriTheme.accent)
                Text("從備份檔還原")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(YuriTheme.textPrimary)
            }

            Text("先預覽備份檔內容，再自由選擇「合併匯入」或「完整覆蓋還原」。")
                .font(.caption)
                .foregroundStyle(YuriTheme.textSecondary)
                .lineSpacing(3)

            Button {
                showImporter = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "folder")
                        .font(.system(size: 14, weight: .semibold))
                    Text("選擇備份檔（.json）")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(YuriTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(YuriTheme.surfaceElevated, in: Capsule())
                .overlay(Capsule().strokeBorder(YuriTheme.accentBorder, lineWidth: 1))
            }
            .buttonStyle(YuriPressButtonStyle())
        }
        .padding(14)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(YuriTheme.border.opacity(0.7), lineWidth: 0.75)
        )
    }

    private func pendingRestorePreviewCard(_ preview: LibraryBackupArchive) -> some View {
        let dateText = preview.exportedAt.formatted(date: .numeric, time: .shortened)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("已讀取備份檔預覽", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(YuriTheme.success)
                Spacer()
                Button {
                    pendingPreview = nil
                    pendingImportData = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YuriTheme.textTertiary)
                        .padding(4)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("建立時間：\(dateText)（App v\(preview.appVersion)）")
                    .font(.caption)
                    .foregroundStyle(YuriTheme.textSecondary)
                Text("包含書架 \(preview.books.count) 本・待買 \(preview.toBuyItems.count) 本・封面 \(preview.coversBase64.count) 張")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(YuriTheme.textPrimary)
            }

            HStack(spacing: 10) {
                Button {
                    executeRestore(mode: .merge)
                } label: {
                    Text("合併匯入（推薦）")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YuriTheme.background)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(YuriTheme.accent, in: Capsule())
                }
                .buttonStyle(YuriPressButtonStyle())

                Button {
                    showReplaceConfirm = true
                } label: {
                    Text("完整覆蓋")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YuriTheme.danger)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(YuriTheme.surfaceElevated, in: Capsule())
                        .overlay(Capsule().strokeBorder(YuriTheme.danger.opacity(0.5), lineWidth: 1))
                }
                .buttonStyle(YuriPressButtonStyle())
            }
        }
        .padding(14)
        .background(YuriTheme.surfaceElevated.opacity(0.65), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(YuriTheme.success.opacity(0.45), lineWidth: 1)
        )
    }

    private func feedbackBanner(message: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? YuriTheme.danger : YuriTheme.success)
            Text(message)
                .font(.caption)
                .foregroundStyle(YuriTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(YuriTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder((isError ? YuriTheme.danger : YuriTheme.success).opacity(0.45), lineWidth: 1)
        )
    }

    private func prepareAndExportBackup() {
        guard !isPreparingExport else { return }
        isPreparingExport = true
        feedbackMessage = nil

        let repo = env.repository
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.4.0"

        Task.detached(priority: .userInitiated) {
            do {
                let data = try repo.exportBackupArchive(appVersion: version)
                await MainActor.run {
                    isPreparingExport = false
                    exportDocument = YuriBackupDocument(data: data)
                    showExporter = true
                }
            } catch {
                await MainActor.run {
                    isPreparingExport = false
                    showFeedback("打包備份失敗：\(error.localizedDescription)", isError: true)
                }
            }
        }
    }

    private func handleImportSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let data = try Data(contentsOf: url)
                let preview = try env.previewBackupArchive(from: data)
                pendingImportData = data
                pendingPreview = preview
                feedbackMessage = nil
            } catch {
                showFeedback(error.localizedDescription, isError: true)
            }
        case .failure(let error):
            if (error as NSError).code != NSUserCancelledError {
                showFeedback("讀取檔案失敗：\(error.localizedDescription)", isError: true)
            }
        }
    }

    private func executeRestore(mode: BackupRestoreMode) {
        guard let data = pendingImportData else { return }
        do {
            let report = try env.restoreBackupArchive(from: data, mode: mode)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            pendingImportData = nil
            pendingPreview = nil
            let modeLabel = (mode == .merge) ? "合併匯入" : "完整覆蓋還原"
            showFeedback(
                "已完成\(modeLabel)：書架 \(report.restoredBooks) 本、待買 \(report.restoredToBuy) 本、封面 \(report.restoredCovers) 張。",
                isError: false
            )
        } catch {
            showFeedback("還原失敗：\(error.localizedDescription)", isError: true)
        }
    }

    private func showFeedback(_ message: String, isError: Bool) {
        isFeedbackError = isError
        feedbackMessage = message
    }
}
