import XCTest

/// 真實 iOS 模擬器全流程 UI 自動化測試 ＋ 深淺色全畫面截圖巡檢。
/// - 透過 `--uitesting` 啟動隔離暫存書庫，絕不影響正式使用者資料。
/// - 每個主要畫面皆儲存高解析 PNG 截圖（寫入 `UITEST_SCREENSHOT_DIR` 並同時附加於 XCTAttachment），
///   供 CI 上傳 Artifact 進行逐張畫面檢查。
final class YuriShelfUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func capture(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        if let dirPath = ProcessInfo.processInfo.environment["UITEST_SCREENSHOT_DIR"], !dirPath.isEmpty {
            let dirURL = URL(fileURLWithPath: dirPath, isDirectory: true)
            try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
            let fileURL = dirURL.appendingPathComponent("\(name).png")
            try? screenshot.pngRepresentation.write(to: fileURL, options: .atomic)
        }
    }

    private func launchApp(arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func pause(_ seconds: TimeInterval = 0.55) {
        Thread.sleep(forTimeInterval: seconds)
    }

    // MARK: - 1. Dark Mode Full Journey

    func test01_DarkModeFullUserJourneyAndScreenshots() throws {
        let app = launchApp(arguments: ["--uitesting", "--uitesting-seed"])
        XCTAssertTrue(app.staticTexts["我的書架"].waitForExistence(timeout: 8))
        pause(0.8)
        capture("01_dark_bookshelf_list")

        // 切換至系列分組
        let seriesBtn = app.buttons["系列分組"]
        XCTAssertTrue(seriesBtn.waitForExistence(timeout: 4))
        seriesBtn.tap()
        pause(0.6)
        capture("02_dark_series_grouped")

        // 折疊第一個系列驗證抽屜動畫不重疊
        let firstSeriesHeader = app.buttons.matching(NSPredicate(format: "label CONTAINS '已展開，點一下收合'")).firstMatch
        if firstSeriesHeader.waitForExistence(timeout: 3) {
            firstSeriesHeader.tap()
            pause(0.5)
            capture("03_dark_series_collapsed")
            // 再展開回來
            let collapsedHeader = app.buttons.matching(NSPredicate(format: "label CONTAINS '已收合，點一下展開'")).firstMatch
            if collapsedHeader.waitForExistence(timeout: 3) {
                collapsedHeader.tap()
                pause(0.45)
            }
        }

        // 切換至封面牆（同時驗證捲動時底部導覽膠囊向右縮成一顆球、點一下再次展開，且不會上界卡死）
        app.swipeUp()
        pause(0.45)
        let expandOrbBtn = app.buttons["展開導覽列"].firstMatch
        if expandOrbBtn.waitForExistence(timeout: 3) {
            capture("04b_dark_dock_collapsed_orb")
            expandOrbBtn.tap()
            pause(0.45)
        }
        let wallBtn = app.buttons["封面牆模式"]
        XCTAssertTrue(wallBtn.waitForExistence(timeout: 4))
        wallBtn.tap()
        pause(0.65)
        XCTAssertTrue(app.staticTexts["上伊那牡丹，醉姿如百合 1"].firstMatch.waitForExistence(timeout: 4))
        capture("04_dark_cover_wall")

        // 切回清單模式並進入批量管理
        app.buttons["清單模式"].tap()
        pause(0.45)
        let batchBtn = app.buttons["批量管理書籍"]
        XCTAssertTrue(batchBtn.waitForExistence(timeout: 4))
        batchBtn.tap()
        pause(0.5)

        // 全選 → 檢查批量編輯面板 → 取消 → 檢查批量刪除確認面板 → 取消 → 離開批量模式
        let selectAllBtn = app.buttons["全選"]
        if selectAllBtn.waitForExistence(timeout: 3) {
            selectAllBtn.tap()
            pause(0.45)
        }
        capture("05_dark_batch_selected")

        let batchEditBtn = app.buttons["批量編輯"]
        if batchEditBtn.waitForExistence(timeout: 3), batchEditBtn.isHittable {
            batchEditBtn.tap()
            pause(0.6)
            capture("06_dark_batch_edit_sheet")
            let navCancel = app.navigationBars.buttons["取消"].firstMatch
            if navCancel.waitForExistence(timeout: 3) {
                navCancel.tap()
                pause(0.5)
            }
        }

        let batchDeleteBtn = app.buttons["批量刪除"]
        if batchDeleteBtn.waitForExistence(timeout: 3), batchDeleteBtn.isHittable {
            batchDeleteBtn.tap()
            pause(0.6)
            capture("07_dark_batch_delete_sheet")
            // 批量刪除彈窗的取消鍵位於底部列（取最後一個「取消」按鈕）
            let cancelQuery = app.buttons.matching(NSPredicate(format: "label == '取消'"))
            if cancelQuery.count > 0 {
                cancelQuery.element(boundBy: cancelQuery.count - 1).tap()
            }
            pause(0.5)
        }

        let doneBatchBtn = app.buttons["完成"].firstMatch
        if doneBatchBtn.waitForExistence(timeout: 3) {
            doneBatchBtn.tap()
            pause(0.45)
        }

        // 點開第一本書進入詳情頁 → 測試 U3 點擊封面全螢幕放大 → 測試原生 UIPageViewController 左滑翻頁
        let firstBookText = app.staticTexts["上伊那牡丹，醉姿如百合 1"].firstMatch
        if firstBookText.waitForExistence(timeout: 4) {
            firstBookText.tap()
            pause(0.65)
            capture("08_dark_book_detail")

            let zoomCoverBtn = app.buttons["點一下封面可全螢幕高清放大"].firstMatch
            if zoomCoverBtn.waitForExistence(timeout: 3) {
                zoomCoverBtn.tap()
                pause(0.55)
                capture("08b_dark_cover_zoom")
                let closeZoom = app.buttons.matching(NSPredicate(format: "label == '關閉'")).allElementsBoundByIndex.reversed().first(where: { $0.isHittable })
                closeZoom?.tap()
                pause(0.45)
            }

            app.swipeLeft()
            pause(0.6)
            capture("09_dark_book_detail_paged")
            // 驗證大力由上往下滑快速退出書籍詳情頁（若模擬器手勢距離不足則備援點關閉）
            app.swipeDown(velocity: .fast)
            pause(0.55)
            let closeBtn = app.buttons["關閉"].firstMatch
            if closeBtn.exists && closeBtn.isHittable {
                closeBtn.tap()
                pause(0.45)
            }
        }

        // 開啟價格整理
        let priceBtn = app.buttons["價格整理"].firstMatch
        if priceBtn.waitForExistence(timeout: 4) {
            priceBtn.tap()
            pause(0.6)
            capture("10_dark_price_summary")
            let closeBtn = app.buttons["關閉"].firstMatch
            if closeBtn.exists { closeBtn.tap(); pause(0.45) }
        }

        // 切換至待買清單 → 勾選第一本移入書架 → 截圖復原提示條 → 點復原
        let toBuyTab = app.buttons["待買清單"].firstMatch
        XCTAssertTrue(toBuyTab.waitForExistence(timeout: 4))
        toBuyTab.tap()
        pause(0.6)
        capture("11_dark_tobuy")

        let checkCircle = app.buttons.matching(NSPredicate(format: "label CONTAINS '移入書架'")).firstMatch
        if checkCircle.waitForExistence(timeout: 3) {
            checkCircle.tap()
            pause(0.75)
            capture("12_dark_tobuy_undo_toast")
            let undoBtn = app.buttons["復原"].firstMatch
            if undoBtn.waitForExistence(timeout: 3) {
                undoBtn.tap()
                pause(0.5)
            }
        }

        // 切換至購買檢查 → 點擊右下角＋檢視毛玻璃小彈窗
        let checkTab = app.buttons["購買檢查"].firstMatch
        XCTAssertTrue(checkTab.waitForExistence(timeout: 4))
        checkTab.tap()
        pause(0.6)
        capture("13_dark_purchase_check")

        let addFab = app.buttons.matching(NSPredicate(format: "label CONTAINS '新增' OR label CONTAINS '加入'")).firstMatch
        if addFab.waitForExistence(timeout: 3) {
            addFab.tap()
            pause(0.5)
            capture("14_dark_add_popup")
            // 再點一次關閉小彈窗
            let closeFab = app.buttons["關閉新增選單"].firstMatch
            if closeFab.exists { closeFab.tap(); pause(0.4) }
        }

        // 開啟系統設定（v1.9.0 分層精簡主頁）→ 依序巡檢外觀8色×3底色、語言與字體、曬書架、備份還原
        let settingsBtn = app.buttons["系統設定"].firstMatch
        XCTAssertTrue(settingsBtn.waitForExistence(timeout: 4))
        settingsBtn.tap()
        pause(0.6)
        capture("15_dark_settings")

        let appearanceRow = app.buttons.matching(NSPredicate(format: "label CONTAINS '外觀與色彩搭配'")).firstMatch
        if appearanceRow.waitForExistence(timeout: 3) {
            appearanceRow.tap()
            pause(0.55)
            capture("15b_dark_appearance_colors")
            let backBtn = app.navigationBars.buttons.element(boundBy: 0)
            if backBtn.exists { backBtn.tap(); pause(0.45) }
        }

        let langFontRow = app.buttons.matching(NSPredicate(format: "label CONTAINS '語言與字體'")).firstMatch
        if langFontRow.waitForExistence(timeout: 3) {
            langFontRow.tap()
            pause(0.55)
            capture("15c_dark_language_font")
            let backBtn = app.navigationBars.buttons.element(boundBy: 0)
            if backBtn.exists { backBtn.tap(); pause(0.45) }
        }

        let showcaseBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS '曬書架分享圖'")).firstMatch
        if showcaseBtn.waitForExistence(timeout: 3) {
            showcaseBtn.tap()
            pause(1.0)
            capture("16_dark_showcase")
            let doneButtons = app.buttons.matching(NSPredicate(format: "label == '完成'")).allElementsBoundByIndex
            if let topDone = doneButtons.reversed().first(where: { $0.isHittable }) {
                topDone.tap()
            } else {
                app.swipeDown()
            }
            pause(0.55)
        }

        let backupBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS '完整備份與還原'")).firstMatch
        if backupBtn.waitForExistence(timeout: 3) {
            backupBtn.tap()
            pause(0.6)
            capture("17_dark_backup")
            let doneButtons = app.buttons.matching(NSPredicate(format: "label == '完成'")).allElementsBoundByIndex
            if let topDone = doneButtons.reversed().first(where: { $0.isHittable }) {
                topDone.tap()
            } else {
                app.swipeDown()
            }
            pause(0.45)
        }
    }

    // MARK: - 2. Light Mode + Lavender Accent Visual Audit

    func test02_LightModeVisualAuditAndAccentThemes() throws {
        let app = launchApp(arguments: [
            "--uitesting",
            "--uitesting-seed",
            "--uitesting-light",
            "--uitesting-accent=lavender"
        ])
        XCTAssertTrue(app.staticTexts["我的書架"].waitForExistence(timeout: 8))
        pause(0.8)
        capture("18_light_bookshelf_list")

        app.buttons["封面牆模式"].tap()
        pause(0.6)
        capture("19_light_cover_wall")

        app.buttons["待買清單"].firstMatch.tap()
        pause(0.6)
        capture("20_light_tobuy")

        app.buttons["系統設定"].firstMatch.tap()
        pause(0.6)
        capture("21_light_settings")
        app.buttons["完成"].firstMatch.tap()
        pause(0.45)

        app.buttons["書架"].firstMatch.tap()
        pause(0.45)
        app.buttons["價格整理"].firstMatch.tap()
        pause(0.6)
        capture("22_light_price_summary")
    }

    // MARK: - 3. Empty State & Manual Add End-to-End

    func test03_EmptyStateAndManualAddFlow() throws {
        let app = launchApp(arguments: ["--uitesting"])
        XCTAssertTrue(app.staticTexts["書架還是空的"].waitForExistence(timeout: 8))
        pause(0.6)
        capture("23_dark_empty_state")

        let manualAddBtn = app.buttons["手動添加"].firstMatch
        XCTAssertTrue(manualAddBtn.waitForExistence(timeout: 4))
        manualAddBtn.tap()
        pause(0.6)
        capture("24_dark_manual_add_form")
    }

    // MARK: - 4. Multi-Language (ZH-Hant / EN / JA / ZH-Hans) & Real Visible Custom Font Audit (v1.9.0)

    func test04_MultiLanguageAndCustomFontAudit() throws {
        // Traditional Chinese + Ming/Songti Serif (HiraMinProN-W3/W6) — 視覺驗證繁中真明朝切換效果
        let tcSongtiApp = launchApp(arguments: [
            "--uitesting",
            "--uitesting-seed",
            "--uitesting-lang=zh-Hant",
            "--uitesting-font=songtiTC",
            "--uitesting-accent=camellia"
        ])
        XCTAssertTrue(tcSongtiApp.staticTexts["我的書架"].waitForExistence(timeout: 8))
        pause(0.65)
        capture("24b_zh_hant_songti_shelf")

        // Traditional Chinese + Bundled Open Huninn Rounded (jf 粉圓體) — 視覺驗證 App 自帶粉圓體
        let tcRoundedApp = launchApp(arguments: [
            "--uitesting",
            "--uitesting-seed",
            "--uitesting-lang=zh-Hant",
            "--uitesting-font=roundedTC",
            "--uitesting-accent=slateBlue"
        ])
        XCTAssertTrue(tcRoundedApp.staticTexts["我的書架"].waitForExistence(timeout: 8))
        pause(0.65)
        capture("24c_zh_hant_rounded_shelf")

        // Traditional Chinese + Bundled LXGW WenKai TC (霞鶩文楷) + 出版年份排序驗證
        let tcKaitiApp = launchApp(arguments: [
            "--uitesting",
            "--uitesting-seed",
            "--uitesting-lang=zh-Hant",
            "--uitesting-font=kaitiTC",
            "--uitesting-accent=terracotta",
            "--uitesting-sort=publishedNewest"
        ])
        XCTAssertTrue(tcKaitiApp.staticTexts["我的書架"].waitForExistence(timeout: 8))
        pause(0.65)
        capture("24d_zh_hant_kaiti_year_sort")

        // English + New York Serif (Dark Rose)
        let enApp = launchApp(arguments: [
            "--uitesting",
            "--uitesting-seed",
            "--uitesting-lang=en",
            "--uitesting-font=newYork"
        ])
        XCTAssertTrue(enApp.staticTexts["My Shelf"].waitForExistence(timeout: 8))
        pause(0.6)
        capture("25_en_newyork_shelf")
        let enSettings = enApp.buttons["Settings"].firstMatch
        XCTAssertTrue(enSettings.waitForExistence(timeout: 4))
        enSettings.tap()
        pause(0.55)
        let enLangRow = enApp.buttons.matching(NSPredicate(format: "label CONTAINS 'Language'")).firstMatch
        if enLangRow.waitForExistence(timeout: 3) {
            enLangRow.tap()
            pause(0.5)
        }
        capture("26_en_newyork_settings")

        // Japanese + Hiragino Mincho (Light Sage)
        let jaApp = launchApp(arguments: [
            "--uitesting",
            "--uitesting-seed",
            "--uitesting-light",
            "--uitesting-accent=sage",
            "--uitesting-lang=ja",
            "--uitesting-font=hiraginoMincho"
        ])
        XCTAssertTrue(jaApp.staticTexts["マイ本棚"].waitForExistence(timeout: 8))
        pause(0.6)
        capture("27_ja_mincho_light_shelf")
        let jaSettings = jaApp.buttons["システム設定"].firstMatch
        XCTAssertTrue(jaSettings.waitForExistence(timeout: 4))
        jaSettings.tap()
        pause(0.55)
        let jaLangRow = jaApp.buttons.matching(NSPredicate(format: "label CONTAINS '言語'")).firstMatch
        if jaLangRow.waitForExistence(timeout: 3) {
            jaLangRow.tap()
            pause(0.5)
        }
        capture("28_ja_mincho_settings")

        // Simplified Chinese + Songti SC (Dark Terracotta)
        let scApp = launchApp(arguments: [
            "--uitesting",
            "--uitesting-seed",
            "--uitesting-lang=zh-Hans",
            "--uitesting-font=songtiSC",
            "--uitesting-accent=terracotta"
        ])
        XCTAssertTrue(scApp.staticTexts["我的书架"].waitForExistence(timeout: 8))
        pause(0.6)
        let scSettings = scApp.buttons["系统设置"].firstMatch
        XCTAssertTrue(scSettings.waitForExistence(timeout: 4))
        scSettings.tap()
        pause(0.55)
        let scLangRow = scApp.buttons.matching(NSPredicate(format: "label CONTAINS '语言'")).firstMatch
        if scLangRow.waitForExistence(timeout: 3) {
            scLangRow.tap()
            pause(0.5)
        }
        capture("29_zh_hans_songti_settings")
    }
}
