import Foundation

enum WindowMatcher {
    struct MatchResult {
        let cg: CGWindowInfo?
        let ax: AXWindowInfo?
        let confidence: WindowMatchConfidence
    }

    static func merge(
        cgWindows: [CGWindowInfo],
        axWindows: [AXWindowInfo]
    ) -> [MatchResult] {
        var remainingAX = axWindows
        var results: [MatchResult] = []

        for cg in cgWindows {
            if let idx = remainingAX.firstIndex(where: { exactMatch(cg: cg, ax: $0) }) {
                let ax = remainingAX.remove(at: idx)
                results.append(MatchResult(cg: cg, ax: ax, confidence: .exact))
                continue
            }
            if let idx = remainingAX.firstIndex(where: { highMatch(cg: cg, ax: $0) }) {
                let ax = remainingAX.remove(at: idx)
                results.append(MatchResult(cg: cg, ax: ax, confidence: .high))
                continue
            }
            if let idx = bestMediumMatch(cg: cg, in: remainingAX) {
                let ax = remainingAX.remove(at: idx)
                results.append(MatchResult(cg: cg, ax: ax, confidence: .medium))
                continue
            }
            results.append(MatchResult(cg: cg, ax: nil, confidence: .low))
        }

        // 仅 AX 有的窗口（例如最小化后 CG 信息不全）
        for ax in remainingAX {
            results.append(MatchResult(cg: nil, ax: ax, confidence: .medium))
        }

        return results
    }

    private static func exactMatch(cg: CGWindowInfo, ax: AXWindowInfo) -> Bool {
        cg.ownerPID == ax.processID
            && !cg.title.isEmpty
            && cg.title == ax.title
            && framesApproximatelyEqual(cg.bounds, ax.frame, tolerance: 2)
    }

    private static func highMatch(cg: CGWindowInfo, ax: AXWindowInfo) -> Bool {
        guard cg.ownerPID == ax.processID else { return false }
        let titleOK = (!cg.title.isEmpty && SearchScorer.normalize(cg.title) == SearchScorer.normalize(ax.title))
            || (cg.title.isEmpty && ax.title.isEmpty)
        return titleOK || framesApproximatelyEqual(cg.bounds, ax.frame, tolerance: 8)
    }

    private static func bestMediumMatch(cg: CGWindowInfo, in candidates: [AXWindowInfo]) -> Int? {
        var best: (Int, Int)?
        for (idx, ax) in candidates.enumerated() {
            guard ax.processID == cg.ownerPID else { continue }
            var score = 0
            if !cg.title.isEmpty, !ax.title.isEmpty {
                if cg.title == ax.title { score += 40 }
                else if SearchScorer.normalize(cg.title) == SearchScorer.normalize(ax.title) { score += 30 }
            }
            if framesApproximatelyEqual(cg.bounds, ax.frame, tolerance: 40) {
                score += 25
            }
            if score > (best?.1 ?? 0) {
                best = (idx, score)
            }
        }
        if let best, best.1 >= 25 { return best.0 }
        // 同一 PID 仅一个候选
        let samePID = candidates.enumerated().filter { $0.element.processID == cg.ownerPID }
        if samePID.count == 1 { return samePID[0].offset }
        return nil
    }

    private static func framesApproximatelyEqual(_ a: CGRect, _ b: CGRect, tolerance: CGFloat) -> Bool {
        abs(a.midX - b.midX) <= tolerance
            && abs(a.midY - b.midY) <= tolerance
            && abs(a.width - b.width) <= tolerance * 2
            && abs(a.height - b.height) <= tolerance * 2
    }
}
