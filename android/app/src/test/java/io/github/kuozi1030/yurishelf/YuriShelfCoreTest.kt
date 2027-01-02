package io.github.kuozi1030.yurishelf

import io.github.kuozi1030.yurishelf.core.model.Book
import io.github.kuozi1030.yurishelf.core.model.BookKind
import io.github.kuozi1030.yurishelf.core.model.LibraryBackupArchive
import io.github.kuozi1030.yurishelf.core.model.LibrarySortOrder
import io.github.kuozi1030.yurishelf.core.network.KadokawaScraper
import io.github.kuozi1030.yurishelf.core.network.KingstoneScraper
import io.github.kuozi1030.yurishelf.core.parsing.DuplicateDetector
import io.github.kuozi1030.yurishelf.core.parsing.ISBNUtility
import io.github.kuozi1030.yurishelf.core.parsing.NonBookFilter
import io.github.kuozi1030.yurishelf.core.parsing.TitleNormalizer
import io.github.kuozi1030.yurishelf.core.parsing.VolumeSorter
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class YuriShelfCoreTest {

    @Test
    fun isbnValidationRejectsJapanesePriceBarcode() {
        assertTrue(ISBNUtility.isJapanesePriceBarcode("1929979007004"))
        assertFalse(ISBNUtility.isValidISBN13("1929979007004"))
        assertTrue(ISBNUtility.isValidISBN13("9786264452205"))
        assertEquals(
            "9786264452205",
            ISBNUtility.pickValidISBN13(listOf("1929979007004", "9786264452205"))
        )
    }

    @Test
    fun titleNormalizerParsesEditionKindAndVolume() {
        val parsed = TitleNormalizer.parse("上伊那牡丹，醉姿如百合（３）【首刷限定版】", categoryHint = "漫畫")
        assertEquals("3", parsed.volume)
        assertEquals("首刷限定版", parsed.edition)
        assertEquals(BookKind.MANGA, parsed.kind)
        assertEquals("上伊那牡丹，醉姿如百合", parsed.series)
    }

    @Test
    fun seriesGroupingSeparatesNovelAndMangaAndMergesSubtitleVariant() {
        val novel1 = Book(
            title = "我買下了與她的每週密會～以五千圓為藉口，共度兩人時光～",
            volume = "1",
            author = "宇田羽",
            kind = BookKind.NOVEL
        )
        val novel6 = Book(
            title = "我買下了與她的每週密會 在一個屋簷下，屬於兩人的祕密～",
            volume = "6",
            author = "宇田羽",
            kind = BookKind.NOVEL
        )
        val manga1 = Book(
            title = "我買下了與她的每週密會",
            volume = "1",
            author = "宇田羽",
            kind = BookKind.MANGA
        )
        val groups = VolumeSorter.groupBySeries(listOf(novel1, novel6, manga1))
        assertEquals(2, groups.size)
        val novelGroup = groups.first { it.key.kind == BookKind.NOVEL }
        assertEquals(2, novelGroup.count)
    }

    @Test
    fun sortingByPublishedYearAndPinned() {
        val b2021 = Book(id = "1", title = "A", publishedYear = 2021)
        val b2025 = Book(id = "2", title = "B", publishedYear = 2025)
        val bNone = Book(id = "3", title = "C", publishedYear = null, isPinned = true)

        val sorted = VolumeSorter.sort(listOf(b2021, b2025, bNone), LibrarySortOrder.PUBLISHED_NEWEST)
        assertEquals(listOf("3", "2", "1"), sorted.map { it.id })
    }

    @Test
    fun duplicateDetectorAllowsSameVolumeDifferentKind() {
        val existing = listOf(Book(title = "安達與島村", volume = "1", kind = BookKind.NOVEL))
        assertNull(DuplicateDetector.findDuplicate("", "安達與島村", "1", BookKind.MANGA, existing))
        assertNotNull(DuplicateDetector.findDuplicate("", "安達與島村", "1", BookKind.NOVEL, existing))
    }

    @Test
    fun nonBookFilterCatchesMerchandise() {
        assertTrue(NonBookFilter.isNonBook("壓克力立牌 A款"))
        assertTrue(NonBookFilter.isNonBook("造型悠遊卡"))
        assertFalse(NonBookFilter.isNonBook("安達與島村 1"))
    }

    @Test
    fun kingstoneAndKadokawaExtractPublishedYear() {
        val ksHtml = """
            <script type="application/ld+json">
            {"@type":"Book","name":"測試百合漫畫 1","isbn":"9786264452205","author":{"name":"作者A"},"publisher":{"name":"台灣角川"}}
            </script>
            <li><span>出版日：</span>2026/12/25</li>
            <s><b class="sty00">140</b></s>
        """.trimIndent()
        val ks = KingstoneScraper.parseProductPage(ksHtml, "9786264452205")
        assertNotNull(ks)
        assertEquals(2026, ks?.publishedYear)
        assertEquals(140, ks?.price)

        val kadoHtml = """
            <meta property="og:title" content="測試輕小說 2" />
            <script type="application/ld+json">
            {"@type":"Product","name":"測試輕小說 2","datePublished":"2024-08-15","offers":{"price":"250"}}
            </script>
        """.trimIndent()
        val kado = KadokawaScraper.parseProductPage(kadoHtml, "9786264681988")
        assertNotNull(kado)
        assertEquals(2024, kado?.publishedYear)
        assertEquals(250, kado?.price)
    }

    @Test
    fun iosBackupJsonDeserializesCleanly() {
        val iosJson = """
            {
              "schemaVersion": 1,
              "exportedAt": "2027-01-01T12:00:00Z",
              "appVersion": "1.9.2",
              "books": [
                {
                  "id": "11111111-1111-1111-1111-111111111111",
                  "title": "安達與島村",
                  "series": "安達與島村",
                  "volume": "1",
                  "author": "入間人間",
                  "publisher": "台灣角川",
                  "isbn": "9789575645526",
                  "kind": "小說",
                  "price": 180,
                  "paidPrice": 142,
                  "publishedYear": 2018,
                  "tags": ["校園", "療癒"],
                  "isPinned": true,
                  "createdAt": "2026-12-30T08:00:00Z",
                  "updatedAt": "2026-12-31T08:00:00Z"
                }
              ],
              "toBuyItems": [],
              "coversBase64": {}
            }
        """.trimIndent()
        val json = Json { ignoreUnknownKeys = true }
        val archive = json.decodeFromString<LibraryBackupArchive>(iosJson)
        assertEquals(1, archive.books.size)
        val book = archive.books.first()
        assertEquals(BookKind.NOVEL, book.kind)
        assertEquals(142, book.paidPrice)
        assertEquals(2018, book.publishedYear)
        assertTrue(book.isPinned)
        assertEquals(listOf("校園", "療癒"), book.tags)
    }
}
