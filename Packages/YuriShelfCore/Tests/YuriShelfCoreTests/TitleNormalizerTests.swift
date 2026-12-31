import Testing
@testable import YuriShelfCore

@Suite("書名與作者正規化測試")
struct TitleNormalizerTests {
    @Test("安達與島村(3) 漫畫 -> series + volume + kind")
    func adachiAndShimamuraManga() {
        let parsed = TitleNormalizer.parse(rawTitle: "安達與島村(3) 漫畫")
        #expect(parsed.series == "安達與島村")
        #expect(parsed.volume == "3")
        #expect(parsed.kind == .manga)
    }

    @Test("每週密會保留副標題並拆出集數")
    func weeklyMeetingRetainsSubtitle() {
        let parsed = TitleNormalizer.parse(rawTitle: "我買下了與她的每週密會(1)~以五千圓為藉口，共度兩人時光~")
        #expect(parsed.series == "我買下了與她的每週密會~以五千圓為藉口，共度兩人時光~")
        #expect(parsed.volume == "1")
    }

    @Test("上／下集非數字集數與首刷附錄版解析")
    func nonNumericVolumeAndFirstPrintAppendixEdition() {
        let parsed = TitleNormalizer.parse(rawTitle: "我的女神今天依然完美~從今以後，直到永遠~(上)【首刷附錄版】")
        #expect(parsed.series == "我的女神今天依然完美~從今以後，直到永遠~")
        #expect(parsed.volume == "上")
        #expect(parsed.edition == "首刷附錄版")
    }

    @Test("首刷限定版與特裝版嚴格區分")
    func firstPrintLimitedNotConfusedWithSpecial() {
        let firstPrint = TitleNormalizer.parse(rawTitle: "上伊那牡丹，醉姿如百合(4) 首刷限定版")
        let special = TitleNormalizer.parse(rawTitle: "上伊那牡丹，醉姿如百合(4)【特裝版】")
        #expect(firstPrint.series == "上伊那牡丹，醉姿如百合")
        #expect(firstPrint.volume == "4")
        #expect(firstPrint.edition == "首刷限定版")
        #expect(special.edition == "特裝版")
        #expect(firstPrint.edition != special.edition)
    }

    @Test("全形數字與電子書字樣清理")
    func fullWidthDigitsAndEbookCleaning() {
        let a = TitleNormalizer.parse(rawTitle: "【電子書】Lycoris Recoil 莉可麗絲（６）")
        let b = TitleNormalizer.parse(rawTitle: "敬啟者，致往日盛開的花朵們（１）(電子書)")
        #expect(a.series == "Lycoris Recoil 莉可麗絲")
        #expect(a.volume == "6")
        #expect(!a.title.contains("電子書"))
        #expect(b.series == "敬啟者，致往日盛開的花朵們")
        #expect(b.volume == "1")
        #expect(!b.title.contains("電子書"))
    }

    @Test("作者截斷分身合併")
    func authorTruncationMerging() {
        let map = AuthorNormalizer.canonicalMap(for: ["備前やすのり", "備前やすの", "塀", "五十嵐純"])
        #expect(AuthorNormalizer.canonicalName("備前やすの", using: map) == "備前やすのり")
        #expect(AuthorNormalizer.canonicalName("備前やすのり", using: map) == "備前やすのり")
        #expect(AuthorNormalizer.canonicalName("塀", using: map) == "塀")
    }

    @Test("日版價格條碼自動排除")
    func japanesePriceBarcodeExcluded() {
        #expect(ISBNUtility.isJapanesePriceBarcode("1929979006805"))
        #expect(!ISBNUtility.isValidISBN13("1929979006805"))
        #expect(ISBNUtility.isValidISBN13("9786260251444"))
        #expect(ISBNUtility.pickValidISBN13(from: ["1929979006805", "9786260251444"]) == "9786260251444")
    }

    @Test("無空白尾隨集數（如輕鬆百合09）正確拆解，且金石堂搜尋卡封面網址正確擷取")
    func attachedVolumeAndKingstoneCardCover() {
        let p9 = TitleNormalizer.parse(rawTitle: "輕鬆百合09")
        let p12 = TitleNormalizer.parse(rawTitle: "輕鬆百合12")
        #expect(p9.series == "輕鬆百合")
        #expect(p9.volume == "9")
        #expect(p12.series == "輕鬆百合")
        #expect(p12.volume == "12")

        let cardHTML = """
        <li class="displayunit search-product">
          <div class="coverbox">
            <a href="/basic/2019479964179/?lid=search">
              <picture>
                <source type="image/webp" srcset="https://assets.kingstone.com.tw/book/images/product/20194/2019479964179/2019479964179m.webp" />
                <img alt="輕鬆百合 17" src="https://assets.kingstone.com.tw/book/images/product/20194/2019479964179/2019479964179m.jpg" />
              </picture>
              <img src="https://assets.kingstone.com.tw/images/frame_anniver_20261008.png" class="imgFrame" />
            </a>
          </div>
          <h3 class="pdnamebox"><a href="/basic/2019479964179/">輕鬆百合 17</a></h3>
          <span class="author"><b><a>なもり</a></b> 著</span>
          <span class="publish"><b><a>東立</a></b> 出版</span>
        </li>
        """
        let cards = KingstoneScraper.parseSearchResultCards(html: cardHTML, maxResults: 5)
        #expect(cards.count == 1)
        #expect(cards[0].series == "輕鬆百合")
        #expect(cards[0].volume == "17")
        #expect(cards[0].author == "なもり")
        #expect(cards[0].publisher == "東立")
        #expect(cards[0].coverURL == "https://assets.kingstone.com.tw/book/images/product/20194/2019479964179/2019479964179m.jpg")
    }

    @Test("金石堂 GL/百合輕小說分類頁（/book/rca）正確擷取小說、作者、封面與特價標註")
    func kingstoneCategoryNovelCardParsing() {
        let html = """
        <div class="mod_prod_card shadow-med" data-prodno="2018612773241">
          <div class="coverbox">
            <a href="/basic/2018612773241/?lid=categoryranking_book_rca">
              <picture>
                <source type="image/webp" srcset="https://assets.kingstone.com.tw/prodassets/a3415dfb75193a41m.webp" />
                <img alt="轉生公主與天才千金的魔法革命(12)" src="https://assets.kingstone.com.tw/prodassets/a3415dfb75193a41m.jpg" />
              </picture>
              <img src="https://assets.kingstone.com.tw/images/frame_anniver_20261008.png" class="imgFrame" />
            </a>
          </div>
          <h3 class="pdnamebox height2"><a href="/basic/2018612773241/">轉生公主與天才千金的魔法革命(12)</a></h3>
          <div class="author"><a>鴉ぴえろ</a> &nbsp;著</div>
          <div class="priceset"><span><b class="b1">79</b>折</span><span>特價<b><span data-price="2018612773241">189</span></b>元</span></div>
        </div>
        """
        let novels = KingstoneScraper.parseCategoryCards(html: html, forcedKind: .novel, maxResults: 10)
        #expect(novels.count == 1)
        #expect(novels[0].series == "轉生公主與天才千金的魔法革命")
        #expect(novels[0].volume == "12")
        #expect(novels[0].kind == .novel)
        #expect(novels[0].author == "鴉ぴえろ")
        #expect(novels[0].price == 189)
        #expect(novels[0].priceNote == "售價")
        #expect(novels[0].coverURL == "https://assets.kingstone.com.tw/prodassets/a3415dfb75193a41m.jpg")
    }

    @Test("非書籍周邊過濾、尾隨首刷清理與標點符號系列正規化合併")
    func nonBookFilteringAndSeriesNormalization() {
        #expect(NonBookFilter.isNonBook(title: "1000片拼圖(直向)-莉可麗絲A款(綜)"))
        #expect(NonBookFilter.isNonBook(title: "志乃與戀(原作) 掛物壓克力立牌 A"))
        #expect(NonBookFilter.isNonBook(title: "我買下了與她的每週密會～以五千圓為藉口，共度兩人時光～(原作)雙面壓克力鑰匙圈"))
        #expect(NonBookFilter.isNonBook(title: "靠死亡遊戲混飯吃。(原作) 全彩痛T (L)"))
        #expect(NonBookFilter.isNonBook(title: "我在意的對象並不是男人(原作) 御守 B"))
        #expect(NonBookFilter.isNonBook(title: "某商品", publisher: "角川精品"))
        #expect(!NonBookFilter.isNonBook(title: "安達與島村(13)首刷"))
        #expect(!NonBookFilter.isNonBook(title: "我買下了與她的每週密會(4)～以五千圓為藉口，共度兩人時光～"))

        let firstPrint = TitleNormalizer.parse(rawTitle: "安達與島村(13)首刷")
        #expect(firstPrint.series == "安達與島村")
        #expect(firstPrint.volume == "13")
        #expect(firstPrint.edition == "首刷")

        let n1 = DuplicateDetector.normalizeForMatch("我們不可能成為戀人！絕對不行（※似乎可行？）")
        let n2 = DuplicateDetector.normalizeForMatch("我們不可能成為戀人！絕對不行 (似乎可行？)")
        let n3 = DuplicateDetector.normalizeForMatch("我們不可能成為戀人！絕對不行。（※似乎可行？）")
        #expect(n1 == n2)
        #expect(n2 == n3)
    }

    @Test("金石堂商品頁優先擷取 pdintro_txt1field 真實故事簡介而非 JSON-LD 單行書目")
    func kingstoneProductPageExtractsRealStorySynopsis() {
        let html = """
        <script type="application/ld+json">
        {"@type":["Product","Book"],"gtin13":"9786264455183","name":"安達與島村SS（２）","author":{"name":"入間人間"},"publisher":{"name":"台灣角川"},"description":"安達與島村SS（２） | 作者: 入間人間 | ISBN: 9786264455183"}
        </script>
        <div class="pdintro_txt1field panelCon">
          <span>★描述兩人之間比日常還要日常的短篇小故事第二彈！<br />我已經跟安達同居了一段時間。</span>
        </div>
        """
        let parsed = KingstoneScraper.parseProductPage(html: html, expectedISBN: "9786264455183")
        #expect(parsed != nil)
        #expect(parsed?.description?.contains("短篇小故事第二彈") == true)
        #expect(parsed?.description?.contains("| ISBN:") == false)
        #expect(parsed?.descriptionSource == "金石堂")
    }

    @Test("金石堂文具部門與墊腳石非 ISBN 商品由白名單徹底過濾")
    func stationeryAndNonISBNFilteredByWhitelist() {
        let stationeryHTML = """
        <li class="displayunit search-product">
          <div class="classbox"><span class="book">文具</span><a href="/stationery/"></a></div>
          <h3 class="pdnamebox"><a href="/basic/2081230000259/">18k上2孔內紙</a></h3>
        </li>
        """
        let ksFiltered = KingstoneScraper.parseSearchResultCards(html: stationeryHTML, maxResults: 10)
        #expect(ksFiltered.isEmpty)

        let tcsbJSON = """
        {"data":[
          {"sku":"4710000123456","name":"某牌活頁夾"},
          {"sku":"9786260251444","name":"上伊那牡丹，醉姿如百合(1)","prices":{"regular":{"price":140}}}
        ]}
        """.data(using: .utf8)!
        let tcsbFiltered = TcsbScraper.parseSearchResponse(data: tcsbJSON)
        #expect(tcsbFiltered.count == 1)
        #expect(tcsbFiltered[0].isbn == "9786260251444")

        let bareComplete = TitleNormalizer.parse(rawTitle: "敗給性格惡劣的天才兒時玩伴，初體驗全部被她奪走了（４）完")
        #expect(bareComplete.series == "敗給性格惡劣的天才兒時玩伴，初體驗全部被她奪走了")
        #expect(bareComplete.volume == "4")
        #expect(bareComplete.edition == "完")

        let hyphenFull = TitleNormalizer.parse(rawTitle: "摯友好像有了心上人-全")
        #expect(hyphenFull.series == "摯友好像有了心上人")
        #expect(hyphenFull.volume == "全")

        let merchCardHTML = """
        <div class="mod_prod_card shadow-med" data-prodno="2007031191231">
          <h3 class="pdnamebox"><a href="/basic/2007031191231/">孤獨搖滾-眼鏡布-本體</a></h3>
        </div>
        <div class="mod_prod_card shadow-med" data-prodno="3030000098372">
          <h3 class="pdnamebox"><a href="/basic/3030000098372/">孤獨搖滾造型悠遊卡-喜多郁代</a></h3>
        </div>
        """
        #expect(KingstoneScraper.parseCategoryCards(html: merchCardHTML, forcedKind: .manga).isEmpty)
    }
}
