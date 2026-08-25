import Foundation

struct SearchScore: Sendable {
    let exactMatch: Int
    let prefixMatch: Int
    let containsMatch: Int
    let fuzzyMatch: Int
    let recencyBoost: Int
    let pinBoost: Int
    let statePenalty: Int

    var total: Int {
        exactMatch + prefixMatch + containsMatch + fuzzyMatch
            + recencyBoost + pinBoost + statePenalty
    }
}

enum SearchScorer {
    static func normalize(_ text: String) -> String {
        text
            .lowercased()
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func score(
        window: WindowItem,
        query: String,
        isPinned: Bool,
        recentRank: Int?
    ) -> SearchScore {
        let q = normalize(query)
        guard !q.isEmpty else {
            return SearchScore(
                exactMatch: 0,
                prefixMatch: 0,
                containsMatch: 0,
                fuzzyMatch: 0,
                recencyBoost: recentBoost(recentRank),
                pinBoost: isPinned ? 15 : 0,
                statePenalty: statePenalty(for: window)
            )
        }

        let title = window.normalizedTitle
        let app = normalize(window.applicationName)
        let alias = normalize(window.customAlias ?? "")

        var exact = 0
        var prefix = 0
        var contains = 0
        var fuzzy = 0

        // 自定义名称权重最高，方便用户按自己的叫法查找
        if !alias.isEmpty {
            if alias == q {
                exact += 120
            } else if alias.hasPrefix(q) {
                prefix += 95
            } else if alias.contains(q) {
                contains += 75
            } else if fuzzyMatch(alias, query: q) {
                fuzzy += 45
            }
        }

        if title == q {
            exact += 100
        } else if title.hasPrefix(q) {
            prefix += 80
        } else if title.contains(q) {
            contains += 60
        } else if fuzzyMatch(title, query: q) {
            fuzzy += 30
        }

        if app == q {
            exact += 75
        } else if app.hasPrefix(q) {
            prefix += 50
        } else if app.contains(q) {
            contains += 50
        } else if abbreviationMatch(app, query: q) {
            fuzzy += 40
        } else if fuzzyMatch(app, query: q) {
            fuzzy += 20
        }

        return SearchScore(
            exactMatch: exact,
            prefixMatch: prefix,
            containsMatch: contains,
            fuzzyMatch: fuzzy,
            recencyBoost: recentBoost(recentRank),
            pinBoost: isPinned ? 15 : 0,
            statePenalty: statePenalty(for: window)
        )
    }

    private static func recentBoost(_ rank: Int?) -> Int {
        guard let rank else { return 0 }
        return max(0, 20 - rank)
    }

    private static func statePenalty(for window: WindowItem) -> Int {
        var penalty = 0
        if window.isActive { penalty -= 15 }
        if window.isMinimized { penalty -= 3 }
        return penalty
    }

    /// 简单子序列模糊匹配。
    private static func fuzzyMatch(_ text: String, query: String) -> Bool {
        guard !query.isEmpty else { return true }
        var ti = text.startIndex
        for qc in query {
            var found = false
            while ti < text.endIndex {
                if text[ti] == qc {
                    found = true
                    ti = text.index(after: ti)
                    break
                }
                ti = text.index(after: ti)
            }
            if !found { return false }
        }
        return true
    }

    /// 应用名缩写：Visual Studio Code → vsc
    private static func abbreviationMatch(_ text: String, query: String) -> Bool {
        let parts = text.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        let initials = parts.compactMap { $0.first.map(String.init) }.joined()
        return initials.hasPrefix(query) || initials == query
    }
}
