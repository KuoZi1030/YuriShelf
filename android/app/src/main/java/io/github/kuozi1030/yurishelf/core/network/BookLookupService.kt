package io.github.kuozi1030.yurishelf.core.network

import io.github.kuozi1030.yurishelf.core.model.BookKind
import io.github.kuozi1030.yurishelf.core.model.BookLookupResult
import io.github.kuozi1030.yurishelf.core.model.VolumeSortKey
import io.github.kuozi1030.yurishelf.core.parsing.AuthorNormalizer
import io.github.kuozi1030.yurishelf.core.parsing.DuplicateDetector
import io.github.kuozi1030.yurishelf.core.parsing.EbookCleaner
import io.github.kuozi1030.yurishelf.core.parsing.ISBNUtility
import io.github.kuozi1030.yurishelf.core.parsing.NonBookFilter
import io.github.kuozi1030.yurishelf.core.parsing.TitleNormalizer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import java.net.URLEncoder
import java.util.concurrent.TimeUnit
import kotlin.math.roundToInt

private val scraperJson = Json {
    ignoreUnknownKeys = true
    isLenient = true
}

private fun JsonObject.str(key: String): String =
    (this[key] as? JsonPrimitive)?.contentOrNull?.trim().orEmpty()

private fun JsonObject.obj(key: String): JsonObject? = this[key] as? JsonObject
private fun JsonObject.arr(key: String): JsonArray? = this[key] as? JsonArray
private fun parseJsonObject(raw: String): JsonObject? = try {
    scraperJson.parseToJsonElement(raw.trim()) as? JsonObject
} catch (_: Exception) {
    null
}

object HtmlParsingHelper {
    fun firstMatch(pattern: String, text: String, group: Int = 1): String? {
        val regex = Regex(pattern, setOf(RegexOption.DOT_MATCHES_ALL, RegexOption.IGNORE_CASE))
        val match = regex.find(text) ?: return null
        return match.groupValues.getOrNull(group)
    }

    fun allMatches(pattern: String, text: String, group: Int = 1): List<String> {
        val regex = Regex(pattern, setOf(RegexOption.DOT_MATCHES_ALL, RegexOption.IGNORE_CASE))
        return regex.findAll(text).mapNotNull { it.groupValues.getOrNull(group) }.toList()
    }

    fun stripHTMLTags(html: String): String {
        var text = html
            .replace(Regex("(?i)<br\\s*/?>"), "\n")
            .replace(Regex("(?i)</p>"), "\n")
            .replace(Regex("<[^>]+>"), "")
        text = TitleNormalizer.decodeBasicHTMLEntities(text)
        text = text.replace(Regex("\\r\\n|\\r"), "\n")
        text = text.replace(Regex("\\n{3,}"), "\n\n")
        return text.trim()
    }

    fun isPlaceholderCoverURL(url: String?): Boolean {
        val lower = url?.trim()?.lowercase().orEmpty()
        if (lower.isEmpty()) return true
        val blocked = listOf(
            "restricted.jpg", "restricted.webp", "noimg", "no_image",
            "placeholder", "default_book", "frame_anniver", "imgframe"
        )
        return blocked.any { lower.contains(it) }
    }
}

class BookHttpClient(timeoutSeconds: Long = 15) {
    private val client = OkHttpClient.Builder()
        .connectTimeout(timeoutSeconds, TimeUnit.SECONDS)
        .readTimeout(timeoutSeconds, TimeUnit.SECONDS)
        .followRedirects(true)
        .build()

    suspend fun get(url: String, headers: Map<String, String> = emptyMap()): Pair<Int, String>? =
        withContext(Dispatchers.IO) {
            try {
                val reqBuilder = Request.Builder()
                    .url(url)
                    .header(
                        "User-Agent",
                        "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36"
                    )
                    .header("Accept-Language", "zh-TW,zh;q=0.9,en;q=0.8")
                headers.forEach { (k, v) -> reqBuilder.header(k, v) }
                client.newCall(reqBuilder.build()).execute().use { resp ->
                    resp.code to (resp.body?.string().orEmpty())
                }
            } catch (_: Exception) {
                null
            }
        }
}

object KingstoneScraper {
    data class SearchCandidate(
        val path: String,
        val title: String,
        val coverURL: String?,
        val isEbook: Boolean
    )

    fun isPhysicalBookPath(path: String): Boolean =
        path.startsWith("/basic/201") || path.startsWith("/basic/202") || path.startsWith("/basic/203")

    fun extractSearchCandidates(html: String): List<SearchCandidate> {
        val chunks = html.split("displayunit search-product")
        if (chunks.size <= 1) return emptyList()
        val results = mutableListOf<SearchCandidate>()
        val seen = mutableSetOf<String>()

        for (chunk in chunks.drop(1)) {
            val snippet = chunk.take(3500)
            val rawPath = HtmlParsingHelper.firstMatch("""href="(/basic/\d+)[^"]*"""", snippet) ?: continue
            if (!seen.add(rawPath)) continue
            val title = HtmlParsingHelper.firstMatch("""alt="([^"]+)"""", snippet)
                ?: HtmlParsingHelper.firstMatch("""title="([^"]+)"""", snippet)
                ?: ""
            val decodedTitle = TitleNormalizer.decodeBasicHTMLEntities(title)
            val cover = HtmlParsingHelper.firstMatch("""<img[^>]+src="(https://[^"]+)"""", snippet)
            val isEbook = rawPath.startsWith("/basic/280000") ||
                snippet.contains("電子書") ||
                EbookCleaner.containsEbookMarker(decodedTitle)
            results.add(
                SearchCandidate(
                    path = if (rawPath.endsWith("/")) rawPath else "$rawPath/",
                    title = decodedTitle,
                    coverURL = if (HtmlParsingHelper.isPlaceholderCoverURL(cover)) null else cover,
                    isEbook = isEbook
                )
            )
        }
        return results
    }

    fun parseSearchResultCards(html: String, maxResults: Int = 20): List<BookLookupResult> {
        val chunks = html.split("displayunit search-product")
        if (chunks.size <= 1) return emptyList()
        val results = mutableListOf<BookLookupResult>()

        for (chunk in chunks.drop(1)) {
            if (results.size >= maxResults) break
            val snippet = chunk.take(4000)
            val rawPath = HtmlParsingHelper.firstMatch("""href="(/basic/\d+)[^"]*"""", snippet) ?: continue
            val isEbook = rawPath.startsWith("/basic/280000") || snippet.contains(">電子書<")
            if (isEbook || !isPhysicalBookPath(rawPath)) continue
            val classbox = HtmlParsingHelper.firstMatch("""<div class="classbox">([\s\S]*?)</div>""", snippet).orEmpty()
            if (classbox.isNotEmpty()) {
                val isBook = listOf("中文書", "外文書", "英文書", "日文書", "簡體書", "港台書").any { classbox.contains(it) }
                if (!isBook || classbox.contains("/stationery/") || classbox.contains("文具")) continue
            }
            if (snippet.contains("/cvlife/images/")) continue

            val rawTitle = HtmlParsingHelper.firstMatch("""<h3[^>]*class="pdnamebox"[^>]*>[\s\S]*?<a[^>]*>(.*?)</a>""", snippet)
                ?: HtmlParsingHelper.firstMatch("""alt="([^"]+)"""", snippet)
                ?: ""
            val cleanRawTitle = HtmlParsingHelper.stripHTMLTags(rawTitle)
            if (cleanRawTitle.isEmpty() || NonBookFilter.isNonBook(cleanRawTitle)) continue

            val authorRaw = HtmlParsingHelper.firstMatch("""class="author"[^>]*>([\s\S]*?)</span>""", snippet)
                ?.let { HtmlParsingHelper.stripHTMLTags(it).replace(Regex("\\s*著\\s*$"), "") }.orEmpty()
            val pubRaw = HtmlParsingHelper.firstMatch("""class="publish"[^>]*>([\s\S]*?)</span>""", snippet)
                ?.let { HtmlParsingHelper.stripHTMLTags(it).replace(Regex("\\s*出版\\s*$"), "") }.orEmpty()
            if (NonBookFilter.isNonBook(cleanRawTitle, pubRaw, authorRaw)) continue

            val cover = listOfNotNull(
                HtmlParsingHelper.firstMatch("""<img[^>]+src="(https://assets\.kingstone\.com\.tw/book/images/product/[^"]+)"""", snippet),
                HtmlParsingHelper.firstMatch("""<source[^>]+srcset="(https://assets\.kingstone\.com\.tw/book/images/product/[^"]+)"""", snippet),
                HtmlParsingHelper.firstMatch("""<img[^>]+data-src="(https://[^"]+)"""", snippet),
                HtmlParsingHelper.firstMatch("""<img[^>]+src="(https://assets\.kingstone\.com\.tw/prodassets/[^"]+)"""", snippet)
            ).firstOrNull { !HtmlParsingHelper.isPlaceholderCoverURL(it) }

            var price: Int? = null
            var priceNote: String? = null
            val origStr = HtmlParsingHelper.firstMatch("""定價[^\d]{0,12}(\d{2,5})""", snippet)
            if (origStr != null) {
                price = origStr.toIntOrNull()
            } else {
                val saleStr = HtmlParsingHelper.firstMatch("""<b>(\d{2,5})</b>\s*元""", snippet)
                if (saleStr != null) {
                    price = saleStr.toIntOrNull()
                    priceNote = "售價"
                }
            }

            val kindHint = when {
                classbox.contains("/book/qqqq") || classbox.contains("/book/rc") || classbox.contains("輕小說") || classbox.contains("小說") -> "小說"
                classbox.contains("/book/hhhh") || classbox.contains("/book/pb") || classbox.contains("漫畫") -> "漫畫"
                snippet.contains("輕小說") -> "小說"
                snippet.contains("漫畫") -> "漫畫"
                else -> null
            }
            val parsed = TitleNormalizer.parse(cleanRawTitle, kindHint, authorRaw, pubRaw)

            results.add(
                BookLookupResult(
                    found = true,
                    title = parsed.title,
                    series = parsed.series,
                    volume = parsed.volume,
                    author = AuthorNormalizer.clean(authorRaw),
                    publisher = pubRaw.trim(),
                    edition = parsed.edition,
                    kind = parsed.kind,
                    coverURL = cover,
                    price = price,
                    priceNote = priceNote,
                    source = "金石堂"
                )
            )
        }
        return results
    }

    fun parseProductPage(html: String, expectedISBN: String): BookLookupResult? {
        val blocks = HtmlParsingHelper.allMatches(
            """<script[^>]*type=["']application/ld\+json["'][^>]*>([\s\S]*?)</script>""",
            html
        )
        var bookObj: JsonObject? = null
        val breadcrumbs = mutableListOf<String>()

        for (block in blocks) {
            val json = parseJsonObject(block) ?: continue
            val typeStr = json.str("@type")
            if (typeStr.contains("BreadcrumbList")) {
                json.arr("itemListElement")?.forEach { el ->
                    val name = (el as? JsonObject)?.str("name").orEmpty()
                    if (name.isNotEmpty()) breadcrumbs.add(name)
                }
            }
            if (typeStr.contains("Book") || typeStr.contains("Product")) {
                bookObj = json
            }
        }
        val obj = bookObj ?: return null
        val pageISBN = ISBNUtility.digitsOnly(obj.str("isbn").ifEmpty { obj.str("gtin13") })
        val target = ISBNUtility.digitsOnly(expectedISBN)
        if (target.isNotEmpty()) {
            val matchesJSON = pageISBN.isNotEmpty() && pageISBN == target
            if (!matchesJSON && !html.contains(target)) return null
        }

        val rawName = obj.str("name")
        if (rawName.isEmpty()) return null

        val authorName = when (val a: JsonElement? = obj["author"]) {
            is JsonObject -> a.str("name")
            is JsonArray -> a.mapNotNull { (it as? JsonObject)?.str("name")?.takeIf(String::isNotEmpty) }.joinToString(" / ")
            is JsonPrimitive -> a.contentOrNull.orEmpty()
            else -> ""
        }
        val publisherName = when (val p: JsonElement? = obj["publisher"]) {
            is JsonObject -> p.str("name")
            is JsonPrimitive -> p.contentOrNull?.trim().orEmpty()
            else -> ""
        }
        val parsed = TitleNormalizer.parse(rawName, breadcrumbs.joinToString(" / "), authorName, publisherName)

        val coverURL = when (val img: JsonElement? = obj["image"]) {
            is JsonArray -> img.mapNotNull { (it as? JsonPrimitive)?.contentOrNull }.firstOrNull { !HtmlParsingHelper.isPlaceholderCoverURL(it) }
            is JsonPrimitive -> img.contentOrNull?.takeIf { !HtmlParsingHelper.isPlaceholderCoverURL(it) }
            else -> null
        }

        var description: String? = null
        HtmlParsingHelper.firstMatch(
            """<div[^>]*class=["'][^"']*pdintro_txt1field[^"']*["'][^>]*>([\s\S]*?)</div>""",
            html
        )?.let { intro ->
            val cleaned = HtmlParsingHelper.stripHTMLTags(intro)
            if (cleaned.length >= 8) description = cleaned
        }
        if (description == null) {
            val ldDesc = HtmlParsingHelper.stripHTMLTags(obj.str("description"))
            if (ldDesc.isNotEmpty() && !ldDesc.contains("| ISBN:")) description = ldDesc
        }
        if (description == null) {
            HtmlParsingHelper.firstMatch("""property=["']og:description["'][^>]*content=["']([^"']+)["']""", html)?.let { og ->
                val cleaned = HtmlParsingHelper.stripHTMLTags(og)
                if (cleaned.isNotEmpty() && !cleaned.contains("| ISBN:")) description = cleaned
            }
        }

        val regularPrice = HtmlParsingHelper.firstMatch(
            """<s>\s*<b[^>]*class=["']sty00["'][^>]*>(\d{2,5})</b>\s*</s>""",
            html
        )?.toIntOrNull()?.takeIf { it > 0 }
            ?: HtmlParsingHelper.firstMatch("""定價[^0-9]{0,20}(\d{2,5})""", html)
                ?.toIntOrNull()?.takeIf { it > 0 }

        val publishedYear = obj.str("datePublished").takeIf { it.isNotEmpty() }
            ?.let { HtmlParsingHelper.firstMatch("""(19\d{2}|20\d{2})""", it)?.toIntOrNull() }
            ?.takeIf { it in 1950..2100 }
            ?: HtmlParsingHelper.firstMatch("""出版日(?:期)?[\s\S]{0,40}?(19\d{2}|20\d{2})""", html)
                ?.toIntOrNull()?.takeIf { it in 1950..2100 }

        return BookLookupResult(
            isbn = pageISBN.ifEmpty { target },
            found = true,
            title = parsed.title,
            series = parsed.series,
            volume = parsed.volume,
            author = AuthorNormalizer.clean(authorName),
            publisher = publisherName,
            edition = parsed.edition,
            kind = parsed.kind,
            coverURL = coverURL,
            description = description,
            descriptionSource = if (description != null) "金石堂" else null,
            price = regularPrice,
            publishedYear = publishedYear,
            source = "金石堂"
        )
    }
}

object KadokawaScraper {
    fun parseProductPage(html: String, isbn: String): BookLookupResult? {
        val ogTitle = HtmlParsingHelper.firstMatch("""property=["']og:title["'][^>]*content=["']([^"']+)["']""", html)
        val ogImage = HtmlParsingHelper.firstMatch("""property=["']og:image["'][^>]*content=["']([^"']+)["']""", html)
            ?.let { TitleNormalizer.decodeBasicHTMLEntities(it) }

        val blocks = HtmlParsingHelper.allMatches(
            """<script[^>]*type=["']application/ld\+json["'][^>]*>([\s\S]*?)</script>""",
            html
        )
        var productObj: JsonObject? = null
        val breadcrumbs = mutableListOf<String>()

        for (block in blocks) {
            val json = parseJsonObject(block) ?: continue
            val typeStr = json.str("@type")
            if (typeStr.contains("Product")) {
                productObj = json
            } else if (typeStr.contains("BreadcrumbList")) {
                json.arr("itemListElement")?.forEach { el ->
                    val name = (el as? JsonObject)?.str("name").orEmpty()
                    if (name.isNotEmpty()) breadcrumbs.add(name)
                }
            }
        }

        val rawTitle = productObj?.str("name")?.takeIf { it.isNotEmpty() } ?: ogTitle.orEmpty()
        val trimmedTitle = TitleNormalizer.decodeBasicHTMLEntities(rawTitle).trim()
        if (trimmedTitle.isEmpty() || trimmedTitle == "台灣角川") return null

        val rawDesc = productObj?.str("description")?.takeIf { it.isNotEmpty() }?.let { HtmlParsingHelper.stripHTMLTags(it) }
        val author = rawDesc?.let {
            HtmlParsingHelper.firstMatch("""作者[：:]\s*([^\n\r。，,（(]+)""", it)
        }?.let { AuthorNormalizer.clean(it) }.orEmpty()

        val regularPrice = productObj?.obj("offers")?.let { offers ->
            val p = (offers["price"] as? JsonPrimitive)?.doubleOrNull
            if (p != null && p > 0) p.roundToInt() else null
        }

        val parsed = TitleNormalizer.parse(trimmedTitle, breadcrumbs.joinToString(" / "), author, "台灣角川")
        val cover = if (HtmlParsingHelper.isPlaceholderCoverURL(ogImage)) null else ogImage

        val publishedYear = productObj?.str("datePublished")?.takeIf { it.isNotEmpty() }
            ?.let { HtmlParsingHelper.firstMatch("""(19\d{2}|20\d{2})""", it)?.toIntOrNull() }
            ?.takeIf { it in 1950..2100 }
            ?: rawDesc?.let {
                HtmlParsingHelper.firstMatch("""(?:出版|上市|發售)日(?:期)?[\s\S]{0,24}?(19\d{2}|20\d{2})""", it)?.toIntOrNull()
            }?.takeIf { it in 1950..2100 }
            ?: HtmlParsingHelper.firstMatch("""(?:出版|上市|發售)日(?:期)?[\s\S]{0,40}?(19\d{2}|20\d{2})""", html)
                ?.toIntOrNull()?.takeIf { it in 1950..2100 }

        return BookLookupResult(
            isbn = ISBNUtility.digitsOnly(isbn),
            found = true,
            title = parsed.title,
            series = parsed.series,
            volume = parsed.volume,
            author = author,
            publisher = "台灣角川",
            edition = parsed.edition,
            kind = parsed.kind,
            coverURL = cover,
            description = rawDesc,
            descriptionSource = if (rawDesc != null) "台灣角川" else null,
            price = regularPrice,
            publishedYear = publishedYear,
            source = "台灣角川"
        )
    }
}

class BookLookupService(private val http: BookHttpClient = BookHttpClient()) {
    suspend fun lookupByIsbn(rawIsbn: String): BookLookupResult? {
        val isbn = ISBNUtility.digitsOnly(rawIsbn)
        if (isbn.length !in 10..13) return null

        var merged = lookupKingstoneByIsbn(isbn)
        if (merged == null || merged.coverURL == null || merged.publishedYear == null || merged.description == null) {
            val kado = lookupKadokawaByIsbn(isbn)
            if (kado != null) merged = mergeResults(merged, kado)
        }
        if (merged == null) {
            merged = lookupGoogleBooks(isbn) ?: lookupOpenLibrary(isbn)
        } else if (merged.coverURL == null || merged.publishedYear == null) {
            val gb = lookupGoogleBooks(isbn)
            if (gb != null) merged = mergeResults(merged, gb)
        }
        return merged
    }

    suspend fun lookupByTitle(title: String, volume: String?, kind: BookKind = BookKind.UNKNOWN): BookLookupResult? {
        val cleanTitle = EbookCleaner.clean(title)
            .replace(Regex("(?i)\\s*(?:完|END)\\s*$"), "")
            .trim()
        if (cleanTitle.isEmpty()) return null
        val cleanVol = volume?.trim().orEmpty()

        val queries = mutableListOf<String>()
        if (cleanVol.isNotEmpty() && cleanTitle.length <= 14) queries.add("$cleanTitle $cleanVol")
        queries.add(cleanTitle)
        cleanTitle.split('，', ',', '：', ':', '～', '~', '！', '!', '。', '？', '?', '　')
            .firstOrNull()?.trim()?.takeIf { it.length >= 4 && it != cleanTitle }
            ?.let { if (it !in queries) queries.add(it) }

        var candidates = emptyList<KingstoneScraper.SearchCandidate>()
        for (q in queries) {
            val encoded = URLEncoder.encode(q, "UTF-8").replace("+", "%20")
            val resp = http.get("https://www.kingstone.com.tw/search/key/$encoded") ?: continue
            if (resp.first != 200) continue
            val found = KingstoneScraper.extractSearchCandidates(resp.second)
                .filter { !it.isEbook && KingstoneScraper.isPhysicalBookPath(it.path) && !NonBookFilter.isNonBook(it.title) }
            if (found.isNotEmpty()) {
                candidates = found
                break
            }
        }
        if (candidates.isEmpty()) return null

        val normTarget = DuplicateDetector.normalizeForMatch(cleanTitle)
        val targetVol = VolumeSortKey.of(cleanVol)

        val ranked = candidates.sortedByDescending { c ->
            val parsed = TitleNormalizer.parse(c.title)
            val normCand = DuplicateDetector.normalizeForMatch(parsed.series)
            var s = 0
            if (normCand == normTarget) s += 10
            else if (normCand.contains(normTarget) || normTarget.contains(normCand)) s += 5
            if (cleanVol.isNotEmpty()) {
                val candVol = VolumeSortKey.of(parsed.volume)
                if (candVol.category == 0 && targetVol.category == 0 && candVol.numericValue == targetVol.numericValue) s += 6
                else if (candVol.text == targetVol.text) s += 6
            }
            if (kind.isKnown && parsed.kind == kind) s += 4
            s
        }

        for (c in ranked.take(3)) {
            val resp = http.get("https://www.kingstone.com.tw${c.path}") ?: continue
            if (resp.first != 200) continue
            val parsed = KingstoneScraper.parseProductPage(resp.second, "") ?: continue
            val normParsed = DuplicateDetector.normalizeForMatch(parsed.series)
            val shortTarget = normTarget.take(minOf(6, normTarget.length))
            if (normParsed == normTarget || normParsed.contains(normTarget) || normTarget.contains(normParsed) ||
                (shortTarget.isNotEmpty() && normParsed.contains(shortTarget))
            ) {
                return parsed
            }
        }
        return null
    }

    suspend fun search(keyword: String, maxResults: Int = 24): List<BookLookupResult> {
        val trimmed = keyword.trim()
        if (trimmed.isEmpty()) return emptyList()
        val encoded = URLEncoder.encode(trimmed, "UTF-8").replace("+", "%20")
        val resp = http.get("https://www.kingstone.com.tw/search/key/$encoded") ?: return emptyList()
        if (resp.first != 200) return emptyList()
        return KingstoneScraper.parseSearchResultCards(resp.second, maxResults)
    }

    private suspend fun lookupKingstoneByIsbn(isbn: String): BookLookupResult? {
        val resp = http.get("https://www.kingstone.com.tw/search/key/$isbn") ?: return null
        if (resp.first != 200) return null
        val ordered = KingstoneScraper.extractSearchCandidates(resp.second).sortedBy { it.isEbook }
        var ebookFallback: BookLookupResult? = null
        for (c in ordered.take(4)) {
            val prod = http.get("https://www.kingstone.com.tw${c.path}") ?: continue
            if (prod.first != 200) continue
            val parsed = KingstoneScraper.parseProductPage(prod.second, isbn) ?: continue
            if (!c.isEbook) return parsed
            if (ebookFallback == null) ebookFallback = parsed
        }
        return ebookFallback
    }

    private suspend fun lookupKadokawaByIsbn(isbn: String): BookLookupResult? {
        val resp = http.get("https://www.kadokawa.com.tw/products/$isbn") ?: return null
        if (resp.first != 200) return null
        return KadokawaScraper.parseProductPage(resp.second, isbn)
    }

    private suspend fun lookupGoogleBooks(isbn: String): BookLookupResult? {
        val resp = http.get("https://www.googleapis.com/books/v1/volumes?q=isbn:$isbn") ?: return null
        if (resp.first != 200) return null
        val root = parseJsonObject(resp.second) ?: return null
        val info = (root.arr("items")?.firstOrNull() as? JsonObject)?.obj("volumeInfo") ?: return null
        val title = info.str("title")
        if (title.isEmpty()) return null
        val parsed = TitleNormalizer.parse(title)
        val authors = info.arr("authors")?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull }?.joinToString(" / ").orEmpty()
        val img = info.obj("imageLinks")?.str("thumbnail")?.replace("http://", "https://")?.takeIf { it.isNotEmpty() }
        val year = HtmlParsingHelper.firstMatch("""(19\d{2}|20\d{2})""", info.str("publishedDate"))
            ?.toIntOrNull()?.takeIf { it in 1950..2100 }
        val desc = info.str("description").takeIf { it.isNotEmpty() }
        return BookLookupResult(
            isbn = isbn,
            found = true,
            title = parsed.title,
            series = parsed.series,
            volume = parsed.volume,
            author = AuthorNormalizer.clean(authors),
            publisher = info.str("publisher"),
            edition = parsed.edition,
            kind = parsed.kind,
            coverURL = img?.takeIf { !HtmlParsingHelper.isPlaceholderCoverURL(it) },
            description = desc,
            descriptionSource = if (desc != null) "Google Books" else null,
            publishedYear = year,
            source = "Google Books",
            sourceLanguage = "foreign"
        )
    }

    private suspend fun lookupOpenLibrary(isbn: String): BookLookupResult? {
        val resp = http.get("https://openlibrary.org/api/books?bibkeys=ISBN:$isbn&format=json&jscmd=data") ?: return null
        if (resp.first != 200) return null
        val data = parseJsonObject(resp.second)?.obj("ISBN:$isbn") ?: return null
        val title = data.str("title")
        if (title.isEmpty()) return null
        val parsed = TitleNormalizer.parse(title)
        val authors = data.arr("authors")?.mapNotNull { (it as? JsonObject)?.str("name") }?.joinToString(" / ").orEmpty()
        val publisher = (data.arr("publishers")?.firstOrNull() as? JsonObject)?.str("name").orEmpty()
        val cover = data.obj("cover")?.let { c -> c.str("large").ifEmpty { c.str("medium") } }?.takeIf { it.isNotEmpty() }
        val year = HtmlParsingHelper.firstMatch("""(19\d{2}|20\d{2})""", data.str("publish_date"))
            ?.toIntOrNull()?.takeIf { it in 1950..2100 }
        return BookLookupResult(
            isbn = isbn,
            found = true,
            title = parsed.title,
            series = parsed.series,
            volume = parsed.volume,
            author = AuthorNormalizer.clean(authors),
            publisher = publisher,
            edition = parsed.edition,
            kind = parsed.kind,
            coverURL = cover,
            publishedYear = year,
            source = "Open Library",
            sourceLanguage = "foreign"
        )
    }

    private fun mergeResults(primary: BookLookupResult?, secondary: BookLookupResult): BookLookupResult {
        if (primary == null) return secondary
        return primary.copy(
            title = primary.title.ifEmpty { secondary.title },
            series = primary.series.ifEmpty { secondary.series },
            volume = primary.volume.ifEmpty { secondary.volume },
            author = primary.author.ifEmpty { secondary.author },
            publisher = primary.publisher.ifEmpty { secondary.publisher },
            edition = primary.edition ?: secondary.edition,
            kind = if (primary.kind.isKnown) primary.kind else secondary.kind,
            coverURL = primary.coverURL ?: secondary.coverURL,
            description = primary.description ?: secondary.description,
            descriptionSource = primary.descriptionSource ?: secondary.descriptionSource,
            price = primary.price ?: secondary.price,
            publishedYear = primary.publishedYear ?: secondary.publishedYear
        )
    }
}
