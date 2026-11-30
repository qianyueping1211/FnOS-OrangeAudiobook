import Foundation

/// 在不进入书籍详情页的情况下，按书籍 ID 直接开始播放（首页继续收听、书签跳转等）。
enum PlayLauncher {
    static func sortedChapters(_ cc: [Chapter]) -> [Chapter] {
        cc.enumerated().sorted { l, r in
            let li = l.element.chapterIndex ?? l.offset
            let ri = r.element.chapterIndex ?? r.offset
            return li < ri
        }.map { $0.element }
    }

    @MainActor
    static func play(bookId: String, chapterId: String?, position: Double?) async -> Bool {
        let api = APIClient.shared
        guard let book = await api.fetch(Book.self, "/api/books/\(bookId)"),
              let cc = await api.fetch([Chapter].self, "/api/books/\(bookId)/chapters") else {
            return false
        }
        let chapters = sortedChapters(cc)
        guard !chapters.isEmpty else { return false }
        var idx = 0
        if let cid = chapterId, let i = chapters.firstIndex(where: { $0.id == cid }) { idx = i }
        PlayerManager.shared.start(book: book, chapters: chapters, index: idx, position: position)
        PlayerManager.shared.showFullPlayer = true
        return true
    }
}
