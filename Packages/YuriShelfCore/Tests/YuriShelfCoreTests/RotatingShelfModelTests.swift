import Testing
@testable import YuriShelfCore

@Suite("旋轉書架核心數學與設定測試")
struct RotatingShelfModelTests {
    @Test("展示本數上限裁切與全部展示行為")
    func displayLimitSlicing() {
        let items = Array(1...25)
        #expect(RotatingShelfLayoutMath.carouselItems(from: items, limit: .five).count == 5)
        #expect(RotatingShelfLayoutMath.carouselItems(from: items, limit: .ten).count == 10)
        #expect(RotatingShelfLayoutMath.carouselItems(from: items, limit: .fifteen).count == 15)
        #expect(RotatingShelfLayoutMath.carouselItems(from: items, limit: .twenty).count == 20)
        #expect(RotatingShelfLayoutMath.carouselItems(from: items, limit: .all).count == 25)
        #expect(RotatingShelfLayoutMath.carouselItems(from: [1, 2, 3], limit: .ten).count == 3)
    }

    @Test("重複填充開啟時，藏書少於圓環席位自動循環補滿且 slot ID 唯一")
    func repeatFillPopulatesFullRingWithUniqueSlotIDs() {
        let slots = RotatingShelfLayoutMath.visibleSlots(
            totalCount: 3,
            activeIndex: 0,
            maxRingSeats: 10,
            repeatFill: true
        )
        #expect(slots.count == 10)
        #expect(Set(slots.map(\.id)).count == 10)
        let active = slots.first(where: \.isActive)
        #expect(active?.bookIndex == 0)
        #expect(active?.displayNumber == "01")
        #expect(active?.archiveCode == "NO.001")

        // 墊底（第 3 本）再往右一格應無縫輪迴回第 1 本
        let atEnd = RotatingShelfLayoutMath.visibleSlots(
            totalCount: 3,
            activeIndex: 2,
            maxRingSeats: 10,
            repeatFill: true
        )
        let nextSlot = atEnd.first(where: { $0.slotOffset == 1 })
        #expect(nextSlot?.bookIndex == 0)
        #expect(RotatingShelfLayoutMath.nextIndex(from: 2, count: 3, repeatFill: true) == 0)
        #expect(RotatingShelfLayoutMath.previousIndex(from: 0, count: 3, repeatFill: true) == 2)
    }

    @Test("重複填充關閉時，絕不重複擺放且於首尾邊界停止")
    func nonRepeatFillRespectsBoundariesAndNoDuplicates() {
        // 3 本書於第 1 本（index 0）：只顯示 index 0, 1, 2，不往左循環
        let startSlots = RotatingShelfLayoutMath.visibleSlots(
            totalCount: 3,
            activeIndex: 0,
            maxRingSeats: 10,
            repeatFill: false
        )
        #expect(startSlots.map(\.bookIndex) == [0, 1, 2])
        #expect(!RotatingShelfLayoutMath.canStepPrevious(from: 0, count: 3, repeatFill: false))
        #expect(RotatingShelfLayoutMath.canStepNext(from: 0, count: 3, repeatFill: false))
        #expect(RotatingShelfLayoutMath.previousIndex(from: 0, count: 3, repeatFill: false) == 0)

        // 於墊底最後一本（index 2）：不往右輪迴回 0
        let endSlots = RotatingShelfLayoutMath.visibleSlots(
            totalCount: 3,
            activeIndex: 2,
            maxRingSeats: 10,
            repeatFill: false
        )
        #expect(endSlots.map(\.bookIndex) == [0, 1, 2])
        #expect(RotatingShelfLayoutMath.canStepPrevious(from: 2, count: 3, repeatFill: false))
        #expect(!RotatingShelfLayoutMath.canStepNext(from: 2, count: 3, repeatFill: false))
        #expect(RotatingShelfLayoutMath.nextIndex(from: 2, count: 3, repeatFill: false) == 2)
    }

    @Test("空書架、單本書與篩選縮減後的索引越界安全校正")
    func edgeCasesZeroOneAndClamping() {
        #expect(RotatingShelfLayoutMath.visibleSlots(totalCount: 0, activeIndex: 0, repeatFill: true).isEmpty)
        #expect(RotatingShelfLayoutMath.clampedIndex(99, count: 4) == 3)
        #expect(RotatingShelfLayoutMath.clampedIndex(-5, count: 4) == 0)
        #expect(RotatingShelfLayoutMath.clampedIndex(3, count: 0) == 0)

        // 僅 1 本書且關閉重複填充：只有 1 個焦點席位、左右按鈕皆禁用
        let singleNoRepeat = RotatingShelfLayoutMath.visibleSlots(totalCount: 1, activeIndex: 0, repeatFill: false)
        #expect(singleNoRepeat.count == 1)
        #expect(!RotatingShelfLayoutMath.canStepNext(from: 0, count: 1, repeatFill: false))
        #expect(!RotatingShelfLayoutMath.canStepPrevious(from: 0, count: 1, repeatFill: true))
    }

    @Test("系列分組代表書優先挑選有封面的集數")
    func seriesRepresentativeSelection() {
        let b1 = Book(title: "上伊那牡丹", series: "上伊那牡丹", volume: "1", kind: .manga, coverURL: nil)
        let b2 = Book(title: "上伊那牡丹", series: "上伊那牡丹", volume: "2", kind: .manga, coverURL: "https://example.com/2.jpg")
        let groups = VolumeSorter.groupBySeries([b1, b2])
        let reps = RotatingShelfLayoutMath.representativeBooks(from: groups)
        #expect(reps.count == 1)
        #expect(reps[0].id == b2.id)
    }
}
