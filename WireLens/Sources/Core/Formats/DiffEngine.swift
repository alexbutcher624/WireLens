import Foundation

/// Line-by-line LCS diff engine powering the Burp-inspired Comparer tool.
struct DiffLine: Identifiable, Hashable {
    enum Kind: String {
        case equal = " "
        case added = "+"
        case removed = "-"
    }

    let id: Int
    let kind: Kind
    let leftLineNumber: Int?
    let rightLineNumber: Int?
    let text: String
}

enum DiffEngine {
    static func diff(lhs: String, rhs: String) -> [DiffLine] {
        let a = lhs.components(separatedBy: .newlines)
        let b = rhs.components(separatedBy: .newlines)
        let m = a.count
        let n = b.count

        // Cap DP matrix size for huge payloads to keep UI instant
        if m * n > 200_000 {
            return fastDiff(a: a, b: b)
        }

        var dp = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)
        for i in stride(from: m - 1, through: 0, by: -1) {
            for j in stride(from: n - 1, through: 0, by: -1) {
                if a[i] == b[j] {
                    dp[i][j] = dp[i + 1][j + 1] + 1
                } else {
                    dp[i][j] = max(dp[i + 1][j], dp[i][j + 1])
                }
            }
        }

        var output: [DiffLine] = []
        var i = 0
        var j = 0
        var nextID = 0
        while i < m && j < n {
            if a[i] == b[j] {
                output.append(DiffLine(id: nextID, kind: .equal, leftLineNumber: i + 1, rightLineNumber: j + 1, text: a[i]))
                i += 1
                j += 1
            } else if dp[i + 1][j] >= dp[i][j + 1] {
                output.append(DiffLine(id: nextID, kind: .removed, leftLineNumber: i + 1, rightLineNumber: nil, text: a[i]))
                i += 1
            } else {
                output.append(DiffLine(id: nextID, kind: .added, leftLineNumber: nil, rightLineNumber: j + 1, text: b[j]))
                j += 1
            }
            nextID += 1
        }
        while i < m {
            output.append(DiffLine(id: nextID, kind: .removed, leftLineNumber: i + 1, rightLineNumber: nil, text: a[i]))
            i += 1
            nextID += 1
        }
        while j < n {
            output.append(DiffLine(id: nextID, kind: .added, leftLineNumber: nil, rightLineNumber: j + 1, text: b[j]))
            j += 1
            nextID += 1
        }
        return output
    }

    private static func fastDiff(a: [String], b: [String]) -> [DiffLine] {
        var result: [DiffLine] = []
        let count = max(a.count, b.count)
        var id = 0
        for idx in 0..<count {
            let l = idx < a.count ? a[idx] : nil
            let r = idx < b.count ? b[idx] : nil
            if l == r, let text = l {
                result.append(DiffLine(id: id, kind: .equal, leftLineNumber: idx + 1, rightLineNumber: idx + 1, text: text))
                id += 1
            } else {
                if let text = l {
                    result.append(DiffLine(id: id, kind: .removed, leftLineNumber: idx + 1, rightLineNumber: nil, text: text))
                    id += 1
                }
                if let text = r {
                    result.append(DiffLine(id: id, kind: .added, leftLineNumber: nil, rightLineNumber: idx + 1, text: text))
                    id += 1
                }
            }
        }
        return result
    }
}
