import PhotosUI
import SwiftUI
import UIKit
import YuriShelfCore

/// 規格 5.2 新增／編輯書籍表單：
/// - 欄位涵蓋全部基本屬性（絕無閱讀／預購／想買狀態欄位）。
/// - 封面支援預覽、從相簿上傳／更換、移除。
/// - 內建 ISBN 即時查詢補填、外國來源標示、重複書籍警告。
/// - 底部 Sticky Footer 固定「加入書庫／儲存變更」按鈕。
enum BookSaveDestination {
    case bookshelf
    case toBuy
}

struct BookFormView: View {
    enum Mode {
        case create(prefill: BookLookupResult?)
        case edit(Book)
    }

    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss

    let mode: Mode
    let destination: BookSaveDestination

    @State private var title: String
    @State private var series: String
    @State private var volume: String
    @State private var author: String
    @State private var publisher: String
    @State private var edition: String
    @State private var isbn: String
    @State private var kind: BookKind
    @State private var priceText: String
    @State private var priceNote: String?
    @State private var descriptionText: String
    @State private var descriptionSource: String?
    @State private var notes: String
    @State private var coverURL: String?
    @State private var existingCoverPath: String?
    @State private var pickedCoverData: Data?
    @State private var shouldRemoveCover = false
    @State private var selectedPhotoItem: PhotosPickerItem?

    @State private var sourceBadge: String?
    @State private var foreignBadge: String?
    @State private var isLookingUp = false
    @State private var lookupNotice: String?
    @State private var isSaving = false

    private var editingBookID: UUID? {
        if case .edit(let book) = mode { return book.id }
        return nil
    }

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    init(mode: Mode, destination: BookSaveDestination = .bookshelf) {
        self.mode = mode
        self.destination = destination
        switch mode {
        case .create(let prefill):
            _title = State(initialValue: prefill?.title ?? "")
            _series = State(initialValue: prefill?.series ?? "")
            _volume = State(initialValue: prefill?.volume ?? "")
            _author = State(initialValue: prefill?.author ?? "")
            _publisher = State(initialValue: prefill?.publisher ?? "")
            _edition = State(initialValue: prefill?.edition ?? "")
            _isbn = State(initialValue: prefill?.isbn ?? "")
            _kind = State(initialValue: prefill?.kind ?? .unknown)
            _priceText = State(initialValue: prefill?.price.map(String.init) ?? "")
            _priceNote = State(initialValue: prefill?.priceNote)
            _descriptionText = State(initialValue: prefill?.description ?? "")
            _descriptionSource = State(initialValue: prefill?.descriptionSource)
            _notes = State(initialValue: "")
            _coverURL = State(initialValue: prefill?.coverURL)
            _existingCoverPath = State(initialValue: nil)
            _sourceBadge = State(initialValue: (prefill?.source.isEmpty == false) ? prefill?.source : nil)
            _foreignBadge = State(initialValue: prefill?.sourceLanguage.badgeLabel)
            let initialNotice: String? = (prefill != nil && prefill?.found == false && !(prefill?.isbn.isEmpty ?? true))
                ? "查無此 ISBN 的線上書目，已保留 ISBN 供手動填寫。"
                : nil
            _lookupNotice = State(initialValue: initialNotice)
        case .edit(let book):
            _title = State(initialValue: book.title)
            _series = State(initialValue: book.series)
            _volume = State(initialValue: book.volume)
            _author = State(initialValue: book.author)
            _publisher = State(initialValue: book.publisher)
            _edition = State(initialValue: book.edition ?? "")
            _isbn = State(initialValue: book.isbn)
            _kind = State(initialValue: book.kind)
            _priceText = State(initialValue: book.price.map(String.init) ?? "")
            _priceNote = State(initialValue: book.priceNote)
            _descriptionText = State(initialValue: book.description ?? "")
            _descriptionSource = State(initialValue: book.descriptionSource)
            _notes = State(initialValue: book.notes ?? "")
            _coverURL = State(initialValue: book.coverURL)
            _existingCoverPath = State(initialValue: book.coverPath)
            _sourceBadge = State(initialValue: nil)
            _foreignBadge = State(initialValue: nil)
            _lookupNotice = State(initialValue: nil)
        }
    }

    private var duplicateMatch: DuplicateDetector.Match? {
        DuplicateDetector.findDuplicate(
            isbn: isbn,
            series: series.isEmpty ? title : series,
            volume: volume,
            kind: kind,
            in: env.books,
            excludingID: destination == .bookshelf ? editingBookID : nil
        )
    }

    private var toBuyDuplicateMatch: DuplicateDetector.Match? {
        guard destination == .toBuy else { return nil }
        return DuplicateDetector.findDuplicate(
            isbn: isbn,
            series: series.isEmpty ? title : series,
            volume: volume,
            kind: kind,
            in: env.toBuyItems,
            excludingID: editingBookID
        )
    }

    private var navigationTitleText: String {
        switch (destination, isEditing) {
        case (.bookshelf, false): return L("新增書籍")
        case (.bookshelf, true): return L("編輯書籍")
        case (.toBuy, false): return L("加入待買清單")
        case (.toBuy, true): return L("編輯待買書籍")
        }
    }

    private var submitButtonText: String {
        if isEditing { return L("儲存變更") }
        return destination == .toBuy ? L("加入待買清單") : L("加入書庫")
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSaving
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let dup = duplicateMatch {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(YuriTheme.warning)
                                Text("書架已有重複書籍：\(dup.matchedBook.displayTitleWithVolume)（\(dup.reason.rawValue)）")
                                    .font(.caption)
                                    .foregroundStyle(YuriTheme.textPrimary)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(YuriTheme.warning.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }

                        if let toBuyDup = toBuyDuplicateMatch {
                            HStack(spacing: 8) {
                                Image(systemName: "bookmark.fill")
                                    .foregroundStyle(YuriTheme.accent)
                                Text("待買清單已有相同書籍：\(toBuyDup.matchedBook.displayTitleWithVolume)（\(toBuyDup.reason.rawValue)）")
                                    .font(.caption)
                                    .foregroundStyle(YuriTheme.textPrimary)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(YuriTheme.accentSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }

                        if let notice = lookupNotice {
                            Text(notice)
                                .font(.caption)
                                .foregroundStyle(YuriTheme.textSecondary)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }

                        if sourceBadge != nil || foreignBadge != nil {
                            HStack(spacing: 8) {
                                if let src = sourceBadge {
                                    YuriPillTag(text: "來源：\(src)", color: YuriTheme.textSecondary, background: YuriTheme.surface)
                                }
                                if let foreign = foreignBadge {
                                    YuriPillTag(text: foreign, color: YuriTheme.warning, background: YuriTheme.warning.opacity(0.16))
                                }
                            }
                        }

                        coverEditorSection

                        // ISBN 欄位 + 一鍵查詢
                        VStack(alignment: .leading, spacing: 6) {
                            Text("ISBN")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(YuriTheme.textSecondary)
                            HStack(spacing: 8) {
                                TextField(L("輸入 13 碼 ISBN"), text: $isbn)
                                    .keyboardType(.numberPad)
                                    .font(.subheadline.monospaced())
                                    .foregroundStyle(YuriTheme.textPrimary)
                                    .padding(10)
                                    .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                                Button {
                                    Task { await performISBNLookup() }
                                } label: {
                                    if isLookingUp {
                                        ProgressView()
                                            .tint(YuriTheme.background)
                                            .frame(width: 64, height: 40)
                                    } else {
                                        Text(L("查詢"))
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(YuriTheme.onAccent)
                                            .frame(width: 64, height: 40)
                                    }
                                }
                                .background(YuriTheme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .disabled(isLookingUp || ISBNUtility.digitsOnly(isbn).isEmpty)
                            }
                        }

                        formField(L("書名（不含集數與版本）"), text: $title, placeholder: "例：上伊那牡丹，醉姿如百合")
                        formField(L("系列名"), text: $series, placeholder: L("留空將自動與書名相同"))

                        HStack(spacing: 10) {
                            formField(L("集數"), text: $volume, placeholder: "1")
                            formField(L("定價 (NT$)"), text: $priceText, placeholder: L("原價"), keyboard: .numberPad)
                        }

                        // 類型（小說／漫畫／未填）
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L("類型"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(YuriTheme.textSecondary)
                            HStack(spacing: 8) {
                                ForEach([BookKind.manga, BookKind.novel, BookKind.unknown], id: \.self) { option in
                                    let isSelected = (kind == option)
                                    Button {
                                        kind = option
                                    } label: {
                                        Text(option.isKnown ? option.localizedDisplayName : L("留空"))
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(isSelected ? YuriTheme.onAccent : YuriTheme.textPrimary)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 9)
                                            .background(isSelected ? YuriTheme.accent : YuriTheme.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    }
                                }
                            }
                        }

                        HStack(spacing: 10) {
                            formField(L("作者"), text: $author, placeholder: L("選填"))
                            formField(L("出版社"), text: $publisher, placeholder: L("選填"))
                        }

                        formField(L("版本"), text: $edition, placeholder: L("選填"))

                        // 內容簡介
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(L("內容簡介"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(YuriTheme.textSecondary)
                                Spacer()
                                if let ds = descriptionSource, !ds.isEmpty {
                                    Text(Lf("簡介來源：%@", ds))
                                        .font(.caption2)
                                        .foregroundStyle(YuriTheme.textTertiary)
                                }
                            }
                            TextEditor(text: $descriptionText)
                                .font(.subheadline)
                                .foregroundStyle(YuriTheme.textPrimary)
                                .scrollContentBackground(.hidden)
                                .frame(minHeight: 96)
                                .padding(8)
                                .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }

                        // 備註
                        formField(L("備註"), text: $notes, placeholder: L("選填"))
                    }
                    .padding(16)
                }

                // 規格 5.2：Sticky Footer 固定於底部
                VStack(spacing: 0) {
                    Rectangle().fill(YuriTheme.border.opacity(0.7)).frame(height: 0.5)
                    Button {
                        Task { await saveBook() }
                    } label: {
                        Text(submitButtonText)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(canSave ? YuriTheme.onAccent : YuriTheme.textTertiary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(canSave ? YuriTheme.accent : YuriTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .disabled(!canSave)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .background(YuriTheme.background)
            }
            .background(YuriTheme.background)
            .navigationTitle(navigationTitleText)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L("取消")) { dismiss() }
                        .foregroundStyle(YuriTheme.textSecondary)
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        pickedCoverData = data
                        shouldRemoveCover = false
                    }
                }
            }
        }
        .yuriAppearance(env)
    }

    private var coverEditorSection: some View {
        HStack(spacing: 16) {
            Group {
                if let pickedCoverData, let uiImg = UIImage(data: pickedCoverData) {
                    Image(uiImage: uiImg)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 82, height: 123)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    BookCoverView(
                        title: title,
                        volume: volume,
                        coverPath: shouldRemoveCover ? nil : existingCoverPath,
                        coverURL: shouldRemoveCover ? nil : coverURL,
                        container: env.container,
                        cornerRadius: 8
                    )
                    .frame(width: 82, height: 123)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label(hasAnyCover ? L("更換封面") : L("上傳封面"), systemImage: "photo")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YuriTheme.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(YuriTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }

                if hasAnyCover {
                    Button(role: .destructive) {
                        pickedCoverData = nil
                        shouldRemoveCover = true
                        coverURL = nil
                    } label: {
                        Label(L("移除封面"), systemImage: "trash")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(YuriTheme.danger)
                    }
                }
            }
            Spacer()
        }
    }

    private var hasAnyCover: Bool {
        pickedCoverData != nil || (!shouldRemoveCover && (existingCoverPath != nil || coverURL != nil))
    }

    private func formField(
        _ label: String,
        text: Binding<String>,
        placeholder: String,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(YuriTheme.textSecondary)
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .font(.subheadline)
                .foregroundStyle(YuriTheme.textPrimary)
                .padding(10)
                .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func performISBNLookup() async {
        isLookingUp = true
        lookupNotice = nil
        defer { isLookingUp = false }

        let result = await env.lookupService.lookupIsbn(isbn)
        if result.found {
            title = result.title
            series = result.series
            volume = result.volume
            author = result.author
            publisher = result.publisher
            edition = result.edition ?? ""
            kind = result.kind
            if let p = result.price { priceText = String(p) }
            priceNote = result.priceNote
            if let d = result.description {
                descriptionText = d
                descriptionSource = result.descriptionSource
            }
            if let c = result.coverURL {
                coverURL = c
                shouldRemoveCover = false
            }
            sourceBadge = result.source.isEmpty ? nil : result.source
            foreignBadge = result.sourceLanguage.badgeLabel
        } else {
            lookupNotice = "查無此 ISBN 的線上書目，已保留 ISBN 供手動填寫。"
        }
    }

    private func saveBook() async {
        isSaving = true
        defer { isSaving = false }

        let cleanTitle = EbookCleaner.clean(title)
        let cleanSeries = EbookCleaner.clean(series.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? cleanTitle : series)
        let parsedPrice = Int(priceText.trimmingCharacters(in: .whitespacesAndNewlines))

        switch mode {
        case .create:
            let newBook = Book(
                title: cleanTitle,
                series: cleanSeries,
                volume: volume,
                author: author,
                publisher: publisher,
                edition: edition.isEmpty ? nil : edition,
                isbn: isbn,
                kind: kind,
                coverPath: nil,
                coverURL: shouldRemoveCover ? nil : coverURL,
                description: descriptionText.isEmpty ? nil : descriptionText,
                descriptionSource: descriptionSource,
                price: (parsedPrice ?? 0) > 0 ? parsedPrice : nil,
                priceNote: priceNote,
                notes: notes.isEmpty ? nil : notes
            )
            if destination == .toBuy {
                await env.addToBuyItem(newBook, coverImageData: pickedCoverData)
            } else {
                await env.addBook(newBook, coverImageData: pickedCoverData)
            }
        case .edit(var existing):
            existing.title = cleanTitle
            existing.series = cleanSeries
            existing.volume = volume.trimmingCharacters(in: .whitespacesAndNewlines)
            existing.author = AuthorNormalizer.clean(author)
            existing.publisher = publisher.trimmingCharacters(in: .whitespacesAndNewlines)
            existing.edition = edition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : edition.trimmingCharacters(in: .whitespacesAndNewlines)
            existing.isbn = ISBNUtility.digitsOnly(isbn)
            existing.kind = kind
            existing.price = (parsedPrice ?? 0) > 0 ? parsedPrice : nil
            existing.priceNote = priceNote
            existing.description = descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : descriptionText
            existing.descriptionSource = descriptionSource
            existing.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : notes
            existing.coverURL = shouldRemoveCover ? nil : coverURL
            if destination == .toBuy {
                await env.updateToBuyItem(existing, newCoverData: pickedCoverData, removeCover: shouldRemoveCover)
            } else {
                await env.updateBook(existing, newCoverData: pickedCoverData, removeCover: shouldRemoveCover)
            }
        }
        dismiss()
    }
}
