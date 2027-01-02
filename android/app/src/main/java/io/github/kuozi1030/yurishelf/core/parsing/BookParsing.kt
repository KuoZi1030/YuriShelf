package io.github.kuozi1030.yurishelf.core.parsing

import io.github.kuozi1030.yurishelf.core.model.Book
import io.github.kuozi1030.yurishelf.core.model.BookKind
import io.github.kuozi1030.yurishelf.core.model.LibrarySortOrder
import io.github.kuozi1030.yurishelf.core.model.SeriesGroup
import io.github.kuozi1030.yurishelf.core.model.SeriesKey
import io.github.kuozi1030.yurishelf.core.model.VolumeSortKey

object ISBNUtility {
    fun digitsOnly(input: String): String = input.filter { it.isDigit() }

    fun isJapanesePriceBarcode(code: String): Boolean {
        val digits = digitsOnly(code)
        return digits.length == 13 && digits.startsWith("192")
    }

    fun isValidISBN13(code: String): Boolean {
        val digits = digitsOnly(code)
        if (digits.length != 13 || (!digits.startsWith("978") && !digits.startsWith("979"))) {
            return false
        }
        var sum = 0
        for (i in 0 until 12) {
            val v = digits[i] - '0'
            sum += v * if (i % 2 == 0) 1 else 3
        }
        val check = (10 - (sum % 10)) % 10
        return check == (digits[12] - '0')
    }

    fun pickValidISBN13(candidates: List<String>): String? {
        for (raw in candidates) {
            val digits = digitsOnly(raw)
            if (isJapanesePriceBarcode(digits)) continue
            if (isValidISBN13(digits)) return digits
        }
        return null
    }

    fun isTaiwanISBN(isbn: String): Boolean {
        val digits = digitsOnly(isbn)
        return digits.startsWith("978957") || digits.startsWith("978986") || digits.startsWith("978626")
    }
}

object EbookCleaner {
    private val patterns = listOf(
        Regex("【\\s*電子書\\s*】", RegexOption.IGNORE_CASE),
        Regex("\\[\\s*電子書\\s*]", RegexOption.IGNORE_CASE),
        Regex("[（(]\\s*電子書\\s*[)）]", RegexOption.IGNORE_CASE),
        Regex("《\\s*電子書\\s*》", RegexOption.IGNORE_CASE),
        Regex("【\\s*Kobo\\s*電子書\\s*】", RegexOption.IGNORE_CASE),
        Regex("[（(]\\s*e-?book\\s*[)）]", RegexOption.IGNORE_CASE),
        Regex("【\\s*e-?book\\s*】", RegexOption.IGNORE_CASE),
        Regex("^\\s*電子書[\\s：:／/\\-]+", RegexOption.IGNORE_CASE),
        Regex("[\\s：:／/\\-]+電子書\\s*$", RegexOption.IGNORE_CASE),
        Regex("\\s+電子書\\s*$", RegexOption.IGNORE_CASE)
    )

    fun clean(text: String): String {
        var result = text
        for (regex in patterns) {
            result = result.replace(regex, " ")
        }
        return result.replace(Regex("\\s{2,}"), " ").trim()
    }

    fun containsEbookMarker(text: String): Boolean = clean(text) != text.trim()
}

object AuthorNormalizer {
    private val rolePrefixes = listOf(
        "作者：", "作者:", "原作：", "原作:", "漫畫：", "漫畫:", "作畫：", "作畫:",
        "文：", "文:", "圖：", "圖:", "繪：", "繪:", "著：", "著:", "編著：", "編著:"
    )
    private val trailingRoleRegex = Regex("[\\s／/]+(著|繪|漫畫|原作|插畫|編著)\\s*$")
    private val brokenChars = setOf('?', '？', '□', '■', '▪', '▫', '・', '‧', '·', ',', '，', '、', '/', '／', ' ', '\t', '\n', '\r')

    fun clean(raw: String): String {
        val sb = StringBuilder()
        for (ch in raw) {
            val code = ch.code
            if (code == 0xFFFD) continue
            if (code in 0xE000..0xF8FF) continue
            if (code < 0x20 && ch != '\t' && ch != '\n' && ch != '\r') continue
            if (code in 0x7F..0x9F) continue
            sb.append(ch)
        }
        var text = sb.toString()
            .replace('\u3000', ' ')
            .replace("／", " / ")
            .trim()

        for (prefix in rolePrefixes) {
            if (text.startsWith(prefix)) {
                text = text.removePrefix(prefix).trim()
            }
        }
        text = text.replace(trailingRoleRegex, "")

        text = when {
            text.contains("、") -> text.split("、")
                .map { it.trim() }
                .filter { p -> p.isNotEmpty() && !p.all { it in brokenChars } }
                .joinToString("、")
            text.contains(" / ") -> text.split(" / ")
                .map { it.trim() }
                .filter { p -> p.isNotEmpty() && !p.all { it in brokenChars } }
                .joinToString(" / ")
            text.isNotEmpty() && text.all { it in brokenChars } -> ""
            else -> text
        }

        return text.replace(Regex("\\s{2,}"), " ").trim(' ', '、', ',', '，', '/', '／', '\t', '\n', '\r')
    }

    fun canonicalMap(authors: List<String>): Map<String, String> {
        val unique = authors.map(::clean).filter { it.isNotEmpty() }.distinct()
            .sortedWith(compareByDescending<String> { it.length }.thenBy { it })
        val map = mutableMapOf<String, String>()
        val canonicals = mutableListOf<String>()
        for (candidate in unique) {
            val cc = candidate.replace(" ", "").lowercase()
            val longer = canonicals.firstOrNull { existing ->
                val ce = existing.replace(" ", "").lowercase()
                cc.length >= 3 && (ce.length - cc.length) in 0..2 && ce.startsWith(cc)
            }
            if (longer != null) {
                map[candidate] = longer
            } else {
                canonicals.add(candidate)
                map[candidate] = candidate
            }
        }
        return map
    }

    fun canonicalName(author: String, map: Map<String, String>): String {
        val cleaned = clean(author)
        return map[cleaned] ?: cleaned
    }
}

object NonBookFilter {
    private val merchandiseKeywords = listOf(
        "拼圖", "壓克力", "立牌", "鑰匙圈", "吊飾", "掛軸", "掛畫", "掛物",
        "海報", "徽章", "胸章", "別針", "資料夾", "l夾", "滑鼠墊", "桌墊",
        "電競墊", "抱枕", "枕套", "毛毯", "法蘭絨毯", "毛巾", "浴巾", "手帕",
        "馬克杯", "保溫杯", "水壺", "杯墊", "帆布袋", "提袋", "購物袋", "托特包",
        "收納包", "收納盒", "卡套", "票卡夾", "證件套", "明信片組", "透卡",
        "色紙", "貼紙組", "公仔", "模型", "景品", "黏土人", "手辦", "玩偶",
        "娃娃", "布偶", "t恤", "痛t", "痛包", "短t", "長t", "帽t", "連帽", "外套", "帽子",
        "折疊傘", "雨傘", "週邊", "周邊", "精品", "角川精品", "御守", "後背包", "束口",
        "手機殼", "行動電源", "流沙磚", "拍立得", "金屬書籤", "無框畫", "布掛畫",
        "雙面壓克力", "壓克力磚", "造型悠遊卡", "一卡通", "悠遊卡", "眼鏡布", "應援扇",
        "零錢包", "飄帶", "手環", "頸繩", "掛繩", "證件帶", "(原作)", "（原作）",
        "孔內紙", "活頁紙", "筆記本", "便利貼", "原子筆", "自動鉛筆", "中性筆",
        "螢光筆", "鋼筆", "墨水", "橡皮擦", "修正帶", "立可帶", "膠帶", "剪刀",
        "美工刀", "計算機", "筆袋", "鉛筆盒", "訂書機", "長尾夾", "迴紋針",
        "信封", "信紙", "膠水", "口紅膠", "文件夾", "檔案夾", "孔夾"
    )
    private val variantMarkerRegex = Regex("(?:[A-Za-z]\\s*款|\\(綜\\)|（綜）|[(（]\\s*(?:XS|S|M|L|XL|XXL|2XL|F)\\s*[)）])")

    fun isNonBook(title: String, publisher: String = "", author: String = ""): Boolean {
        val lower = title.trim().lowercase()
        if (publisher.lowercase().contains("精品") || author.lowercase().contains("精品")) return true
        if (lower.isEmpty()) return false
        if (merchandiseKeywords.any { lower.contains(it) }) return true
        if (variantMarkerRegex.containsMatchIn(title)) return true
        return false
    }
}

data class ParsedBookTitle(
    val title: String,
    val series: String,
    val volume: String,
    val edition: String?,
    val kind: BookKind
)

object TitleNormalizer {
    private val bracketedEditions = listOf(
        Regex("[【\\[（(]\\s*首刷限定版\\s*[】\\]）)]") to "首刷限定版",
        Regex("[【\\[（(]\\s*首刷附錄版\\s*[】\\]）)]") to "首刷附錄版",
        Regex("[【\\[（(]\\s*首刷特別版\\s*[】\\]）)]") to "首刷特別版",
        Regex("[【\\[（(]\\s*首刷書盒版\\s*[】\\]）)]") to "首刷書盒版",
        Regex("[【\\[（(]\\s*首刷\\s*[】\\]）)]") to "首刷",
        Regex("[【\\[（(]\\s*特裝版\\s*[】\\]）)]") to "特裝版",
        Regex("[【\\[（(]\\s*特典版\\s*[】\\]）)]") to "特典版",
        Regex("[【\\[（(]\\s*限定版\\s*[】\\]）)]") to "限定版",
        Regex("[【\\[（(]\\s*豪華特裝版\\s*[】\\]）)]") to "豪華特裝版",
        Regex("[【\\[（(]\\s*愛藏版\\s*[】\\]）)]") to "愛藏版",
        Regex("[【\\[（(]\\s*典藏版\\s*[】\\]）)]") to "典藏版",
        Regex("[【\\[（(]\\s*完全版\\s*[】\\]）)]") to "完全版",
        Regex("[【\\[（(]\\s*新裝版\\s*[】\\]）)]") to "新裝版"
    )
    private val bareEditions = listOf(
        Regex("\\s*首刷限定版\\s*") to "首刷限定版",
        Regex("\\s*首刷附錄版\\s*") to "首刷附錄版",
        Regex("\\s*首刷特別版\\s*") to "首刷特別版",
        Regex("\\s*豪華特裝版\\s*") to "豪華特裝版",
        Regex("\\s*特裝版\\s*") to "特裝版",
        Regex("\\s*特典版\\s*") to "特典版",
        Regex("\\s*限定版\\s*") to "限定版",
        Regex("\\s*愛藏版\\s*") to "愛藏版",
        Regex("\\s*典藏版\\s*") to "典藏版",
        Regex("\\s*完全版\\s*") to "完全版",
        Regex("\\s*新裝版\\s*") to "新裝版"
    )
    private val completeRegex = Regex("[（(]\\s*完\\s*[)）]")
    private val restrictedRegex = Regex("[（(]\\s*限\\s*[)）]")
    private val promoRegex = Regex("【[^】]*(拆封|贈品|預購|博客來|金石堂|墊腳石|首刷贈|特典卡)[^】]*】")
    private val subtitlePatterns = listOf(
        Regex("\\s*[~～〜][^~～〜\\n]{2,}[~～〜]\\s*$"),
        Regex("[\\s　]+[^~～〜\\n]{2,}[~～〜]\\s*$"),
        Regex("\\s*[~～〜][^~～〜\\n]{3,}\\s*$"),
        Regex("\\s*(?:──|——)[^\\n]{3,}\\s*$")
    )

    fun parse(
        rawTitle: String,
        categoryHint: String? = null,
        authorHint: String? = null,
        publisherHint: String? = null
    ): ParsedBookTitle {
        var working = normalizeFullWidthDigits(decodeBasicHTMLEntities(rawTitle))
        working = EbookCleaner.clean(working)
        var kind = detectKind(working, categoryHint)
        val editionParts = mutableListOf<String>()

        for ((regex, canonical) in bracketedEditions) {
            if (regex.containsMatchIn(working)) {
                if (canonical !in editionParts) editionParts.add(canonical)
                working = working.replace(regex, " ")
            }
        }
        for ((regex, canonical) in bareEditions) {
            if (regex.containsMatchIn(working)) {
                if (canonical !in editionParts) editionParts.add(canonical)
                working = working.replace(regex, " ")
            }
        }

        var hasComplete = completeRegex.containsMatchIn(working)
        if (hasComplete) working = working.replace(completeRegex, " ")
        val hasRestricted = restrictedRegex.containsMatchIn(working)
        if (hasRestricted) working = working.replace(restrictedRegex, " ")
        working = working.replace(promoRegex, " ")

        val kindStripPatterns = listOf(
            Regex("[【\\[（(]\\s*(漫畫版|漫畫|輕小說|小說)\\s*[】\\]）)]"),
            Regex("\\s+(漫畫版|漫畫|輕小說|小說)\\s*$"),
            Regex("^\\s*(漫畫版|漫畫|輕小說|小說)\\s+")
        )
        for (regex in kindStripPatterns) {
            val match = regex.find(working)
            if (match != null) {
                if (kind == BookKind.UNKNOWN) {
                    kind = when {
                        match.value.contains("漫畫") -> BookKind.MANGA
                        match.value.contains("小說") -> BookKind.NOVEL
                        else -> BookKind.UNKNOWN
                    }
                }
                working = working.replace(regex, " ")
            }
        }

        val (titleWithoutVol, volume) = extractVolume(working)
        working = titleWithoutVol

        if (volume.isNotEmpty()) {
            val bareComplete = Regex("(?i)\\s*(?:完|END)\\s*$")
            if (bareComplete.containsMatchIn(working)) {
                hasComplete = true
                working = working.replace(bareComplete, "")
            }
        }

        val trailingFirst = Regex("\\s*首刷\\s*$")
        if (trailingFirst.containsMatchIn(working)) {
            if (editionParts.none { it.contains("首刷") }) editionParts.add("首刷")
            working = working.replace(trailingFirst, "")
        }

        val trailingKind = Regex("\\s*(漫畫版|漫畫|輕小說)\\s*$")
        trailingKind.find(working)?.let { match ->
            if (kind == BookKind.UNKNOWN) {
                kind = if (match.value.contains("漫畫")) BookKind.MANGA else BookKind.NOVEL
            }
            working = working.replace(trailingKind, "")
        }

        working = working
            .replace(Regex("\\s+~"), "~")
            .replace(Regex("\\s+～"), "～")
            .replace(Regex("\\s{2,}"), " ")
            .trim(' ', '\t', '\n', '\r', '-', '－', '：', ':', '/', '／')

        if (editionParts.isEmpty()) {
            if (hasRestricted) editionParts.add("限")
            if (hasComplete) editionParts.add("完")
        }
        val finalEdition = editionParts.takeIf { it.isNotEmpty() }?.joinToString("・")

        if (kind == BookKind.UNKNOWN && authorHint != null) {
            if (authorHint.contains("插畫") || authorHint.contains("繪者")) kind = BookKind.NOVEL
        }
        if (kind == BookKind.UNKNOWN && publisherHint != null) {
            if (publisherHint.contains("輕小說")) kind = BookKind.NOVEL
        }

        return ParsedBookTitle(working, working, volume, finalEdition, kind)
    }

    fun canonicalSeriesForGrouping(raw: String): String {
        var result = EbookCleaner.clean(raw).trim()
        if (result.isEmpty()) return ""
        for (regex in subtitlePatterns) {
            val match = regex.find(result)
            if (match != null) {
                val candidate = result.substring(0, match.range.first)
                    .trim(' ', '\t', '\n', '\r', '-', '－', '—', '：', ':', '/', '／')
                if (candidate.length >= 3) {
                    result = candidate
                    break
                }
            }
        }
        return result
            .replace(Regex("[。．\\s]+([（(])"), "$1")
            .replace(Regex("\\s{2,}"), " ")
            .trim()
    }

    private fun detectKind(title: String, categoryHint: String?): BookKind {
        if (title.contains("漫畫") || title.contains("コミック") || title.lowercase().contains("comic")) {
            return BookKind.MANGA
        }
        if (title.contains("輕小說") || title.contains("小說版")) return BookKind.NOVEL
        if (!categoryHint.isNullOrBlank()) {
            val fromHint = BookKind.fromRaw(categoryHint)
            if (fromHint.isKnown) return fromHint
        }
        return BookKind.UNKNOWN
    }

    private fun extractVolume(input: String): Pair<String, String> {
        val text = input.trim()

        Regex("[（(]\\s*0*(\\d+(?:\\.\\d+)?)\\s*[)）]").findAll(text).lastOrNull()?.let { m ->
            val vol = normalizeNumericVolume(m.groupValues[1])
            return text.replaceRange(m.range, " ") to vol
        }
        Regex("[（(]\\s*(上|中|下|前|後|前篇|後篇|全)\\s*[)）]").findAll(text).lastOrNull()?.let { m ->
            return text.replaceRange(m.range, "") to m.groupValues[1]
        }
        val explicit = listOf(
            Regex("第\\s*0*(\\d+(?:\\.\\d+)?)\\s*[集卷冊話]"),
            Regex("[卷巻]\\s*0*(\\d+(?:\\.\\d+)?)"),
            Regex("(?i)\\bvol\\.?\\s*0*(\\d+(?:\\.\\d+)?)\\b"),
            Regex("#\\s*0*(\\d+(?:\\.\\d+)?)\\b")
        )
        for (regex in explicit) {
            regex.findAll(text).lastOrNull()?.let { m ->
                val vol = normalizeNumericVolume(m.groupValues[1])
                return text.replaceRange(m.range, " ") to vol
            }
        }
        Regex("[\\s　]+0*(\\d{1,3}(?:\\.\\d+)?)\\s*$").find(text)?.let { m ->
            val rawNum = m.groupValues[1]
            val num = rawNum.toDoubleOrNull()
            if (num != null && num in 1.0..299.0) {
                return text.replaceRange(m.range, "") to normalizeNumericVolume(rawNum)
            }
        }
        Regex("(?<=[\\p{Han}\\p{Hiragana}\\p{Katakana}])0*(\\d{1,2})\\s*$").find(text)?.let { m ->
            val rawNum = m.groupValues[1]
            val num = rawNum.toIntOrNull()
            if (num != null && num in 1..99) {
                return text.replaceRange(m.range, "") to normalizeNumericVolume(rawNum)
            }
        }
        Regex("[\\s　\\-－]+(上|中|下|全)\\s*$").find(text)?.let { m ->
            return text.replaceRange(m.range, "") to m.groupValues[1]
        }
        return text to ""
    }

    private fun normalizeNumericVolume(raw: String): String = raw.toIntOrNull()?.toString() ?: raw

    fun normalizeFullWidthDigits(text: String): String = buildString(text.length) {
        for (ch in text) {
            if (ch in '\uFF10'..'\uFF19') append((ch.code - 0xFF10 + '0'.code).toChar()) else append(ch)
        }
    }

    fun decodeBasicHTMLEntities(text: String): String {
        var result = text
            .replace("&amp;", "&")
            .replace("&lt;", "<")
            .replace("&gt;", ">")
            .replace("&quot;", "\"")
            .replace("&#39;", "'")
            .replace("&apos;", "'")
            .replace("&nbsp;", " ")
            .replace("&#x27;", "'")
            .replace("&#x2F;", "/")
        result = Regex("&#(\\d+);").replace(result) { m ->
            val code = m.groupValues[1].toIntOrNull() ?: return@replace m.value
            if (code in 0..0x10FFFF) String(Character.toChars(code)) else m.value
        }
        result = Regex("&#[xX]([0-9a-fA-F]+);").replace(result) { m ->
            val code = m.groupValues[1].toIntOrNull(16) ?: return@replace m.value
            if (code in 0..0x10FFFF) String(Character.toChars(code)) else m.value
        }
        return result
    }
}

object DuplicateDetector {
    data class Match(val matchedBook: Book, val reason: String)

    private val strippedChars = setOf(
        ' ', '　', '，', ',', '。', '.', '！', '!', '？', '?', '～', '~', '※',
        '（', '）', '(', ')', '【', '】', '[', ']', '「', '」', '『', '』',
        '、', '：', ':', '・', '‧', '·', '-', '－', '—', '/', '／'
    )

    fun normalizeForMatch(text: String): String =
        text.lowercase().filter { it !in strippedChars }

    fun findDuplicate(
        isbn: String,
        series: String,
        volume: String,
        kind: BookKind,
        existingBooks: List<Book>,
        excludingId: String? = null
    ): Match? {
        val normISBN = ISBNUtility.digitsOnly(isbn)
        val normSeries = normalizeForMatch(TitleNormalizer.canonicalSeriesForGrouping(series))
        val normVol = VolumeSortKey.of(volume)

        for (book in existingBooks) {
            if (excludingId != null && book.id == excludingId) continue
            if (normISBN.isNotEmpty() && book.isbn.isNotEmpty() && normISBN == book.isbn) {
                return Match(book, "相同 ISBN")
            }
            if (normSeries.isEmpty() || normVol.text.isEmpty()) continue
            val bookSeries = normalizeForMatch(book.seriesKey.series)
            val bookVol = book.volumeSortKey
            val sameVolume = if (normVol.category == 0 && bookVol.category == 0) {
                normVol.numericValue == bookVol.numericValue
            } else {
                bookVol.text == normVol.text
            }
            if (bookSeries == normSeries && sameVolume) {
                if (kind.isKnown && book.kind.isKnown && kind != book.kind) continue
                return Match(book, "同系列同集數")
            }
        }
        return null
    }
}

object VolumeSorter {
    private val spinoffSuffixPrefixes = listOf(
        "ss", "future", "plus", "another", "extra", "zero", "after", "side",
        "外傳", "番外", "短篇", "合輯", "合集", "公式", "畫集", "設定", "精選"
    )

    fun canonicalSeriesKeyMap(books: List<Book>): Map<SeriesKey, SeriesKey> {
        if (books.isEmpty()) return emptyMap()
        val authorMap = AuthorNormalizer.canonicalMap(books.map { it.author })
        val authorsByKey = mutableMapOf<SeriesKey, MutableSet<String>>()
        val uniqueKeys = mutableSetOf<SeriesKey>()

        for (book in books) {
            val key = book.seriesKey
            uniqueKeys.add(key)
            val ca = AuthorNormalizer.canonicalName(book.author, authorMap)
            if (ca.isNotEmpty()) authorsByKey.getOrPut(key) { mutableSetOf() }.add(ca)
        }

        val resolved = mutableMapOf<SeriesKey, SeriesKey>()
        val keysByKind = uniqueKeys.groupBy { it.kind }

        for ((_, kindKeys) in keysByKind) {
            val ordered = kindKeys.sortedWith(
                compareBy<SeriesKey> { DuplicateDetector.normalizeForMatch(it.series).length }
                    .thenBy { it }
            )
            val canonicals = mutableListOf<Triple<SeriesKey, String, Set<String>>>()
            for (candidate in ordered) {
                val normCand = DuplicateDetector.normalizeForMatch(candidate.series)
                val candAuthors = authorsByKey[candidate].orEmpty()

                val exact = canonicals.firstOrNull { it.second.isNotEmpty() && it.second == normCand }
                if (exact != null) {
                    resolved[candidate] = exact.first
                    continue
                }
                val hasTrailingWave = candidate.series.endsWith("～") ||
                    candidate.series.endsWith("~") || candidate.series.endsWith("〜")
                val parent = canonicals.firstOrNull { (baseKey, baseNorm, baseAuthors) ->
                    if (baseNorm.length < 5 || normCand.length < baseNorm.length + 4 || !normCand.startsWith(baseNorm)) {
                        return@firstOrNull false
                    }
                    val suffix = normCand.drop(baseNorm.length)
                    if (spinoffSuffixPrefixes.any { suffix.startsWith(it) }) return@firstOrNull false
                    val sharesAuthor = candAuthors.isNotEmpty() && baseAuthors.isNotEmpty() &&
                        candAuthors.any { it in baseAuthors }
                    sharesAuthor || hasTrailingWave
                }
                if (parent != null) {
                    resolved[candidate] = parent.first
                } else {
                    resolved[candidate] = candidate
                    canonicals.add(Triple(candidate, normCand, candAuthors))
                }
            }
        }
        return resolved
    }

    fun sort(books: List<Book>, order: LibrarySortOrder = LibrarySortOrder.SERIES_DEFAULT): List<Book> {
        val keyMap = canonicalSeriesKeyMap(books)
        val defaultCmp = Comparator<Book> { a, b ->
            val lk = keyMap[a.seriesKey] ?: a.seriesKey
            val rk = keyMap[b.seriesKey] ?: b.seriesKey
            if (lk != rk) return@Comparator lk.compareTo(rk)
            val vc = a.volumeSortKey.compareTo(b.volumeSortKey)
            if (vc != 0) return@Comparator vc
            val ec = (a.edition ?: "").compareTo(b.edition ?: "", ignoreCase = true)
            if (ec != 0) return@Comparator ec
            a.isbn.compareTo(b.isbn)
        }

        val sorted = when (order) {
            LibrarySortOrder.SERIES_DEFAULT -> books.sortedWith(defaultCmp)
            LibrarySortOrder.ADDED_NEWEST -> books.sortedWith { a, b ->
                val c = b.createdEpochMillis.compareTo(a.createdEpochMillis)
                if (c != 0) c else defaultCmp.compare(a, b)
            }
            LibrarySortOrder.ADDED_OLDEST -> books.sortedWith { a, b ->
                val c = a.createdEpochMillis.compareTo(b.createdEpochMillis)
                if (c != 0) c else defaultCmp.compare(a, b)
            }
            LibrarySortOrder.PUBLISHED_NEWEST -> books.sortedWith { a, b ->
                val ly = a.publishedYear
                val ry = b.publishedYear
                when {
                    ly != null && ry != null && ly != ry -> ry.compareTo(ly)
                    ly != null && ry == null -> -1
                    ly == null && ry != null -> 1
                    else -> defaultCmp.compare(a, b)
                }
            }
            LibrarySortOrder.PUBLISHED_OLDEST -> books.sortedWith { a, b ->
                val ly = a.publishedYear
                val ry = b.publishedYear
                when {
                    ly != null && ry != null && ly != ry -> ly.compareTo(ry)
                    ly != null && ry == null -> -1
                    ly == null && ry != null -> 1
                    else -> defaultCmp.compare(a, b)
                }
            }
            LibrarySortOrder.PRICE_HIGH_TO_LOW -> books.sortedWith { a, b ->
                val lp = a.effectivePaidPrice
                val rp = b.effectivePaidPrice
                when {
                    lp != null && rp != null && lp != rp -> rp.compareTo(lp)
                    lp != null && rp == null -> -1
                    lp == null && rp != null -> 1
                    else -> defaultCmp.compare(a, b)
                }
            }
            LibrarySortOrder.PRICE_LOW_TO_HIGH -> books.sortedWith { a, b ->
                val lp = a.effectivePaidPrice
                val rp = b.effectivePaidPrice
                when {
                    lp != null && rp != null && lp != rp -> lp.compareTo(rp)
                    lp != null && rp == null -> -1
                    lp == null && rp != null -> 1
                    else -> defaultCmp.compare(a, b)
                }
            }
            LibrarySortOrder.AUTHOR_AZ -> {
                val authorMap = AuthorNormalizer.canonicalMap(books.map { it.author })
                books.sortedWith { a, b ->
                    val la = AuthorNormalizer.canonicalName(a.author, authorMap)
                    val ra = AuthorNormalizer.canonicalName(b.author, authorMap)
                    when {
                        la.isEmpty() != ra.isEmpty() -> if (la.isNotEmpty()) -1 else 1
                        la != ra -> la.compareTo(ra, ignoreCase = true)
                        else -> defaultCmp.compare(a, b)
                    }
                }
            }
            LibrarySortOrder.PUBLISHER_AZ -> books.sortedWith { a, b ->
                when {
                    a.publisher.isEmpty() != b.publisher.isEmpty() -> if (a.publisher.isNotEmpty()) -1 else 1
                    a.publisher != b.publisher -> a.publisher.compareTo(b.publisher, ignoreCase = true)
                    else -> defaultCmp.compare(a, b)
                }
            }
            LibrarySortOrder.SERIES_VOLUME_COUNT_DESC -> {
                val counts = books.groupingBy { keyMap[it.seriesKey] ?: it.seriesKey }.eachCount()
                books.sortedWith { a, b ->
                    val lc = counts[keyMap[a.seriesKey] ?: a.seriesKey] ?: 0
                    val rc = counts[keyMap[b.seriesKey] ?: b.seriesKey] ?: 0
                    if (lc != rc) rc.compareTo(lc) else defaultCmp.compare(a, b)
                }
            }
        }

        val pinned = sorted.filter { it.isPinned }
        if (pinned.isEmpty()) return sorted
        return pinned + sorted.filterNot { it.isPinned }
    }

    fun groupBySeries(books: List<Book>, order: LibrarySortOrder = LibrarySortOrder.SERIES_DEFAULT): List<SeriesGroup> {
        val keyMap = canonicalSeriesKeyMap(books)
        val sorted = sort(books, LibrarySortOrder.SERIES_DEFAULT)
        val buckets = mutableMapOf<SeriesKey, MutableList<Book>>()
        val kindsByName = mutableMapOf<String, MutableSet<BookKind>>()

        for (book in sorted) {
            val resolved = keyMap[book.seriesKey] ?: book.seriesKey
            buckets.getOrPut(resolved) { mutableListOf() }.add(book)
            if (resolved.kind.isKnown) {
                kindsByName.getOrPut(resolved.series) { mutableSetOf() }.add(resolved.kind)
            }
        }

        val groups = buckets.keys.sorted().map { key ->
            val hasSibling = (kindsByName[key.series]?.size ?: 0) > 1
            SeriesGroup(
                key = key,
                displayTitle = key.displayTitle(hasSiblingKind = hasSibling),
                books = buckets[key].orEmpty()
            )
        }

        val ordered = when (order) {
            LibrarySortOrder.SERIES_DEFAULT -> groups
            LibrarySortOrder.ADDED_NEWEST -> groups.sortedByDescending { g -> g.books.maxOfOrNull { it.createdEpochMillis } ?: 0L }
            LibrarySortOrder.ADDED_OLDEST -> groups.sortedBy { g -> g.books.minOfOrNull { it.createdEpochMillis } ?: Long.MAX_VALUE }
            LibrarySortOrder.PUBLISHED_NEWEST -> groups.sortedWith { a, b ->
                val ly = a.books.mapNotNull { it.publishedYear }.maxOrNull()
                val ry = b.books.mapNotNull { it.publishedYear }.maxOrNull()
                when {
                    ly != null && ry != null && ly != ry -> ry.compareTo(ly)
                    ly != null && ry == null -> -1
                    ly == null && ry != null -> 1
                    else -> a.key.compareTo(b.key)
                }
            }
            LibrarySortOrder.PUBLISHED_OLDEST -> groups.sortedWith { a, b ->
                val ly = a.books.mapNotNull { it.publishedYear }.minOrNull()
                val ry = b.books.mapNotNull { it.publishedYear }.minOrNull()
                when {
                    ly != null && ry != null && ly != ry -> ly.compareTo(ry)
                    ly != null && ry == null -> -1
                    ly == null && ry != null -> 1
                    else -> a.key.compareTo(b.key)
                }
            }
            LibrarySortOrder.PRICE_HIGH_TO_LOW -> groups.sortedByDescending { g -> g.books.mapNotNull { it.effectivePaidPrice }.sum() }
            LibrarySortOrder.PRICE_LOW_TO_HIGH -> groups.sortedBy { g -> g.books.mapNotNull { it.effectivePaidPrice }.sum() }
            LibrarySortOrder.AUTHOR_AZ -> groups.sortedBy { g -> g.books.firstOrNull { it.author.isNotEmpty() }?.author ?: "\uFFFF" }
            LibrarySortOrder.PUBLISHER_AZ -> groups.sortedBy { g -> g.books.firstOrNull { it.publisher.isNotEmpty() }?.publisher ?: "\uFFFF" }
            LibrarySortOrder.SERIES_VOLUME_COUNT_DESC -> groups.sortedByDescending { it.count }
        }

        val pinned = ordered.filter { g -> g.books.any { it.isPinned } }
        if (pinned.isEmpty()) return ordered
        return pinned + ordered.filterNot { g -> g.books.any { it.isPinned } }
    }
}

object MissingVolumeCalculator {
    fun missingVolumesForSeries(booksInSeries: List<Book>): List<Int> {
        val owned = booksInSeries.mapNotNull { it.numericVolume }.toSortedSet()
        val maxOwned = owned.maxOrNull() ?: return emptyList()
        if (maxOwned <= 1) return emptyList()
        return (1..maxOwned).filter { it !in owned }
    }
}
