import SceneKit
import SwiftUI
import UIKit
import YuriShelfCore

/// 方案 B：原生 SceneKit 真 3D 實體書盒旋轉書架。
/// - 每本書為真實 `SCNBox` 立體書盒：左側高解析直排繁中書脊、正面檔案館封面框（`NO.001`＋封面＋ISBN／集數）、頂部書頁倒角。
/// - 正中央焦點書自動向上浮起突出；水平拖曳手勢透過 `gestureRecognizerShouldBegin` 嚴格禮讓垂直 `ScrollView` 捲動。
/// - 支援重複填充（墊底無縫輪迴）與邊界停駐、非同步遠端封面回填、以及批量管理勾選狀態。
struct SceneKitRotatingShelfView: UIViewRepresentable {
    let books: [Book]
    @Binding var activeIndex: Int
    let repeatFill: Bool
    let container: AppGroupContainer
    let isBatchMode: Bool
    let selectedBookIDs: Set<UUID>
    let reduceMotion: Bool
    let onTapActiveBook: (Book) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView(frame: .zero)
        scnView.backgroundColor = .clear
        scnView.isOpaque = false
        scnView.antialiasingMode = .multisampling4X
        scnView.autoenablesDefaultLighting = false
        scnView.allowsCameraControl = false
        scnView.rendersContinuously = false
        scnView.preferredFramesPerSecond = 60

        let scene = SCNScene()
        scene.background.contents = UIColor.clear

        // 攝影機：微俯角長焦透視，呈現俐落的建築／檔案館立體感
        let cameraNode = SCNNode()
        let camera = SCNCamera()
        camera.fieldOfView = 36
        camera.zNear = 0.5
        camera.zFar = 40
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 1.32, 6.45)
        cameraNode.eulerAngles = SCNVector3(-0.16, 0, 0)
        scene.rootNode.addChildNode(cameraNode)

        // 三點柔和棚燈：維持封面原色鮮明，並替書脊與頂部倒角打出微光層次
        let ambientNode = SCNNode()
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = UIColor(red: 0.96, green: 0.94, blue: 0.92, alpha: 1)
        ambient.intensity = 780
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        let keyLightNode = SCNNode()
        let keyLight = SCNLight()
        keyLight.type = .directional
        keyLight.color = UIColor(red: 1.0, green: 0.97, blue: 0.94, alpha: 1)
        keyLight.intensity = 520
        keyLightNode.light = keyLight
        keyLightNode.eulerAngles = SCNVector3(-0.55, 0.45, 0)
        scene.rootNode.addChildNode(keyLightNode)

        let rimLightNode = SCNNode()
        let rimLight = SCNLight()
        rimLight.type = .directional
        rimLight.color = UIColor(red: 0.85, green: 0.65, blue: 0.72, alpha: 1) // 淡玫瑰粉輪廓光
        rimLight.intensity = 240
        rimLightNode.light = rimLight
        rimLightNode.eulerAngles = SCNVector3(-0.25, -1.1, 0)
        scene.rootNode.addChildNode(rimLightNode)

        let ringRoot = SCNNode()
        ringRoot.position = SCNVector3(0, -0.08, 0)
        scene.rootNode.addChildNode(ringRoot)

        scnView.scene = scene

        let coordinator = context.coordinator
        coordinator.scnView = scnView
        coordinator.ringRoot = ringRoot

        let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.delegate = coordinator
        scnView.addGestureRecognizer(pan)

        let tap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.handleTap(_:)))
        scnView.addGestureRecognizer(tap)

        coordinator.syncScene(animated: false)
        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        let coordinator = context.coordinator
        let previousActive = coordinator.parent.activeIndex
        let previousRepeat = coordinator.parent.repeatFill
        let previousBatch = coordinator.parent.isBatchMode
        let previousSelection = coordinator.parent.selectedBookIDs
        let previousBooks = coordinator.parent.books

        coordinator.parent = self

        let structuralChange = previousBooks != books || previousRepeat != repeatFill
        let visualStateChange = previousBatch != isBatchMode || previousSelection != selectedBookIDs
        let activeChanged = previousActive != activeIndex

        if structuralChange || visualStateChange {
            coordinator.syncScene(animated: false, transitionDelta: 0)
        } else if activeChanged && !coordinator.isDragging {
            let stepDelta = coordinator.consumePendingTransitionDelta()
                ?? coordinator.shortestStepDelta(from: previousActive, to: activeIndex, count: books.count, repeatFill: repeatFill)
            coordinator.syncScene(animated: !reduceMotion, transitionDelta: stepDelta)
        }
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: SceneKitRotatingShelfView
        weak var scnView: SCNView?
        weak var ringRoot: SCNNode?

        private let maxRingSeats = 10
        private var seatNodes: [Int: SCNNode] = [:]
        private var seatBookMap: [Int: Int] = [:] // slotOffset -> bookIndex
        private var loadedCoverURLs: Set<String> = []
        private var inflightCoverURLs: Set<String> = []
        private var dragStepOffset: Double = 0
        private var pendingTransitionDelta: Double?
        var isDragging = false

        func consumePendingTransitionDelta() -> Double? {
            let value = pendingTransitionDelta
            pendingTransitionDelta = nil
            return value
        }

        func shortestStepDelta(from oldIndex: Int, to newIndex: Int, count: Int, repeatFill: Bool) -> Double {
            guard count > 0 else { return 0 }
            var diff = newIndex - oldIndex
            if repeatFill {
                let half = count / 2
                if diff > half { diff -= count }
                else if diff < -half { diff += count }
            }
            return Double(max(-4, min(4, diff)))
        }

        private let selectionHaptic = UISelectionFeedbackGenerator()
        private let impactHaptic = UIImpactFeedbackGenerator(style: .light)

        // 3D 書盒共用幾何尺寸（高寬比近 2:3，帶真實書脊厚度與微倒角）
        private let boxWidth: CGFloat = 1.46
        private let boxHeight: CGFloat = 2.26
        private let boxThickness: CGFloat = 0.34
        private let boxChamfer: CGFloat = 0.022

        private let ringRadiusX: Double = 2.38
        private let ringRadiusZ: Double = 1.48
        private let slabYawAngle: Float = 0.54 // +31°：書脊朝前左、封面朝前右

        init(parent: SceneKitRotatingShelfView) {
            self.parent = parent
        }

        // 僅在水平滑動明顯大於垂直滑動時才攔截手勢，確保下方純列表垂直捲動極度順暢
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer,
                  let view = pan.view else {
                return true
            }
            let velocity = pan.velocity(in: view)
            return abs(velocity.x) > abs(velocity.y) * 1.15
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            false
        }

        @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard !parent.books.isEmpty, let view = gesture.view else { return }
            let count = parent.books.count
            let translationX = Double(gesture.translation(in: view).x)
            let velocityX = Double(gesture.velocity(in: view).x)
            let pointsPerStep: Double = 68.0

            switch gesture.state {
            case .began:
                isDragging = true
                selectionHaptic.prepare()
            case .changed:
                var rawSteps = -translationX / pointsPerStep
                // 關閉重複填充時，在首尾邊界施加柔和橡皮筋阻尼
                if !parent.repeatFill {
                    let safeActive = RotatingShelfLayoutMath.clampedIndex(parent.activeIndex, count: count)
                    if safeActive == 0 && rawSteps < 0 {
                        rawSteps *= 0.22
                    } else if safeActive == count - 1 && rawSteps > 0 {
                        rawSteps *= 0.22
                    }
                }
                dragStepOffset = max(-2.4, min(2.4, rawSteps))
                updateNodeTransforms(animated: false)
            case .ended, .cancelled, .failed:
                isDragging = false
                let projectedSteps = dragStepOffset + (-velocityX / 950.0)
                var delta = Int(projectedSteps.rounded())
                if delta == 0 && abs(projectedSteps) > 0.28 {
                    delta = projectedSteps > 0 ? 1 : -1
                }
                delta = max(-3, min(3, delta))

                let current = RotatingShelfLayoutMath.clampedIndex(parent.activeIndex, count: count)
                let next: Int
                if parent.repeatFill {
                    next = RotatingShelfLayoutMath.wrappedIndex(current + delta, count: count)
                } else {
                    next = RotatingShelfLayoutMath.clampedIndex(current + delta, count: count)
                }

                let remainingOffset = dragStepOffset - Double(delta)
                dragStepOffset = 0
                if next != current {
                    // 保留剩餘位移差，讓新焦點書沿手勢原方向平滑滑入正中央（絕不反向跳動）
                    pendingTransitionDelta = -remainingOffset
                    selectionHaptic.selectionChanged()
                    DispatchQueue.main.async {
                        self.parent.activeIndex = next
                    }
                } else {
                    updateNodeTransforms(animated: !parent.reduceMotion)
                }
            default:
                break
            }
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let scnView, !parent.books.isEmpty else { return }
            let location = gesture.location(in: scnView)
            let hits = scnView.hitTest(location, options: [
                SCNHitTestOption.searchMode: SCNHitTestSearchMode.closest.rawValue
            ])
            guard let hitNode = hits.first?.node,
                  let name = hitNode.name,
                  name.hasPrefix("seat_"),
                  let offset = Int(name.replacingOccurrences(of: "seat_", with: "")),
                  let tappedBookIndex = seatBookMap[offset],
                  tappedBookIndex < parent.books.count else {
                return
            }

            if offset == 0 {
                impactHaptic.impactOccurred()
                let book = parent.books[tappedBookIndex]
                DispatchQueue.main.async {
                    self.parent.onTapActiveBook(book)
                }
            } else {
                pendingTransitionDelta = Double(offset)
                selectionHaptic.selectionChanged()
                DispatchQueue.main.async {
                    self.parent.activeIndex = tappedBookIndex
                }
            }
        }

        func syncScene(animated: Bool, transitionDelta: Double = 0) {
            guard let ringRoot else { return }
            let books = parent.books
            let slots = RotatingShelfLayoutMath.visibleSlots(
                totalCount: books.count,
                activeIndex: parent.activeIndex,
                maxRingSeats: maxRingSeats,
                repeatFill: parent.repeatFill
            )

            let activeOffsets = Set(slots.map(\.slotOffset))
            for (offset, node) in seatNodes where !activeOffsets.contains(offset) {
                node.removeFromParentNode()
                seatNodes.removeValue(forKey: offset)
                seatBookMap.removeValue(forKey: offset)
            }

            for slot in slots {
                guard slot.bookIndex < books.count else { continue }
                let book = books[slot.bookIndex]
                seatBookMap[slot.slotOffset] = slot.bookIndex

                let node: SCNNode
                if let existing = seatNodes[slot.slotOffset] {
                    node = existing
                } else {
                    let geometry = SCNBox(
                        width: boxWidth,
                        height: boxHeight,
                        length: boxThickness,
                        chamferRadius: boxChamfer
                    )
                    node = SCNNode(geometry: geometry)
                    node.name = "seat_\(slot.slotOffset)"
                    ringRoot.addChildNode(node)
                    seatNodes[slot.slotOffset] = node
                }

                applyMaterials(to: node, book: book, slot: slot)
                prefetchRemoteCoverIfNeeded(for: book)
            }

            if animated && abs(transitionDelta) > 0.001 {
                // 先無動畫預置於切換前對應座標並立即 flush，再平滑滑入最終位置
                dragStepOffset = -transitionDelta
                updateNodeTransforms(animated: false)
                SCNTransaction.flush()
                dragStepOffset = 0
                updateNodeTransforms(animated: true)
            } else {
                updateNodeTransforms(animated: animated)
            }
        }

        private func updateNodeTransforms(animated: Bool) {
            let stepAngle = (2.0 * Double.pi) / Double(maxRingSeats)
            let duration = animated && !parent.reduceMotion ? 0.28 : 0.0

            SCNTransaction.begin()
            SCNTransaction.animationDuration = duration
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)

            for (offset, node) in seatNodes {
                let effectiveOffset = Double(offset) - dragStepOffset
                let angle = effectiveOffset * stepAngle
                let x = sin(angle) * ringRadiusX
                let z = cos(angle) * ringRadiusZ

                // 焦點書柔和浮起（cos(0) == 1 時最高，轉離中心即自然沉回圓環）
                let frontness = max(0.0, cos(angle))
                let focusLift = pow(frontness, 7.0) * 0.72
                let depthDrop = (1.0 - cos(angle)) * 0.12
                let y = focusLift - depthDrop

                node.position = SCNVector3(Float(x), Float(y), Float(z))
                node.eulerAngles = SCNVector3(0, slabYawAngle, 0)

                let scale = Float(0.86 + 0.16 * frontness)
                node.scale = SCNVector3(scale, scale, scale)

                // 背面較遠的書稍微壓暗以突顯前景焦點
                node.opacity = CGFloat(0.42 + 0.58 * ((cos(angle) + 1.0) * 0.5))
            }

            SCNTransaction.commit()
        }

        private func applyMaterials(to node: SCNNode, book: Book, slot: RotatingShelfSlot) {
            guard let box = node.geometry as? SCNBox else { return }
            let coverImage = resolveLocalOrCachedCover(for: book)
            let isSelected = parent.selectedBookIDs.contains(book.id)

            let frontImage = BookSlabTextureRenderer.renderCoverFace(
                book: book,
                archiveCode: slot.archiveCode,
                coverImage: coverImage,
                isActive: slot.isActive,
                isBatchMode: parent.isBatchMode,
                isSelected: isSelected
            )
            let spineImage = BookSlabTextureRenderer.renderSpineFace(
                book: book,
                displayNumber: slot.displayNumber,
                isActive: slot.isActive,
                isSelected: isSelected
            )

            let frontMat = SCNMaterial()
            frontMat.diffuse.contents = frontImage
            frontMat.roughness.contents = 0.72
            frontMat.lightingModel = .physicallyBased

            let spineMat = SCNMaterial()
            spineMat.diffuse.contents = spineImage
            spineMat.roughness.contents = 0.78
            spineMat.lightingModel = .physicallyBased

            let edgeMat = SCNMaterial()
            edgeMat.diffuse.contents = UIColor(red: 0.15, green: 0.13, blue: 0.12, alpha: 1)
            edgeMat.roughness.contents = 0.85
            edgeMat.lightingModel = .physicallyBased

            let topMat = SCNMaterial()
            topMat.diffuse.contents = UIColor(red: 0.21, green: 0.18, blue: 0.17, alpha: 1)
            topMat.roughness.contents = 0.75
            topMat.lightingModel = .physicallyBased

            // SCNBox 面序：[0] front(+Z), [1] right(+X), [2] back(-Z), [3] left(-X 書脊), [4] top(+Y), [5] bottom(-Y)
            box.materials = [frontMat, edgeMat, edgeMat, spineMat, topMat, edgeMat]
        }

        private func resolveLocalOrCachedCover(for book: Book) -> UIImage? {
            if let coverPath = book.coverPath, !coverPath.isEmpty {
                let key = "local:\(coverPath)"
                if let cached = CoverImageCache.shared.image(forKey: key) {
                    return cached
                }
                if let data = try? Data(contentsOf: parent.container.coverFileURL(named: coverPath)),
                   let img = UIImage(data: data) {
                    CoverImageCache.shared.setImage(img, forKey: key)
                    return img
                }
            }
            if let urlStr = book.coverURL, !urlStr.isEmpty {
                return CoverImageCache.shared.image(forKey: urlStr)
            }
            return nil
        }

        private func prefetchRemoteCoverIfNeeded(for book: Book) {
            guard book.coverPath == nil || book.coverPath?.isEmpty == true,
                  let urlStr = book.coverURL, !urlStr.isEmpty,
                  CoverImageCache.shared.image(forKey: urlStr) == nil,
                  !loadedCoverURLs.contains(urlStr),
                  !inflightCoverURLs.contains(urlStr),
                  let url = URL(string: urlStr) else {
                return
            }
            inflightCoverURLs.insert(urlStr)
            Task { [weak self] in
                let fetched = await CoverImageCache.shared.fetchImage(from: url)
                await MainActor.run {
                    guard let self else { return }
                    self.inflightCoverURLs.remove(urlStr)
                    if fetched != nil {
                        self.loadedCoverURLs.insert(urlStr)
                        self.syncScene(animated: false)
                    }
                }
            }
        }
    }
}

// MARK: - High-Resolution Archival Texture Renderer (Cover Face + Vertical CJK Spine)

private enum BookSlabTextureRenderer {
    private static let textureCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 90
        return c
    }()

    private static let bgDark = UIColor(red: 0.118, green: 0.106, blue: 0.098, alpha: 1) // #1E1B19
    private static let bgSpine = UIColor(red: 0.098, green: 0.088, blue: 0.082, alpha: 1)
    private static let bgCardInner = UIColor(red: 0.16, green: 0.145, blue: 0.135, alpha: 1)
    private static let borderDefault = UIColor(red: 0.25, green: 0.22, blue: 0.20, alpha: 1)
    private static let textCream = UIColor(red: 0.96, green: 0.94, blue: 0.91, alpha: 1) // #F5F0E8
    private static let textMuted = UIColor(red: 0.67, green: 0.63, blue: 0.60, alpha: 1) // #ABA199
    private static let accentRose = UIColor(red: 0.788, green: 0.549, blue: 0.608, alpha: 1) // #C98C9B

    static func renderCoverFace(
        book: Book,
        archiveCode: String,
        coverImage: UIImage?,
        isActive: Bool,
        isBatchMode: Bool,
        isSelected: Bool
    ) -> UIImage {
        let cacheKey = "cover|\(book.id.uuidString)|\(Int(book.updatedAt.timeIntervalSince1970))|\(archiveCode)|\(coverImage != nil ? 1 : 0)|\(isActive ? 1 : 0)|\(isBatchMode ? 1 : 0)|\(isSelected ? 1 : 0)" as NSString
        if let cached = textureCache.object(forKey: cacheKey) {
            return cached
        }
        let size = CGSize(width: 320, height: 496)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: size)

            bgDark.setFill()
            cg.fill(rect)

            // 頂部檔案編號（NO.001）
            let headerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 18, weight: .semibold),
                .foregroundColor: isActive ? textCream : textMuted
            ]
            NSString(string: archiveCode).draw(at: CGPoint(x: 20, y: 16), withAttributes: headerAttrs)

            // 右上類型小標（漫畫／小說）
            if book.kind.isKnown {
                let kindStr = NSString(string: book.kind.displayName)
                let kindAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 14, weight: .semibold),
                    .foregroundColor: accentRose
                ]
                let kSize = kindStr.size(withAttributes: kindAttrs)
                kindStr.draw(at: CGPoint(x: size.width - kSize.width - 20, y: 18), withAttributes: kindAttrs)
            }

            // 中央封面視窗
            let coverRect = CGRect(x: 20, y: 48, width: size.width - 40, height: 396)
            cg.saveGState()
            let clipPath = UIBezierPath(roundedRect: coverRect, cornerRadius: 8)
            clipPath.addClip()

            if let coverImage {
                drawAspectFill(image: coverImage, in: coverRect)
            } else {
                bgCardInner.setFill()
                cg.fill(coverRect)

                // 玫瑰粉裝飾橫條
                accentRose.withAlphaComponent(0.65).setFill()
                cg.fill(CGRect(x: coverRect.midX - 22, y: coverRect.midY - 64, width: 44, height: 4))

                let para = NSMutableParagraphStyle()
                para.alignment = .center
                para.lineBreakMode = .byTruncatingTail
                let titleAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 22, weight: .semibold),
                    .foregroundColor: textCream,
                    .paragraphStyle: para
                ]
                let titleRect = CGRect(x: coverRect.minX + 16, y: coverRect.midY - 46, width: coverRect.width - 32, height: 110)
                NSString(string: book.title).draw(in: titleRect, withAttributes: titleAttrs)

                if !book.volume.isEmpty {
                    let volAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.monospacedSystemFont(ofSize: 18, weight: .bold),
                        .foregroundColor: accentRose,
                        .paragraphStyle: para
                    ]
                    NSString(string: book.volume).draw(
                        in: CGRect(x: coverRect.minX + 16, y: coverRect.midY + 72, width: coverRect.width - 32, height: 30),
                        withAttributes: volAttrs
                    )
                }
            }
            cg.restoreGState()

            // 封面細框線
            borderDefault.withAlphaComponent(0.8).setStroke()
            let innerStroke = UIBezierPath(roundedRect: coverRect, cornerRadius: 8)
            innerStroke.lineWidth = 1.5
            innerStroke.stroke()

            // 批量管理勾選圓圈（左上角）
            if isBatchMode {
                let badgeRect = CGRect(x: coverRect.minX + 12, y: coverRect.minY + 12, width: 34, height: 34)
                let circle = UIBezierPath(ovalIn: badgeRect)
                if isSelected {
                    accentRose.setFill()
                    circle.fill()
                    let check = NSString(string: "✓")
                    let checkAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 20, weight: .bold),
                        .foregroundColor: UIColor.white
                    ]
                    let cs = check.size(withAttributes: checkAttrs)
                    check.draw(
                        at: CGPoint(x: badgeRect.midX - cs.width / 2, y: badgeRect.midY - cs.height / 2),
                        withAttributes: checkAttrs
                    )
                } else {
                    UIColor.black.withAlphaComponent(0.55).setFill()
                    circle.fill()
                    textCream.setStroke()
                    circle.lineWidth = 2.5
                    circle.stroke()
                }
            }

            // 底部檔案編碼（ISBN 或 VOL）
            let footerText: String = {
                if !book.isbn.isEmpty { return "ISBN \(book.isbn)" }
                if !book.volume.isEmpty { return "VOL. \(book.volume)" }
                return "YURI ARCHIVE"
            }()
            let footerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 15, weight: .medium),
                .foregroundColor: textMuted
            ]
            NSString(string: footerText).draw(at: CGPoint(x: 20, y: 458), withAttributes: footerAttrs)

            // 外框線（焦點或已勾選時顯示低飽和玫瑰粉高光）
            let frameColor = (isSelected || isActive) ? accentRose : borderDefault
            frameColor.setStroke()
            let outer = UIBezierPath(rect: rect.insetBy(dx: 2, dy: 2))
            outer.lineWidth = (isSelected || isActive) ? 4 : 2
            outer.stroke()
        }
        textureCache.setObject(rendered, forKey: cacheKey)
        return rendered
    }

    static func renderSpineFace(
        book: Book,
        displayNumber: String,
        isActive: Bool,
        isSelected: Bool
    ) -> UIImage {
        let cacheKey = "spine|\(book.id.uuidString)|\(Int(book.updatedAt.timeIntervalSince1970))|\(displayNumber)|\(isActive ? 1 : 0)|\(isSelected ? 1 : 0)" as NSString
        if let cached = textureCache.object(forKey: cacheKey) {
            return cached
        }
        let size = CGSize(width: 84, height: 496)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: size)

            bgSpine.setFill()
            cg.fill(rect)

            // 頂部序號（01, 02...）
            let numStr = NSString(string: displayNumber)
            let numAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 20, weight: .semibold),
                .foregroundColor: isActive ? accentRose : textMuted
            ]
            let ns = numStr.size(withAttributes: numAttrs)
            numStr.draw(at: CGPoint(x: (size.width - ns.width) / 2, y: 20), withAttributes: numAttrs)

            // 直排繁中書名（逐字直列，清晰俐落）
            let titleSource = book.displayTitleWithVolume
            let maxChars = 13
            var chars = Array(titleSource)
            if chars.count > maxChars {
                chars = Array(chars.prefix(maxChars - 1)) + ["⋮"]
            }

            let charFont = UIFont.systemFont(ofSize: 21, weight: .semibold)
            let charAttrs: [NSAttributedString.Key: Any] = [
                .font: charFont,
                .foregroundColor: isActive ? textCream : textCream.withAlphaComponent(0.84)
            ]
            let stepY: CGFloat = 27.5
            let totalH = CGFloat(chars.count) * stepY
            let startY = max(72, (size.height - 64 - totalH) / 2 + 40)

            for (idx, ch) in chars.enumerated() {
                let s = NSString(string: String(ch))
                let sSize = s.size(withAttributes: charAttrs)
                let drawX = (size.width - sSize.width) / 2
                let drawY = startY + CGFloat(idx) * stepY
                s.draw(at: CGPoint(x: drawX, y: drawY), withAttributes: charAttrs)
            }

            // 底部極簡圓環印記（致敬檔案館書脊視覺）
            let dotRect = CGRect(x: size.width / 2 - 7, y: size.height - 34, width: 14, height: 14)
            let dotPath = UIBezierPath(ovalIn: dotRect)
            if isSelected {
                accentRose.setFill()
                dotPath.fill()
            } else {
                (isActive ? accentRose : textMuted.withAlphaComponent(0.6)).setStroke()
                dotPath.lineWidth = 2
                dotPath.stroke()
            }

            // 書脊外框
            let strokeColor = (isSelected || isActive) ? accentRose : borderDefault
            strokeColor.setStroke()
            let outer = UIBezierPath(rect: rect.insetBy(dx: 1.5, dy: 1.5))
            outer.lineWidth = (isSelected || isActive) ? 3.5 : 1.5
            outer.stroke()
        }
        textureCache.setObject(rendered, forKey: cacheKey)
        return rendered
    }

    private static func drawAspectFill(image: UIImage, in rect: CGRect) {
        let imgSize = image.size
        guard imgSize.width > 0, imgSize.height > 0 else { return }
        let scale = max(rect.width / imgSize.width, rect.height / imgSize.height)
        let drawW = imgSize.width * scale
        let drawH = imgSize.height * scale
        let drawRect = CGRect(
            x: rect.midX - drawW / 2,
            y: rect.midY - drawH / 2,
            width: drawW,
            height: drawH
        )
        image.draw(in: drawRect)
    }
}
