//
//  AppInfoTileView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальная информационная плитка с физическим 3D-объёмом Liquid Glass (macOS 26 / iOS 26): выпуклая стеклянная линза с верхним купольным бликом, внутренней фаской (inner bevel), двойной тенью объёма, наклонённой под 45° серой закрашенной булавкой для Pin и прямой контурной для Unpin (AC-1 .. AC-8 / SOLID / DRY / Zero Magic)
//

import SwiftUI

// MARK: - Адаптивный контейнер с авто-переносом тегов по строкам (SwiftUI Layout Protocol)
/// Нативный `Layout` для автоматического переноса текстовых тегов на новые строки (от 1 до бесконечности) с адаптивной высотой по контенту (`AC-8`).
struct AppFlowLayout: Layout {
    let horizontalSpacing: CGFloat
    let verticalSpacing: CGFloat

    init(horizontalSpacing: CGFloat, verticalSpacing: CGFloat) {
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let arrangement = computeArrangement(maxWidth: maxWidth, subviews: subviews)
        return arrangement.totalSize
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let arrangement = computeArrangement(maxWidth: bounds.width, subviews: subviews)
        for placement in arrangement.placements {
            let subview = subviews[placement.index]
            let origin = CGPoint(
                x: bounds.minX + placement.frame.minX,
                y: bounds.minY + placement.frame.minY
            )
            subview.place(
                at: origin,
                anchor: .topLeading,
                proposal: ProposedViewSize(placement.frame.size)
            )
        }
    }

    private struct ItemPlacement {
        let index: Int
        let frame: CGRect
    }

    private struct ArrangementResult {
        let placements: [ItemPlacement]
        let totalSize: CGSize
    }

    private func computeArrangement(maxWidth: CGFloat, subviews: Subviews) -> ArrangementResult {
        guard !subviews.isEmpty else {
            return ArrangementResult(placements: [], totalSize: .zero)
        }

        var placements: [ItemPlacement] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var currentRowHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0

        for (index, subview) in subviews.enumerated() {
            let idealSize = subview.sizeThatFits(.unspecified)
            let clampedWidth = maxWidth.isFinite ? min(idealSize.width, maxWidth) : idealSize.width
            let itemSize = CGSize(width: clampedWidth, height: idealSize.height)

            if currentX > 0 && (currentX + itemSize.width) > maxWidth {
                currentX = 0
                currentY += currentRowHeight + verticalSpacing
                currentRowHeight = 0
            }

            let frame = CGRect(origin: CGPoint(x: currentX, y: currentY), size: itemSize)
            placements.append(ItemPlacement(index: index, frame: frame))

            currentX += itemSize.width + horizontalSpacing
            currentRowHeight = max(currentRowHeight, itemSize.height)
            maxRowWidth = max(maxRowWidth, frame.maxX)
        }

        let totalHeight = currentY + currentRowHeight
        let finalWidth = maxWidth.isFinite ? maxWidth : maxRowWidth
        return ArrangementResult(
            placements: placements,
            totalSize: CGSize(width: finalWidth, height: totalHeight)
        )
    }
}

// MARK: - Универсальная информационная плитка (AppInfoTileView)
/// Универсальный Core-компонент информационной плитки (`Agents`, `Hooks`, `Skills`, `MCP`, `Models`, `Context`) с физическим объёмом **3D Liquid Glass**:
/// - выпуклая стеклянная линза с верхним купольным свечением (`top dome highlight`), внутренней световой фаской (`inner bevel crest`) и нижней теневой глубиной (`bottom depth shade`);
/// - каноническая семантика булавки: закреплённая (`isPinned == true`) — **закрашена серым и наклонена под углом `45°`** (`pin.fill`), незакреплённая (`isPinned == false`) — **ровная вертикальная `0°` и контурная** (`pin`);
/// - нативная векторная матрица точек захвата `2×3` (`Circle()`) без вложенных рамок.
struct AppInfoTileView<Item: InfoTilePresentable>: View {
    let item: Item
    let isSelected: Bool
    let isDragging: Bool
    let tileAccessibilityID: String?
    var onSelect: (() -> Void)? = nil
    var onTogglePin: (() -> Void)? = nil
    var onTopAccessoryTap: (() -> Void)? = nil
    var onBottomAccessoryTap: (() -> Void)? = nil

    @Environment(\.theme) private var theme
    @State private var isHovered = false
    @State private var isPinHovered = false
    @State private var isTopAccessoryHovered = false
    @State private var isBottomAccessoryHovered = false
    @State private var orbitRotationDegrees: Double = 0

    private var tileStringID: String {
        String(describing: item.id)
    }

    private var resolvedTileAccessibilityID: String {
        tileAccessibilityID ?? AppAccessibilityIDs.infoTile(id: tileStringID)
    }

    private var tileAccessibilityLabel: String {
        if let codeBadge = item.codeBadge, !codeBadge.isEmpty {
            return "\(codeBadge) \(item.title)"
        }
        return item.title
    }

    private var tileAccessibilityValue: String {
        item.codeBadge ?? item.title
    }

    var body: some View {
        let tileMetrics = theme.dimensions.tile
        let cornerRadius = tileMetrics.cornerRadius

        tileGridContent
            .background(convexLiquidGlassBody(cornerRadius: cornerRadius))
            .overlay(convexLiquidGlassBevelAndRim(cornerRadius: cornerRadius))
            .scaleEffect(isDragging ? AppAnimations.tileDragScale : AppAnimations.tileIdleScale)
            .opacity(isDragging ? AppAnimations.tileDraggedOpacity : AppAnimations.statusIconActiveOpacity)
            // 1. Плотная контактная тень непосредственно под стеклянной линзой
            .shadow(
                color: Color.black.opacity(AppAnimations.tileContactShadowOpacity),
                radius: tileMetrics.contactShadowRadius,
                x: 0,
                y: tileMetrics.contactShadowYOffset
            )
            // 2. Мягкая глубокая тень объёма (парение линзы над поверхностью колонки)
            .shadow(
                color: Color.black.opacity(
                    isDragging ? AppAnimations.tileDragShadowOpacity : AppAnimations.tileAmbientShadowOpacity
                ),
                radius: isDragging ? tileMetrics.dragShadowRadius : tileMetrics.ambientShadowRadius,
                x: 0,
                y: isDragging ? tileMetrics.dragShadowYOffset : tileMetrics.ambientShadowYOffset
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .onTapGesture {
                onSelect?()
            }
            .onHover { hovering in
                withAnimation(AppAnimations.hoverTransition) {
                    isHovered = hovering
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
            .accessibilityLabel(tileAccessibilityLabel)
            .accessibilityValue(tileAccessibilityValue)
            .accessibilityIdentifier(resolvedTileAccessibilityID)
    }

    private var tileGridContent: some View {
        let tileMetrics = theme.dimensions.tile
        return HStack(alignment: .center, spacing: 0) {
            leftControlRail
                .frame(width: tileMetrics.controlRailWidth)
                .frame(maxHeight: .infinity)

            softHairline(axis: .vertical, inset: tileMetrics.railHairlineVerticalInset)

            VStack(alignment: .leading, spacing: 0) {
                topPrimaryRow
                softHairline(axis: .horizontal, inset: tileMetrics.rowHairlineHorizontalInset)
                bottomTagsAndInfoRow
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - 1. Мягкие градиентные световые штрихи внутри линзы (без табличных стенок, 100% DRY)

    private func softHairline(axis: Axis, inset: CGFloat) -> some View {
        let hairlineColor = theme.colorScheme == .dark ? Color.white : Color.black
        let gradientColors = [
            hairlineColor.opacity(AppAnimations.tileSoftHairlineEdgeOpacity),
            hairlineColor.opacity(AppAnimations.tileSoftHairlineCenterOpacity),
            hairlineColor.opacity(AppAnimations.tileSoftHairlineEdgeOpacity)
        ]

        return Group {
            switch axis {
            case .vertical:
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: gradientColors,
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: theme.dimensions.dividerThickness)
                    .padding(.vertical, inset)

            case .horizontal:
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: gradientColors,
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: theme.dimensions.dividerThickness)
                    .padding(.horizontal, inset)
            }
        }
    }

    // MARK: - 2. Левая зона управления: каноническая булавка (45° серая закрашенная = Pin / 0° ровная пустая = Unpin) + точки 2×3

    private var leftControlRail: some View {
        let tileMetrics = theme.dimensions.tile

        return VStack(alignment: .center, spacing: tileMetrics.controlRailItemSpacing) {
            if item.pinMode.showsPinControl {
                pinControlView
            }

            gripDotsMatrixView
        }
        .padding(.vertical, tileMetrics.controlRailVerticalPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    /// Наклон булавки: закреплённая (`isPinned == true`) наклонена под углом `45°`, незакреплённая (`isPinned == false`) стоит ровно вертикально (`0°`).
    private var pinRotationAngle: Angle {
        .degrees(
            item.pinMode.isPinned
                ? AppAnimations.tilePinnedTiltDegrees
                : AppAnimations.tileUnpinnedTiltDegrees
        )
    }

    /// Цвет булавки: закреплённая — закрашенная благородным серым (`textSecondary`), незакреплённая — приглушённый серый контур (`textMuted`).
    private var pinIconColor: Color {
        if isPinHovered && item.pinMode.isInteractive {
            return theme.textSecondary.opacity(AppAnimations.tilePinHoverOpacity)
        }
        if item.pinMode.isLocked {
            return theme.textSecondary.opacity(AppAnimations.tilePinLockedGrayOpacity)
        }
        if item.pinMode.isPinned {
            return theme.textSecondary.opacity(AppAnimations.tilePinPinnedGrayOpacity)
        }
        return theme.textMuted.opacity(AppAnimations.tilePinUnpinnedOutlineOpacity)
    }

    private var pinTooltipText: String {
        switch item.pinMode {
        case .none:
            return ""
        case .pinnedLocked:
            return AppStrings.tilePinnedLockedTooltip
        case let .configurable(pinned):
            return pinned ? AppStrings.tileUnpinTooltip : AppStrings.tilePinTooltip
        }
    }

    private func pinSymbolImage(symbolName: String) -> some View {
        Image(systemName: symbolName)
            .font(theme.typography.tilePinIcon)
            .foregroundStyle(pinIconColor)
            .rotationEffect(pinRotationAngle)
    }

    @ViewBuilder
    private var pinControlView: some View {
        let symbolName = item.pinMode.isPinned ? AppSymbols.tilePinFilled : AppSymbols.tilePinOutline

        if item.pinMode.isInteractive {
            Button {
                onTogglePin?()
            } label: {
                pinSymbolImage(symbolName: symbolName)
                    .animation(AppAnimations.tileReorderSpring, value: item.pinMode.isPinned)
            }
            .buttonStyle(.plain)
            .help(pinTooltipText)
            .onHover { hovering in
                withAnimation(AppAnimations.hoverTransition) {
                    isPinHovered = hovering
                }
            }
            .accessibilityIdentifier(AppAccessibilityIDs.infoTilePin(id: tileStringID))
        } else {
            pinSymbolImage(symbolName: symbolName)
                .help(pinTooltipText)
                .accessibilityIdentifier(AppAccessibilityIDs.infoTilePin(id: tileStringID))
        }
    }

    /// Нативная векторная матрица точек захвата `2×3` (`⋮⋮`), которая всегда чётко отображается на любой версии macOS.
    private var gripDotsMatrixView: some View {
        let tileMetrics = theme.dimensions.tile
        let isLocked = item.pinMode.isLocked
        let dotOpacity = isLocked
            ? AppAnimations.tileGripIdleOpacity * AppAnimations.tilePinLockedGrayOpacity
            : (isHovered || isDragging ? AppAnimations.tileGripHoverOpacity : AppAnimations.tileGripIdleOpacity)

        return VStack(spacing: tileMetrics.gripDotSpacing) {
            ForEach(0..<tileMetrics.gripRows, id: \.self) { _ in
                HStack(spacing: tileMetrics.gripDotSpacing) {
                    ForEach(0..<tileMetrics.gripColumns, id: \.self) { _ in
                        Circle()
                            .fill(theme.textSecondary.opacity(dotOpacity))
                            .frame(width: tileMetrics.gripDotSize, height: tileMetrics.gripDotSize)
                    }
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.infoTileGrip(id: tileStringID))
        .accessibilityHidden(true)
    }

    // MARK: - 3. Верхний основной ряд ([Код] + Полное название с авто-тултипом при ellipsis + Правый верхний слот)

    private var topPrimaryRow: some View {
        let tileMetrics = theme.dimensions.tile
        let badgeColor: Color = {
            if isSelected || item.isActive {
                return theme.statusInfo
            }
            return isHovered ? theme.textPrimary : theme.textSecondary
        }()

        return HStack(alignment: .center, spacing: tileMetrics.topRowItemSpacing) {
            if let codeBadge = item.codeBadge, !codeBadge.isEmpty {
                Text(codeBadge)
                    .font(theme.typography.tileCodeBadge)
                    .foregroundStyle(badgeColor)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityIdentifier(AppAccessibilityIDs.infoTileCode(id: tileStringID))
            }

            AppTruncatedTextView(
                item.title,
                font: theme.typography.tileTitle,
                foregroundStyle: isSelected || isHovered
                    ? theme.textPrimary
                    : theme.textPrimary.opacity(AppAnimations.tileTitleIdleOpacity),
                truncationMode: .tail,
                accessibilityID: AppAccessibilityIDs.infoTileTitle(id: tileStringID),
                expandsToFullWidth: true
            )

            if item.topAccessory != .none {
                topRightAccessoryView
            }
        }
        .padding(.horizontal, tileMetrics.rowHorizontalPadding)
        .padding(.top, tileMetrics.topRowVerticalPadding)
        .padding(.bottom, tileMetrics.bottomRowVerticalPadding)
    }

    @ViewBuilder
    private var topRightAccessoryView: some View {
        let tileMetrics = theme.dimensions.tile

        switch item.topAccessory {
        case .none:
            EmptyView()

        case let .activityRing(activeCount, isSpinning):
            ZStack {
                Circle()
                    .stroke(
                        isSpinning
                            ? theme.statusInfo.opacity(AppAnimations.tileActivityTrackOpacity)
                            : theme.textMuted.opacity(AppAnimations.tileActivityIdleRingOpacity),
                        lineWidth: tileMetrics.activityRingStrokeWidth
                    )

                if isSpinning {
                    Circle()
                        .trim(
                            from: AppAnimations.tileActivityOrbitStartTrim,
                            to: AppAnimations.tileActivityOrbitEndTrim
                        )
                        .stroke(
                            theme.statusInfo,
                            style: StrokeStyle(
                                lineWidth: tileMetrics.activityRingStrokeWidth,
                                lineCap: .round
                            )
                        )
                        .rotationEffect(.degrees(orbitRotationDegrees))
                        .onAppear {
                            startOrbitIfNeeded(isSpinning: true)
                        }
                }

                if let activeCount {
                    Text(verbatim: String(max(0, activeCount)))
                        .font(theme.typography.tileActivityCounter)
                        .foregroundStyle(isSpinning ? theme.statusInfo : theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(AppAnimations.tileActivityCounterMinScaleFactor)
                } else {
                    Circle()
                        .fill(
                            isSpinning
                                ? theme.statusInfo
                                : theme.textMuted.opacity(AppAnimations.tileActivityIdleRingOpacity)
                        )
                        .frame(
                            width: tileMetrics.activityIdleDotSize,
                            height: tileMetrics.activityIdleDotSize
                        )
                }
            }
            .frame(width: tileMetrics.activityRingSize, height: tileMetrics.activityRingSize)
            .onChange(of: isSpinning) { _, newValue in
                startOrbitIfNeeded(isSpinning: newValue)
            }
            .accessibilityIdentifier(AppAccessibilityIDs.infoTileTopAccessory(id: tileStringID))

        case let .icon(systemName):
            accessoryIconButton(
                systemName: systemName,
                isHovered: $isTopAccessoryHovered,
                idleColor: theme.textSecondary,
                hoverColor: theme.textPrimary,
                tooltip: nil,
                accessibilityID: AppAccessibilityIDs.infoTileTopAccessory(id: tileStringID),
                action: onTopAccessoryTap
            )
        }
    }

    private func startOrbitIfNeeded(isSpinning: Bool) {
        if isSpinning {
            orbitRotationDegrees = 0
            withAnimation(AppAnimations.tileActivityOrbitAnimation) {
                orbitRotationDegrees = AppAnimations.tileActivityFullRotationDegrees
            }
        } else {
            withAnimation(AppAnimations.instantReset) {
                orbitRotationDegrees = 0
            }
        }
    }

    // MARK: - 4. Нижний ряд (Чисто текстовые теги с авто-переносом и индивидуальными тултипами + правая нижняя кнопка i)

    private var bottomTagsAndInfoRow: some View {
        let tileMetrics = theme.dimensions.tile

        return HStack(alignment: .center, spacing: tileMetrics.bottomRowItemSpacing) {
            AppFlowLayout(
                horizontalSpacing: tileMetrics.tagHorizontalSpacing,
                verticalSpacing: tileMetrics.tagVerticalSpacing
            ) {
                ForEach(Array(item.tags.enumerated()), id: \.element.id) { index, tag in
                    plainTextTagItemView(tag: tag, isLast: index == item.tags.count - 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(AppAccessibilityIDs.infoTileTagsRow(id: tileStringID))

            if item.bottomAccessory != .none {
                bottomRightAccessoryView
            }
        }
        .padding(.horizontal, tileMetrics.rowHorizontalPadding)
        .padding(.top, tileMetrics.bottomRowVerticalPadding)
        .padding(.bottom, tileMetrics.topRowVerticalPadding)
    }

    private func plainTextTagItemView(tag: InfoTileTagItem, isLast: Bool) -> some View {
        let tileMetrics = theme.dimensions.tile
        let tooltip = tag.tooltipText ?? ""

        return HStack(alignment: .firstTextBaseline, spacing: tileMetrics.tagHorizontalSpacing) {
            Text(tag.formattedText)
                .font(theme.typography.tileTag)
                .foregroundStyle(isSelected || isHovered ? theme.textSecondary : theme.textMuted)
                .lineLimit(1)
                .help(tooltip)
                .accessibilityIdentifier(
                    AppAccessibilityIDs.infoTileTagItem(tileID: tileStringID, tagID: tag.id)
                )

            if !isLast {
                Text(InfoTileSyntaxTokens.tagSeparator)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.textMuted.opacity(AppAnimations.tilePinLockedGrayOpacity))
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private var bottomRightAccessoryView: some View {
        switch item.bottomAccessory {
        case .none:
            EmptyView()

        case .info:
            accessoryIconButton(
                systemName: AppSymbols.tileInfo,
                isHovered: $isBottomAccessoryHovered,
                idleColor: theme.textMuted,
                hoverColor: theme.statusInfo,
                tooltip: AppStrings.tileInfoTooltip,
                accessibilityID: AppAccessibilityIDs.infoTileBottomAccessory(id: tileStringID),
                action: onBottomAccessoryTap
            )

        case let .icon(systemName):
            accessoryIconButton(
                systemName: systemName,
                isHovered: $isBottomAccessoryHovered,
                idleColor: theme.textMuted,
                hoverColor: theme.textPrimary,
                tooltip: nil,
                accessibilityID: AppAccessibilityIDs.infoTileBottomAccessory(id: tileStringID),
                action: onBottomAccessoryTap
            )
        }
    }

    /// Единый переиспользуемый компонент иконочной кнопки правого верхнего и правого нижнего слотов плитки (100% DRY).
    private func accessoryIconButton(
        systemName: String,
        isHovered: Binding<Bool>,
        idleColor: Color,
        hoverColor: Color,
        tooltip: String?,
        accessibilityID: String,
        action: (() -> Void)?
    ) -> some View {
        let tileMetrics = theme.dimensions.tile

        return Button {
            action?()
        } label: {
            Image(systemName: systemName)
                .font(theme.typography.tileAccessoryIcon)
                .foregroundStyle(isHovered.wrappedValue ? hoverColor : idleColor)
                .frame(width: tileMetrics.accessorySlotSize, height: tileMetrics.accessorySlotSize)
        }
        .buttonStyle(.plain)
        .help(tooltip ?? "")
        .onHover { hovering in
            withAnimation(AppAnimations.hoverTransition) {
                isHovered.wrappedValue = hovering
            }
        }
        .accessibilityIdentifier(accessibilityID)
    }

    // MARK: - 5. Выпуклый 3D-объём Liquid Glass (купольный свет сверху + стеклянная толща + внутренняя фаска)

    private func convexLiquidGlassBody(cornerRadius: CGFloat) -> some View {
        let tileMetrics = theme.dimensions.tile
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isDark = theme.colorScheme == .dark

        let baseFillOpacity: Double = {
            if isSelected {
                return AppAnimations.tileGlassSelectedFillOpacity
            }
            if isHovered {
                return AppAnimations.tileGlassHoverFillOpacity
            }
            return AppAnimations.tileGlassFillOpacity
        }()

        let topDomeOpacity: Double = {
            if isSelected {
                return AppAnimations.tileGlassSelectedTopDomeLightOpacity
            }
            if isHovered {
                return AppAnimations.tileGlassHoverTopDomeLightOpacity
            }
            return AppAnimations.tileGlassTopDomeLightOpacity
        }()

        return ZStack {
            // Слой 1: Нативное преломление стекла
            shape.fill(.ultraThinMaterial)

            // Слой 2: Тёплая графитовая / светлая подложка с прозрачностью, не забивающая блики
            shape.fill(theme.surfaceContent.opacity(baseFillOpacity))

            // Слой 3: При выборе — мягкий объёмный голубой рефлекс внутри линзы
            if isSelected {
                shape.fill(
                    RadialGradient(
                        colors: [
                            theme.statusInfo.opacity(AppAnimations.tileGlassTopDomeLightOpacity),
                            Color.clear
                        ],
                        center: .topLeading,
                        startRadius: tileMetrics.selectedGlowStartRadius,
                        endRadius: tileMetrics.selectedGlowEndRadius
                    )
                )
            }

            // Слой 4: Выпуклый вертикальный 3D-купол (сверху падает свет, снизу уходит в глубокую тень объёма)
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: Color.white.opacity(topDomeOpacity), location: 0.0),
                        .init(
                            color: Color.white.opacity(AppAnimations.tileGlassMidClearOpacity),
                            location: AppAnimations.tileGlassDomeMidStopLocation
                        ),
                        .init(
                            color: Color.black.opacity(
                                isDark ? AppAnimations.tileGlassBottomDepthShadeOpacity : AppAnimations.tileGlassMidClearOpacity
                            ),
                            location: 1.0
                        )
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }

    /// Двухслойная световая фаска (`Inner Bevel Crest` + `Outer Specular Rim`) для тактильного ощущения толщины стекла.
    private func convexLiquidGlassBevelAndRim(cornerRadius: CGFloat) -> some View {
        let tileMetrics = theme.dimensions.tile
        let outerShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let innerShape = RoundedRectangle(
            cornerRadius: max(0, cornerRadius - tileMetrics.innerBevelInset),
            style: .continuous
        )

        let topCrestOpacity = isSelected
            ? AppAnimations.tileGlassSelectedInnerTopCrestOpacity
            : (isHovered ? AppAnimations.tileGlassHoverInnerTopCrestOpacity : AppAnimations.tileGlassInnerTopCrestOpacity)

        let outerTopColor: Color = {
            if isDragging || isSelected {
                return theme.statusInfo.opacity(AppAnimations.tileGlassSelectedRimOpacity)
            }
            if isHovered {
                return Color.white.opacity(AppAnimations.tileGlassHoverOuterRimTopOpacity)
            }
            return Color.white.opacity(AppAnimations.tileGlassOuterRimTopOpacity)
        }()

        let outerMidColor: Color = {
            if isDragging || isSelected {
                return theme.statusInfo.opacity(AppAnimations.tileGlassOuterRimTopOpacity)
            }
            return Color.white.opacity(AppAnimations.tileGlassOuterRimMidOpacity)
        }()

        let outerBottomColor: Color = {
            if isDragging || isSelected {
                return theme.statusInfo.opacity(AppAnimations.tileGlassOuterRimMidOpacity)
            }
            return Color.black.opacity(AppAnimations.tileGlassOuterRimBottomOpacity)
        }()

        return ZStack {
            // Внутренний световой гребень по верхней кромке (создаёт 3D-фаску выпуклой кнопки)
            innerShape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(topCrestOpacity), location: 0.0),
                            .init(color: Color.clear, location: AppAnimations.tileGlassInnerBevelClearStopLocation),
                            .init(color: Color.black.opacity(AppAnimations.tileGlassOuterRimBottomOpacity), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: theme.dimensions.dividerThickness
                )
                .padding(tileMetrics.innerBevelInset)

            // Внешняя стеклянная грань
            outerShape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: outerTopColor, location: 0.0),
                            .init(color: outerMidColor, location: AppAnimations.tileGlassOuterRimMidStopLocation),
                            .init(color: outerBottomColor, location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: tileMetrics.rimBorderWidth
                )
        }
    }
}
