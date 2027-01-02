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
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import java.net.URLEncoder
import java.util.concurrent.TimeUnit
import kotlin.math.roundToInt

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
        var bookObj: JSONObject? = null
        val breadcrumbs = mutableListOf<String>()

        for (block in blocks) {
            val json = try {
                JSONObject(block.trim())
            } catch (_: Exception) {
                continue
            }
            val typeStr = json.optString("@type")
            if (typeStr.contains("BreadcrumbList")) {
                val list = json.optJSONArray("itemListElement")
                if (list != null) {
                    for (i in 0 until list.length()) {
                        val name = list.optJSONObject(i)?.optString("name").orEmpty()
                        if (name.isNotEmpty()) breadcrumbs.add(name)
                    }
                }
            }
            if (typeStr.contains("Book") || typeStr.contains("Product")) {
                bookObj = json
            }
        }
        val obj = bookObj ?: return null
        val pageISBN = ISBNUtility.digitsOnly(obj.optString("isbn").ifEmpty { obj.optString("gtin13") })
        val target = ISBNUtility.digitsOnly(expectedISBN)
        if (target.isNotEmpty()) {
            val matchesJSON = pageISBN.isNotEmpty() && pageISBN == target
            if (!matchesJSON && !html.contains(target)) return null
        }

        val rawName = obj.optString("name").trim()
        if (rawName.isEmpty()) return null

        val authorName = when (val a = obj.opt("author")) {
            is JSONObject -> a.optString("name")
            is JSONArray -> (0 until a.length()).mapNotNull { a.optJSONObject(it)?.optString("name")?.takeIf(String::isNotEmpty) }.joinToString(" / ")
            is String -> a
            else -> ""
        }
        val publisherName = when (val p = obj.opt("publisher")) {
            is JSONObject -> p.optString("name").trim()
            is String -> p.trim()
            else -> ""
        }
        val parsed = TitleNormalizer.parse(rawName, breadcrumbs.joinToString(" / "), authorName, publisherName)

        val coverURL = when (val img = obj.opt("image")) {
            is JSONArray -> (0 until img.length()).mapNotNull { img.optString(it) }.firstOrNull { !HtmlParsingHelper.isPlaceholderCoverURL(it) }
            is String -> img.takeIf { !HtmlParsingHelper.isPlaceholderCoverURL(it) }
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
            val ldDesc = HtmlParsingHelper.stripHTMLTags(obj.optString("description"))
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

        val publishedYear = obj.optString("datePublished").takeIf { it.isNotEmpty() }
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
        var productObj: JSONObject? = null
        val breadcrumbs = mutableListOf<String>()

        for (block in blocks) {
            val json = try {
                JSONObject(block.trim())
            } catch (_: Exception) {
                continue
            }
            val typeStr = json.optString("@type")
            if (typeStr.contains("Product")) {
                productObj = json
            } else if (typeStr.contains("BreadcrumbList")) {
                val items = json.optJSONArray("itemListElement")
                if (items != null) {
                    for (i in 0 until items.length()) {
                        val name = items.optJSONObject(i)?.optString("name").orEmpty()
                        if (name.isNotEmpty()) breadcrumbs.add(name)
                    }
                }
            }
        }

        val rawTitle = productObj?.optString("name")?.takeIf { it.isNotEmpty() } ?: ogTitle.orEmpty()
        val trimmedTitle = TitleNormalizer.decodeBasicHTMLEntities(rawTitle).trim()
        if (trimmedTitle.isEmpty() || trimmedTitle == "台灣角川") return null

        val rawDesc = productObj?.optString("description")?.takeIf { it.isNotEmpty() }?.let { HtmlParsingHelper.stripHTMLTags(it) }
        val author = rawDesc?.let {
            HtmlParsingHelper.firstMatch("""作者[：:]\s*([^\n\r。，,（(]+)""", it)
        }?.let { AuthorNormalizer.clean(it) }.orEmpty()

        val regularPrice = productObj?.optJSONObject("offers")?.let { offers ->
            val p = offers.optDouble("price", -1.0)
            if (p > 0) p.roundToInt() else offers.optString("price").toDoubleOrNull()?.takeIf { it > 0 }?.roundToInt()
        }

        val parsed = TitleNormalizer.parse(trimmedTitle, breadcrumbs.joinToString(" / "), author, "台灣角川")
        val cover = if (HtmlParsingHelper.isPlaceholderCoverURL(ogImage)) null else ogImage

        val publishedYear = productObj?.optString("datePublished")?.takeIf { it.isNotEmpty() }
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
        return try {
            val items = JSONObject(resp.second).optJSONArray("items") ?: return null
            val info = items.optJSONObject(0)?.optJSONObject("volumeInfo") ?: return null
            val title = info.optString("title").trim()
            if (title.isEmpty()) return null
            val parsed = TitleNormalizer.parse(title)
            val authors = info.optJSONArray("authors")?.let { arr ->
                (0 until arr.length()).mapNotNull { arr.optString(it) }.joinToString(" / ")
            }.orEmpty()
            val img = info.optJSONObject("imageLinks")?.optString("thumbnail")
                ?.replace("http://", "https://")
            val year = HtmlParsingHelper.firstMatch("""(19\d{2}|20\d{2})""", info.optString("publishedDate"))
                ?.toIntOrNull()?.takeIf { it in 1950..2100 }
            BookLookupResult(
                isbn = isbn,
                found = true,
                title = parsed.title,
                series = parsed.series,
                volume = parsed.volume,
                author = AuthorNormalizer.clean(authors),
                publisher = info.optString("publisher"),
                edition = parsed.edition,
                kind = parsed.kind,
                coverURL = img?.takeIf { !HtmlParsingHelper.isPlaceholderCoverURL(it) },
                description = info.optString("description").takeIf { it.isNotEmpty() },
                descriptionSource = if (info.has("description")) "Google Books" else null,
                publishedYear = year,
                source = "Google Books",
                sourceLanguage = "foreign"
            )
        } catch (_: Exception) {
            null
        }
    }

    private suspend fun lookupOpenLibrary(isbn: String): BookLookupResult? {
        val resp = http.get("https://openlibrary.org/api/books?bibkeys=ISBN:$isbn&format=json&jscmd=data") ?: return null
        if (resp.first != 200) return null
        return try {
            val data = JSONObject(resp.second).optJSONObject("ISBN:$isbn") ?: return null
            val title = data.optString("title").trim()
            if (title.isEmpty()) return null
            val parsed = TitleNormalizer.parse(title)
            val authors = data.optJSONArray("authors")?.let { arr ->
                (0 until arr.length()).mapNotNull { arr.optJSONObject(it)?.optString("name") }.joinToString(" / ")
            }.orEmpty()
            val publisher = data.optJSONArray("publishers")?.optJSONObject(0)?.optString("name").orEmpty()
            val cover = data.optJSONObject("cover")?.let { c ->
                c.optString("large").ifEmpty { c.optString("medium") }
            }?.takeIf { it.isNotEmpty() }
            val year = HtmlParsingHelper.firstMatch("""(19\d{2}|20\d{2})""", data.optString("publish_date"))
                ?.toIntOrNull()?.takeIf { it in 1950..2100 }
            BookLookupResult(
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
        } catch (_: Exception) {
            null
        }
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
