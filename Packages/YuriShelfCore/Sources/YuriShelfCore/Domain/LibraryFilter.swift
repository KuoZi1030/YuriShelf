import Foundation

/// 規格 5.1 書架搜尋與多選篩選引擎（支援作者截斷合併、動態本數統計與任意條件疊加）。
public struct LibraryFilterCriteria: Equatable, Sendable {
    public var searchQuery: String = ""
    public var selectedAuthors: Set<String> = []
    public var selectedPublishers: Set<String> = []
    public var selectedSeriesKeys: Set<SeriesKey> = []
    public var selectedKinds: Set<BookKind> = []
    public var selectedTags: Set<String> = []

    public init() {}

    public var activeFilterCount: Int {
        selectedAuthors.count + selectedPublishers.count + selectedSeriesKeys.count + selectedKinds.count + selectedTags.count
    }

    public var hasActiveFilters: Bool {
        activeFilterCount > 0
    }

    public mutating func clearFilters() {
        selectedAuthors.removeAll()
        selectedPublishers.removeAll()
        selectedSeriesKeys.removeAll()
        selectedKinds.removeAll()
        selectedTags.removeAll()
    }
}

public struct FilterOption<Value: Hashable & Sendable>: Identifiable, Hashable, Sendable {
    public let value: Value
    public let label: String
    public let count: Int

    public var id: Value { value }
}

public struct LibraryFilterOptions: Sendable {
    public let authors: [FilterOption<String>]
    public let publishers: [FilterOption<String>]
    public let series: [FilterOption<SeriesKey>]
    public let kinds: [FilterOption<BookKind>]
    public let tags: [FilterOption<String>]
    public let authorCanonicalMap: [String: String]
}

public enum LibraryFilterEngine {
    public static func buildOptions(from books: [Book]) -> LibraryFilterOptions {
        let authorMap = AuthorNormalizer.canonicalMap(for: books.map(\.author))

        var authorCounts: [String: Int] = [:]
        var publisherCounts: [String: Int] = [:]
        var kindCounts: [BookKind: Int] = [:]
        var tagCounts: [String: Int] = [:]
        for book in books {
            let canonicalAuthor = AuthorNormalizer.canonicalName(book.author, using: authorMap)
            if !canonicalAuthor.isEmpty {
                authorCounts[canonicalAuthor, default: 0] += 1
            }
            if !book.publisher.isEmpty {
                publisherCounts[book.publisher, default: 0] += 1
            }
            if book.kind.isKnown {
                kindCounts[book.kind, default: 0] += 1
            }
            for tag in book.tags where !tag.isEmpty {
                tagCounts[tag, default: 0] += 1
            }
        }

        let groups = VolumeSorter.groupBySeries(books)

        let authorOptions = authorCounts.map { FilterOption(value: $0.key, label: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.label.localizedStandardCompare($1.label) == .orderedAscending }

        let publisherOptions = publisherCounts.map { FilterOption(value: $0.key, label: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.label.localizedStandardCompare($1.label) == .orderedAscending }

        let seriesOptions = groups.map { FilterOption(value: $0.key, label: $0.displayTitle, count: $0.count) }

        let kindOptions: [FilterOption<BookKind>] = [BookKind.manga, BookKind.novel].compactMap { kind in
            guard let count = kindCounts[kind], count > 0 else { return nil }
            return FilterOption(value: kind, label: kind.displayName, count: count)
        }

        let tagOptions = tagCounts.map { FilterOption(value: $0.key, label: "#\($0.key)", count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.value.localizedStandardCompare($1.value) == .orderedAscending }

        return LibraryFilterOptions(
            authors: authorOptions,
            publishers: publisherOptions,
            series: seriesOptions,
            kinds: kindOptions,
            tags: tagOptions,
            authorCanonicalMap: authorMap
        )
    }

    public static func apply(
        _ criteria: LibraryFilterCriteria,
        to books: [Book],
        sortOrder: LibrarySortOrder = .seriesDefault,
        authorCanonicalMap: [String: String]? = nil
    ) -> [Book] {
        let map = authorCanonicalMap ?? AuthorNormalizer.canonicalMap(for: books.map(\.author))
        let seriesKeyMap = VolumeSorter.canonicalSeriesKeyMap(for: books)
        let trimmedQuery = criteria.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let digitQuery = ISBNUtility.digitsOnly(trimmedQuery)

        let filtered = books.filter { book in
            if !criteria.selectedKinds.isEmpty && !criteria.selectedKinds.contains(book.kind) {
                return false
            }
            if !criteria.selectedPublishers.isEmpty && !criteria.selectedPublishers.contains(book.publisher) {
                return false
            }
            if !criteria.selectedSeriesKeys.isEmpty {
                let resolvedKey = seriesKeyMap[book.seriesKey] ?? book.seriesKey
                if !criteria.selectedSeriesKeys.contains(resolvedKey) && !criteria.selectedSeriesKeys.contains(book.seriesKey) {
                    return false
                }
            }
            if !criteria.selectedAuthors.isEmpty {
                let canonical = AuthorNormalizer.canonicalName(book.author, using: map)
                if !criteria.selectedAuthors.contains(canonical) {
                    return false
                }
            }
            if !criteria.selectedTags.isEmpty {
                let bookTags = Set(book.tags)
                if bookTags.isDisjoint(with: criteria.selectedTags) {
                    return false
                }
            }
            if !trimmedQuery.isEmpty {
                let haystack = [
                    book.title,
                    book.series,
                    book.displayTitleWithVolume,
                    book.author,
                    AuthorNormalizer.canonicalName(book.author, using: map),
                    book.publisher,
                    book.isbn,
                    book.purchaseChannel ?? "",
                    book.tags.joined(separator: " ")
                ].joined(separator: " ").lowercased()

                let matchesText = haystack.contains(trimmedQuery)
                let matchesISBN = !digitQuery.isEmpty && book.isbn.contains(digitQuery)
                if !matchesText && !matchesISBN {
                    return false
                }
            }
            return true
        }

        return VolumeSorter.sort(filtered, by: sortOrder)
    }
}
