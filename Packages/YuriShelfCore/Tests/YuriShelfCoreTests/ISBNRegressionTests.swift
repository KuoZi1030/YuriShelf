import Foundation
import Testing
@testable import YuriShelfCore

/// 規格書 PART 2 第 4.6 節：6 組 ISBN 查詢回歸測試案例。
/// 包含：
/// 1) 離線 Fixture 回歸測試（保證無網路 CI 永遠可重現驗證）
/// 2) 線上台灣真實書目回歸測試（直接連墊腳石／金石堂／台灣角川／Open Library 驗證真實解析）
@Suite("第 4.6 節 6 組 ISBN 回歸測試（離線 Fixture）")
struct ISBNOfflineRegressionTests {
    final class MockHTTPClient: HTTPClientProtocol, @unchecked Sendable {
        let routes: [String: (Int, String)]
        let deadImageURLs: Set<String>

        init(routes: [String: (Int, String)], deadImageURLs: Set<String> = []) {
            self.routes = routes
            self.deadImageURLs = deadImageURLs
        }

        func get(url: URL, headers: [String: String]) async throws -> HTTPResponse {
            let key = url.absoluteString
            if let hit = routes[key] {
                return HTTPResponse(statusCode: hit.0, finalURL: url, data: Data(hit.1.utf8))
            }
            return HTTPResponse(statusCode: 404, finalURL: url, data: Data())
        }

        func isReachableImage(url: URL) async -> Bool {
            !deadImageURLs.contains(url.absoluteString)
        }
    }

    private func makeMockService() -> TaiwanBookLookupService {
        let routes: [String: (Int, String)] = [
            // Case 1: 9786260251444 上伊那牡丹，醉姿如百合(1) - 金石堂查得＋墊腳石封面
            "https://www.tcsb.com.tw/api/products?query=9786260251444": (200, """
            {"data":[{"id":223910,"sku":"9786260251444","name":"上伊那牡丹，醉姿如百合(1)","url_key":"9786260251444","base_image":{"large_image_url":"https://www.tcsb.com.tw/media/product/223910/cover-large.webp"},"prices":{"regular":{"price":140},"final":{"price":126}}}]}
            """),
            "https://www.kingstone.com.tw/search/key/9786260251444": (200, """
            <li class="displayunit search-product"><a href="/basic/2019462028376/"><img alt="上伊那牡丹，醉姿如百合 01" src="https://assets.kingstone.com.tw/images/restricted.jpg"></a></li>
            """),
            "https://www.kingstone.com.tw/basic/2019462028376/": (200, """
            <script type="application/ld+json">{"@type":"BreadcrumbList","itemListElement":[{"name":"首頁"},{"name":"中文書"},{"name":"漫畫"},{"name":"GL /百合"}]}</script>
            <script type="application/ld+json">{"@type":["Product","Book"],"name":"上伊那牡丹，醉姿如百合 01","gtin13":"9786260251444","isbn":"9786260251444","author":{"name":"塀"},"publisher":{"name":"東立      "},"image":["https://assets.kingstone.com.tw/images/restricted.jpg"],"description":"酒與百合的青春物語。"}</script>
            <s><b class="sty00">140</b></s>元
            """),

            // Case 2: 9786260290498 上伊那牡丹，醉姿如百合(4) 首刷限定版 NT$170
            "https://www.tcsb.com.tw/api/products?query=9786260290498": (200, """
            {"data":[{"id":239796,"sku":"9786260290498","name":"上伊那牡丹，醉姿如百合(4)(首刷限定版)","url_key":"9786260290498","base_image":{"large_image_url":"https://www.tcsb.com.tw/media/product/239796/cover-large.webp"},"prices":{"regular":{"price":170},"final":{"price":153}}}]}
            """),
            "https://www.kingstone.com.tw/search/key/9786260290498": (200, """
            <li class="displayunit search-product"><a href="/basic/2019462334828/"><img alt="上伊那牡丹，醉姿如百合 (首刷限定版) 04"></a></li>
            """),
            "https://www.kingstone.com.tw/basic/2019462334828/": (200, """
            <script type="application/ld+json">{"@type":"BreadcrumbList","itemListElement":[{"name":"漫畫"},{"name":"GL /百合"}]}</script>
            <script type="application/ld+json">{"@type":["Product","Book"],"name":"上伊那牡丹，醉姿如百合 (首刷限定版) 04","gtin13":"9786260290498","author":{"name":"塀"},"publisher":{"name":"東立"},"description":"一喝醉就會變得大膽的大學生。"}</script>
            <s><b class="sty00">170</b></s>元
            """),

            // Case 3: 9786264451277 Lycoris Recoil 莉可麗絲(6) 無電子書字樣、台灣角川、有封面
            "https://www.tcsb.com.tw/api/products?query=9786264451277": (200, """
            {"data":[{"id":208089,"sku":"9786264451277","name":"【電子書】Lycoris Recoil 莉可麗絲(6)","url_key":"9786264451277","base_image":{"large_image_url":"https://www.tcsb.com.tw/media/product/208089/cover-large.webp"},"prices":{"regular":{"price":140},"final":{"price":119}}}]}
            """),
            "https://www.kingstone.com.tw/search/key/9786264451277": (200, """
            <li class="displayunit search-product"><a href="/basic/2800000230075/"><img alt="Lycoris Recoil 莉可麗絲（６）【電子書】"></a><span>電子書</span></li>
            <li class="displayunit search-product"><a href="/basic/2019461958568/"><img alt="Lycoris Recoil 莉可麗絲（６）"></a></li>
            """),
            "https://www.kingstone.com.tw/basic/2019461958568/": (200, """
            <script type="application/ld+json">{"@type":"BreadcrumbList","itemListElement":[{"name":"漫畫"},{"name":"GL /百合"}]}</script>
            <script type="application/ld+json">{"@type":["Product","Book"],"name":"Lycoris Recoil 莉可麗絲（６）","gtin13":"9786264451277","author":{"name":"備前やすのり"},"publisher":{"name":"台灣角川  "},"image":["https://assets.kingstone.com.tw/prodassets/439b9.jpg"],"description":"咖啡廳日常與秘密任務。"}</script>
            <s><b class="sty00">140</b></s>元
            """),

            // Case 4: 9786264455459 敬啟者，致往日盛開的花朵們(1) 封面補自台灣角川官網、簡介自金石堂
            "https://www.tcsb.com.tw/api/products?query=9786264455459": (200, "{\"data\":[]}"),
            "https://www.kingstone.com.tw/search/key/9786264455459": (200, """
            <li class="displayunit search-product"><a href="/basic/2019462067542/"><img alt="敬啟者，致往日盛開的花朵們（１）"></a></li>
            """),
            "https://www.kingstone.com.tw/basic/2019462067542/": (200, """
            <script type="application/ld+json">{"@type":"BreadcrumbList","itemListElement":[{"name":"漫畫"},{"name":"GL /百合"}]}</script>
            <script type="application/ld+json">{"@type":["Product","Book"],"name":"敬啟者，致往日盛開的花朵們（１）","gtin13":"9786264455459","author":{"name":"五十嵐純"},"publisher":{"name":"台灣角川"},"description":"一絲不苟的少女小霞，在圖書館發現一封被夾在書中的信。"}</script>
            """),
            "https://www.kadokawa.com.tw/products/9786264455459": (200, """
            <meta property="og:title" content="敬啟者，致往日盛開的花朵們 (1)" />
            <meta property="og:image" content="https://img.shoplineapp.com/media/image_clips/69ef11cf5787f745c1feb220/original.jpg?1777275343=&amp;owner_id=1" />
            <script type="application/ld+json">{"@type":"Product","name":"敬啟者，致往日盛開的花朵們 (1)","description":"【內容介紹】夾在書裡的一封信。【作者介紹】作者：五十嵐純","offers":{"@type":"Offer","price":140.0}}</script>
            """),

            // Case 5: 9784088725093 日版 ONE PIECE 1 (Open Library，必標外國來源)
            "https://openlibrary.org/api/books?bibkeys=ISBN:9784088725093&format=json&jscmd=data": (200, """
            {"ISBN:9784088725093":{"title":"ONE PIECE 1","authors":[{"name":"尾田栄一郎"}],"publishers":[{"name":"Shueisha"}],"subjects":[{"name":"form:manga"}],"cover":{"large":"https://covers.openlibrary.org/b/id/1041510-L.jpg"}}}
            """)
        ]
        return TaiwanBookLookupService(http: MockHTTPClient(routes: routes))
    }

    @Test("Case 1 (9786260251444): 上伊那牡丹，醉姿如百合 第1集、塀、東立")
    func case1_kamiinaBotan1() async {
        let res = await makeMockService().lookupIsbn("9786260251444")
        #expect(res.found)
        #expect(res.series == "上伊那牡丹，醉姿如百合")
        #expect(res.volume == "1")
        #expect(res.author == "塀")
        #expect(res.publisher == "東立")
        #expect(res.kind == .manga)
        #expect(res.coverURL?.contains("tcsb.com.tw") == true)
        #expect(res.price == 140)
        #expect(!res.sourceLanguage.isForeign)
    }

    @Test("Case 2 (9786260290498): 上伊那牡丹，醉姿如百合 第4集、首刷限定版、原價 170")
    func case2_kamiinaBotan4FirstPrint() async {
        let res = await makeMockService().lookupIsbn("9786260290498")
        #expect(res.found)
        #expect(res.series == "上伊那牡丹，醉姿如百合")
        #expect(res.volume == "4")
        #expect(res.edition == "首刷限定版")
        #expect(res.edition != "特裝版")
        #expect(res.price == 170)
    }

    @Test("Case 3 (9786264451277): Lycoris Recoil 莉可麗絲 第6集、台灣角川、無電子書字樣、有封面")
    func case3_lycorisRecoil6() async {
        let res = await makeMockService().lookupIsbn("9786264451277")
        #expect(res.found)
        #expect(res.series == "Lycoris Recoil 莉可麗絲")
        #expect(res.volume == "6")
        #expect(res.publisher == "台灣角川")
        #expect(!res.title.contains("電子書"))
        #expect(!res.series.contains("電子書"))
        #expect(res.coverURL != nil)
    }

    @Test("Case 4 (9786264455459): 敬啟者，致往日盛開的花朵們 第1集、五十嵐純、角川封面、金石堂簡介")
    func case4_haikeiFlowers1() async {
        let res = await makeMockService().lookupIsbn("9786264455459")
        #expect(res.found)
        #expect(res.series == "敬啟者，致往日盛開的花朵們")
        #expect(res.volume == "1")
        #expect(res.author == "五十嵐純")
        #expect(res.publisher == "台灣角川")
        #expect(res.coverURL?.contains("shoplineapp.com") == true)
        #expect(res.descriptionSource == "金石堂")
        #expect(res.price == 140)
    }

    @Test("Case 5 (9784088725093): 日版 ONE PIECE 第1集（Open Library、必標外國來源）")
    func case5_onePieceForeign() async {
        let res = await makeMockService().lookupIsbn("9784088725093")
        #expect(res.found)
        #expect(res.series == "ONE PIECE")
        #expect(res.volume == "1")
        #expect(res.sourceLanguage.isForeign)
        #expect(res.source == "Open Library")
    }

    @Test("Case 6 (9786269999999): 不存在 ISBN -> 回傳查無資料並保留 ISBN")
    func case6_nonExistentISBN() async {
        let res = await makeMockService().lookupIsbn("9786269999999")
        #expect(!res.found)
        #expect(res.isbn == "9786269999999")
        #expect(res.title.isEmpty)
    }

    @Test("金石堂 403 死圖封面自動攔截並由墊腳石補齊，同時保留金石堂真實故事簡介")
    func deadKingstoneCoverRescuedByTcsbWithSynopsis() async {
        let deadCover = "https://assets.kingstone.com.tw/book/images/product/20194/2019462407164/2019462407164m.jpg"
        let liveTcsbCover = "https://www.tcsb.com.tw/media/product/245497/candy-large.webp"
        let encodedTitle = "糖衣黑巧克力".addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!
        let routes: [String: (Int, String)] = [
            "https://www.kingstone.com.tw/search/key/\(encodedTitle)": (200, """
            <li class="displayunit search-product"><a href="/basic/2019462407164/"><img alt="糖衣黑巧克力 (全)" src="\(deadCover)"></a></li>
            """),
            "https://www.kingstone.com.tw/basic/2019462407164/": (200, """
            <script type="application/ld+json">{"@type":"BreadcrumbList","itemListElement":[{"name":"中文書"},{"name":"漫畫"},{"name":"GL /百合"}]}</script>
            <script type="application/ld+json">{"@type":["Product","Book"],"name":"糖衣黑巧克力 (全)","gtin13":"9786260287085","author":{"name":"幌山あき"},"publisher":{"name":"東立"},"image":["\(deadCover)"]}</script>
            <div class="pdintro_txt1field panelCon"><span>兩位少女在巧克力香氣中逐漸靠近的純愛物語。</span></div>
            <s><b class="sty00">150</b></s>元
            """),
            "https://www.tcsb.com.tw/api/products?query=9786260287085": (200, """
            {"data":[{"id":245497,"sku":"9786260287085","name":"糖衣黑巧克力(全)","url_key":"9786260287085","base_image":{"large_image_url":"\(liveTcsbCover)"},"prices":{"regular":{"price":150}}}]}
            """)
        ]
        let service = TaiwanBookLookupService(http: MockHTTPClient(routes: routes, deadImageURLs: [deadCover]))
        let detail = await service.fetchBookDetail(title: "糖衣黑巧克力", volume: nil, isbn: nil, kind: .manga)
        #expect(detail != nil)
        #expect(detail?.coverURL == liveTcsbCover)
        #expect(detail?.description?.contains("巧克力香氣") == true)
        #expect(detail?.descriptionSource == "金石堂")
        #expect(detail?.isbn == "9786260287085")
    }
}

/// 實網驗證測試（環境變數 `RUN_LIVE_ISBN_TESTS=1` 時執行，避免離線 CI 誤報）。
@Suite("第 4.6 節 6 組 ISBN 真實網路回歸測試")
struct ISBNLiveRegressionTests {
    private var shouldRunLive: Bool {
        ProcessInfo.processInfo.environment["RUN_LIVE_ISBN_TESTS"] == "1"
    }

    @Test("實網驗證全部 6 組 ISBN")
    func verifyAllSixLiveISBNs() async {
        guard shouldRunLive else { return }
        let service = TaiwanBookLookupService()

        let r1 = await service.lookupIsbn("9786260251444")
        #expect(r1.found)
        #expect(r1.series.contains("上伊那牡丹"))
        #expect(r1.volume == "1")
        #expect(r1.author.contains("塀"))
        #expect(r1.publisher.contains("東立"))
        #expect(r1.coverURL != nil)

        let r2 = await service.lookupIsbn("9786260290498")
        #expect(r2.found)
        #expect(r2.series.contains("上伊那牡丹"))
        #expect(r2.volume == "4")
        #expect(r2.edition == "首刷限定版")
        #expect(r2.price == 170)

        let r3 = await service.lookupIsbn("9786264451277")
        #expect(r3.found)
        #expect(r3.series.contains("莉可麗絲"))
        #expect(r3.volume == "6")
        #expect(r3.publisher.contains("角川"))
        #expect(!r3.title.contains("電子書"))
        #expect(r3.coverURL != nil)

        let r4 = await service.lookupIsbn("9786264455459")
        #expect(r4.found)
        #expect(r4.series.contains("敬啟者"))
        #expect(r4.volume == "1")
        #expect(r4.author.contains("五十嵐純"))
        #expect(r4.publisher.contains("角川"))
        #expect(r4.coverURL?.contains("shoplineapp.com") == true)
        #expect(r4.descriptionSource == "金石堂")

        let r5 = await service.lookupIsbn("9784088725093")
        #expect(r5.found)
        #expect(r5.series.uppercased().contains("ONE PIECE"))
        #expect(r5.volume == "1")
        #expect(r5.sourceLanguage.isForeign)

        let r6 = await service.lookupIsbn("9786269999999")
        #expect(!r6.found)
        #expect(r6.isbn == "9786269999999")
    }
}
