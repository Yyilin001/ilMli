import Foundation

/// Platform-neutral classification of structural changes between two timeline row snapshots.
/// Both UIKit (`UICollectionView`) and AppKit (`NSTableView`) execute the exact same 5 cases.
enum ChatTimelineStructuralUpdate: Equatable {
    /// Row IDs did not change; cell updates are handled in-place by `@Observable` row nodes.
    case contentOnly
    /// First non-empty population or explicit jump-to-latest; snap directly to bottom.
    case snapToBottom
    /// Pure tail append of one or more newer messages (`oldCount..<newCount`).
    case appendBottom(oldCount: Int, newCount: Int)
    /// Sliding-window tail update: `removedHeadCount` oldest rows were evicted from the head
    /// while `insertedTailCount` (`>= 0`) newer rows were appended to the tail.
    /// Includes both sliding-window incoming appends (`insertedTailCount > 0`) and
    /// pending-to-committed handoffs that evict the oldest row without appending (`insertedTailCount == 0`).
    /// Allows incremental batch updates instead of `reloadData()`, preserving measured cell heights.
    case slideAppendBottom(removedHeadCount: Int, insertedTailCount: Int)
    /// Pure head prepend of older history (`0..<(newCount - oldCount)`).
    case prependTop(oldCount: Int, newCount: Int)
    /// Sliding-window head prepend: `insertedHeadCount` older rows were prepended to the head
    /// while `removedTailCount` newest rows were trimmed from the tail (e.g. > 800 retained cap).
    case slidePrependTop(insertedHeadCount: Int, removedTailCount: Int)
    /// Arbitrary structural mutation, deletion, or jump; preserve the first retained visible anchor row.
    case reanchor

    static func classify(
        previous: [String],
        next: [String],
        hasCompletedInitialScroll: Bool,
        isHistoricalMode: Bool
    ) -> ChatTimelineStructuralUpdate {
        if previous == next {
            return .contentOnly
        }
        if !hasCompletedInitialScroll || previous.isEmpty {
            return isHistoricalMode ? .reanchor : .snapToBottom
        }
        let oldCount = previous.count
        let newCount = next.count
        if newCount > oldCount,
           previous.first == next.first,
           previous.last == next[oldCount - 1]
        {
            return .appendBottom(oldCount: oldCount, newCount: newCount)
        }
        if newCount > oldCount,
           previous.last == next.last,
           previous.first == next[newCount - oldCount]
        {
            return .prependTop(oldCount: oldCount, newCount: newCount)
        }
        if let firstNext = next.first,
           let removedHeadCount = previous.firstIndex(of: firstNext),
           removedHeadCount > 0
        {
            let retainedCount = oldCount - removedHeadCount
            let insertedTailCount = newCount - retainedCount
            if retainedCount > 0,
               insertedTailCount >= 0,
               previous[removedHeadCount...] == next[0..<retainedCount]
            {
                return .slideAppendBottom(
                    removedHeadCount: removedHeadCount,
                    insertedTailCount: insertedTailCount
                )
            }
        }
        if let firstPrevious = previous.first,
           let insertedHeadCount = next.firstIndex(of: firstPrevious),
           insertedHeadCount > 0
        {
            let retainedCount = newCount - insertedHeadCount
            let removedTailCount = oldCount - retainedCount
            if retainedCount > 0,
               removedTailCount > 0,
               previous[0..<retainedCount] == next[insertedHeadCount...]
            {
                return .slidePrependTop(
                    insertedHeadCount: insertedHeadCount,
                    removedTailCount: removedTailCount
                )
            }
        }
        return .reanchor
    }
}
