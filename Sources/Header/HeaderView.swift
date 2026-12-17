internal import HeaderCore
public import UIKit

@MainActor
protocol HeaderViewDelegate: AnyObject {
    func headerViewDidChangeLayoutHeight(_ headerView: HeaderView)
    func headerView(_ headerView: HeaderView, didRemoveSubview subview: UIView)
}

/// A vertically stacked header view with optional banner, content, and pinned palette slots.
public final class HeaderView: UIView {
    private let stackView = ObservedStackView()
    private var _bannerView: UIView = EmptyView()
    private var _contentView: UIView = EmptyView()
    private var _paletteView: UIView = EmptyView()
    private var cachedMetrics: LayoutMetrics?
    private var lastReportedMetrics: LayoutMetrics?

    weak var delegate: (any HeaderViewDelegate)?
    // Defer metric recomputation while stretched so pull-to-stretch bounds never pollute resting height.
    private var needsMetricsUpdateAfterStretch = false
    // Tracks whether the most recent layout pass occurred while stretched so `bannerFittingHeight` ignores stretched bounds.
    private var wasStretchedInLastLayout = false
    var isStretched: Bool = false {
        didSet {
            if oldValue, !isStretched {
                wasStretchedInLastLayout = true
            }
            if oldValue, !isStretched, needsMetricsUpdateAfterStretch {
                needsMetricsUpdateAfterStretch = false
                invalidateLayoutMetrics()
            }
        }
    }

    /// The top stretchable banner view, or `nil` when empty.
    public var bannerView: UIView? {
        get { _bannerView is EmptyView ? nil : _bannerView }
        set {
            if newValue == nil, _bannerView is EmptyView { return }
            setBannerView(newValue ?? EmptyView())
        }
    }
    
    /// The middle header content view, or `nil` when empty.
    public var contentView: UIView? {
        get { _contentView is EmptyView ? nil : _contentView }
        set {
            if newValue == nil, _contentView is EmptyView { return }
            setContentView(newValue ?? EmptyView())
        }
    }

    /// The pinned bottom palette view (such as a tab bar or action row), or `nil` when empty.
    public var paletteView: UIView? {
        get { _paletteView is EmptyView ? nil : _paletteView }
        set {
            if newValue == nil, _paletteView is EmptyView { return }
            setPaletteView(newValue ?? EmptyView())
        }
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        if isStretched {
            wasStretchedInLastLayout = true
            needsMetricsUpdateAfterStretch = true
            return
        }
        notifyLayoutHeightChangeIfNeeded()
        wasStretchedInLastLayout = false
    }

    private func notifyLayoutHeightChangeIfNeeded() {
        let width = bounds.width
        guard width.isFinite, width > 0 else { return }
        let currentMetrics = layoutMetrics(for: width, forceRecalculate: true)
        if let lastMetrics = lastReportedMetrics,
           lastMetrics.isApproximatelyEqual(to: currentMetrics) {
            return
        }
        lastReportedMetrics = currentMetrics
        delegate?.headerViewDidChangeLayoutHeight(self)
    }

    func invalidateLayoutMetrics() {
        cachedMetrics = nil
        setNeedsLayout()
    }

    func headerViewHeight(for width: CGFloat) -> CGFloat {
        CGFloat(layoutMetrics(for: width).totalHeight)
    }

    func contentViewTopOffset(for width: CGFloat) -> CGFloat {
        CGFloat(layoutMetrics(for: width).bannerHeight)
    }

    func paletteHeight(for width: CGFloat) -> CGFloat {
        CGFloat(layoutMetrics(for: width).paletteHeight)
    }

    private func layoutMetrics(for width: CGFloat, forceRecalculate: Bool = false) -> LayoutMetrics {
        guard width.isFinite, width > 0 else {
            return LayoutMetrics(width: 0, bannerHeight: 0, contentHeight: 0, paletteHeight: 0)
        }
        if !forceRecalculate,
           let cachedMetrics,
           abs(cachedMetrics.width - Double(width)) <= 0.5 {
            return cachedMetrics
        }
        let metrics = LayoutMetrics(
            width: Double(width),
            bannerHeight: Double(bannerFittingHeight(for: width)),
            contentHeight: Double(fittingHeight(of: _contentView, for: width, prefersIntrinsicFloor: false)),
            paletteHeight: Double(fittingHeight(of: _paletteView, for: width, prefersIntrinsicFloor: true))
        )
        cachedMetrics = metrics
        return metrics
    }

    private func bannerFittingHeight(for width: CGFloat) -> CGFloat {
        let measured = fittingHeight(of: _bannerView, for: width, prefersIntrinsicFloor: false)
        // SwiftUI hosting views using safeAreaPadding + backgroundExtensionEffect can report
        // a compressed height that omits top safeAreaPadding when measured with height = 0,
        // while Auto Layout lays them out at their true unstretched height.
        // Restrict this fallback to hosted views (`delegate != nil`) that were not stretched.
        if delegate != nil,
           !isStretched,
           !wasStretchedInLastLayout,
           abs(_bannerView.bounds.width - width) <= 0.5,
           _bannerView.bounds.height.isFinite,
           _bannerView.bounds.height > 0 {
            return max(measured, _bannerView.bounds.height)
        }
        return measured
    }

    private func fittingHeight(of view: UIView, for width: CGFloat, prefersIntrinsicFloor: Bool) -> CGFloat {
        guard width.isFinite, width > 0 else { return 0 }

        // A finite compressed height prevents SwiftUI hosting views from
        // receiving CGFloat.greatestFiniteMagnitude as a layout proposal.
        let targetSize = CGSize(
            width: width,
            height: UIView.layoutFittingCompressedSize.height
        )
        let fitting = view.systemLayoutSizeFitting(
            targetSize,
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
        let validFitting = fitting.isFinite ? max(0, fitting) : 0
        let intrinsic = view.intrinsicContentSize.height
        let validIntrinsic = (intrinsic != UIView.noIntrinsicMetric && intrinsic.isFinite) ? max(0, intrinsic) : 0
        if prefersIntrinsicFloor {
            return max(validFitting, validIntrinsic)
        }
        return validFitting > 0 ? validFitting : validIntrinsic
    }

    private func setup() {
        backgroundColor = .systemBackground
        
        stackView.spacing = 0
        stackView.axis = .vertical
        stackView.alignment = .fill
        stackView.distribution = .fill
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.onLayoutSubviews = { [weak self] in
            guard let self else { return }
            if self.isStretched {
                self.wasStretchedInLastLayout = true
                self.needsMetricsUpdateAfterStretch = true
                return
            }
            self.notifyLayoutHeightChangeIfNeeded()
        }

        stackView.addArrangedSubview(_bannerView)
        stackView.addArrangedSubview(_contentView)
        stackView.addArrangedSubview(_paletteView)
        _contentView.setContentHuggingPriority(.defaultHigh, for: .vertical)
        _paletteView.setContentHuggingPriority(.defaultHigh, for: .vertical)

        addSubview(stackView)
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            bottomAnchor.constraint(equalTo: stackView.bottomAnchor),
        ])
    }

    private func setBannerView(_ newView: UIView) {
        guard newView !== _bannerView || newView.superview !== stackView else { return }

        let oldView = _bannerView
        stackView.replaceArrangedSubview(oldView, with: newView, after: oldView, fallbackIndex: 0)
        _bannerView = newView
        cachedMetrics = nil

        newView.setContentHuggingPriority(.defaultLow, for: .vertical)
        newView.setContentCompressionResistancePriority(.required, for: .vertical)
        newView.insetsLayoutMarginsFromSafeArea = false
        delegate?.headerView(self, didRemoveSubview: oldView)
        setNeedsLayout()
    }

    private func setContentView(_ newView: UIView) {
        guard newView !== _contentView || newView.superview !== stackView else { return }

        let oldView = _contentView
        stackView.replaceArrangedSubview(oldView, with: newView, after: _bannerView, fallbackIndex: 1)
        _contentView = newView
        cachedMetrics = nil

        newView.setContentHuggingPriority(.defaultHigh, for: .vertical)
        newView.insetsLayoutMarginsFromSafeArea = false
        delegate?.headerView(self, didRemoveSubview: oldView)
        setNeedsLayout()
    }
    
    private func setPaletteView(_ newView: UIView) {
        guard newView !== _paletteView || newView.superview !== stackView else { return }

        let oldView = _paletteView
        stackView.replaceArrangedSubview(oldView, with: newView, after: _contentView, fallbackIndex: 2)
        _paletteView = newView
        cachedMetrics = nil

        newView.setContentHuggingPriority(.defaultHigh, for: .vertical)
        newView.insetsLayoutMarginsFromSafeArea = false
        delegate?.headerView(self, didRemoveSubview: oldView)
        setNeedsLayout()
    }
    
    /// Extends hit-testing to UIKit subviews extending outside an unclipped `contentView` (`clipsToBounds == false`).
    public var extendsContentViewHitArea: Bool = false

    public override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard extendsContentViewHitArea else {
            return super.hitTest(point, with: event)
        }
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01 else {
            return nil
        }
        if clipsToBounds && !self.point(inside: point, with: event) {
            return nil
        }

        if _paletteView.isUserInteractionEnabled,
           !_paletteView.isHidden,
           _paletteView.alpha > 0.01 {
            let pointInPalette = convert(point, to: _paletteView)
            if let hitView = _paletteView.hitTest(pointInPalette, with: event) {
                return hitView
            }
        }
        
        guard _contentView.isUserInteractionEnabled,
              !_contentView.isHidden,
              !_contentView.clipsToBounds,
              _contentView.alpha > 0.01 else {
            return super.hitTest(point, with: event)
        }
        let pointInContent = convert(point, to: _contentView)
        if let hitView = descendantHitView(in: _contentView, at: pointInContent, with: event) {
            return hitView
        }
        return super.hitTest(point, with: event)
    }
    
    private func descendantHitView(in view: UIView, at pointInView: CGPoint, with event: UIEvent?) -> UIView? {
        for subview in view.subviews.reversed() {
            guard subview.isUserInteractionEnabled,
                  !subview.isHidden,
                  subview.alpha > 0.01 else { continue }

            let pointInSubview = view.convert(pointInView, to: subview)
            if let hitView = subview.hitTest(pointInSubview, with: event) {
                return hitView
            }
            if !subview.clipsToBounds,
               let hitView = descendantHitView(in: subview, at: pointInSubview, with: event) {
                return hitView
            }
        }
        return nil
    }
}

private extension UIStackView {
    func replaceArrangedSubview(_ oldView: UIView, with newView: UIView, after precedingView: UIView, fallbackIndex: Int) {
        removeArrangedSubviewIfNeeded(oldView)
        if newView.superview != nil {
            newView.removeFromSuperview()
        }
        let insertIndex = arrangedSubviewIndex(after: precedingView, fallbackIndex: fallbackIndex)
        insertArrangedSubview(newView, at: insertIndex)
    }

    func removeArrangedSubviewIfNeeded(_ view: UIView) {
        if arrangedSubviews.contains(view) {
            removeArrangedSubview(view)
        }
        view.removeFromSuperview()
    }

    func arrangedSubviewIndex(after view: UIView, fallbackIndex: Int) -> Int {
        guard let index = arrangedSubviews.firstIndex(of: view) else {
            return min(fallbackIndex, arrangedSubviews.count)
        }
        return min(index + 1, arrangedSubviews.count)
    }
}

private final class ObservedStackView: UIStackView {
    var onLayoutSubviews: (() -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayoutSubviews?()
    }
}

private final class EmptyView: UIView {
    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: 0)
    }
}
