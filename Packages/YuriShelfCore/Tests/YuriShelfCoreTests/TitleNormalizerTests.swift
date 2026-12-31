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
}
