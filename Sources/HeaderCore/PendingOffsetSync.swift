public enum PendingOffsetSync: Equatable, Hashable, Sendable {
    case matchCurrent(offsetY: Double)
    case clamp(minimumOffsetY: Double)

    public init(currentOffsetY: Double, minimumHeaderHeight: Double, safeAreaTop: Double) {
        let minimumOffsetY = -(minimumHeaderHeight + safeAreaTop)
        if currentOffsetY < minimumOffsetY {
            self = .matchCurrent(offsetY: currentOffsetY)
        } else {
            self = .clamp(minimumOffsetY: minimumOffsetY)
        }
    }

    public func targetOffsetY(forPendingOffsetY pendingOffsetY: Double) -> Double? {
        switch self {
        case .matchCurrent(let offsetY):
            return offsetY
        case .clamp(let minimumOffsetY):
            return pendingOffsetY < minimumOffsetY ? minimumOffsetY : nil
        }
    }
}
