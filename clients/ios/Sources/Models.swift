import Foundation

struct UserInfo: Decodable {
    let id: String
    let username: String
    let role: String?
}

struct LoginResponse: Decodable {
    let token: String
    let user: UserInfo
}

struct BookRoute: Hashable {
    let id: String
}

struct Book: Decodable, Identifiable, Hashable {
    let id: String
    var libraryId: String?
    var title: String?
    var author: String?
    var narrator: String?
    var coverUrl: String?
    var description: String?
    var libraryType: String?
    var isFavorite: Bool?
    var createdAt: String?
    var progressPercent: Double?
    var tags: String?
    var genre: String?
    var year: Int?
    var skipIntro: Int?
    var skipOutro: Int?

    enum CodingKeys: String, CodingKey {
        case id, libraryId, title, author, narrator, coverUrl, description, libraryType, isFavorite, createdAt, progressPercent, tags, genre, year, skipIntro, skipOutro
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        libraryId = try? c.decode(String.self, forKey: .libraryId)
        title = try? c.decode(String.self, forKey: .title)
        author = try? c.decode(String.self, forKey: .author)
        narrator = try? c.decode(String.self, forKey: .narrator)
        coverUrl = try? c.decode(String.self, forKey: .coverUrl)
        description = try? c.decode(String.self, forKey: .description)
        libraryType = try? c.decode(String.self, forKey: .libraryType)
        createdAt = try? c.decode(String.self, forKey: .createdAt)
        progressPercent = try? c.decode(Double.self, forKey: .progressPercent)
        tags = try? c.decode(String.self, forKey: .tags)
        genre = try? c.decode(String.self, forKey: .genre)
        year = try? c.decode(Int.self, forKey: .year)
        skipIntro = try? c.decode(Int.self, forKey: .skipIntro)
        skipOutro = try? c.decode(Int.self, forKey: .skipOutro)
        if let b = try? c.decode(Bool.self, forKey: .isFavorite) {
            isFavorite = b
        } else if let i = try? c.decode(Int.self, forKey: .isFavorite) {
            isFavorite = i != 0
        } else {
            isFavorite = nil
        }
    }

    var displayTitle: String {
        if let t = title, !t.isEmpty { return t }
        return "未命名"
    }

    /// 封面角标：未读 / 百分比 / 已读（和网页端一致）。接口没给进度时不显示。
    var progressBadge: String? {
        guard let p = progressPercent else { return nil }
        let n = Int(min(100, max(0, p.rounded())))
        if n >= 100 { return "已读" }
        if n == 0 { return "未读" }
        return "\(n)%"
    }
}

struct Chapter: Decodable, Identifiable, Hashable {
    let id: String
    var title: String?
    var duration: Double?
    var chapterIndex: Int?
    var isExtra: Int?
    var progressPosition: Double?

    enum CodingKeys: String, CodingKey {
        case id, title, duration, chapterIndex, isExtra, progressPosition
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try? c.decode(String.self, forKey: .title)
        duration = try? c.decode(Double.self, forKey: .duration)
        chapterIndex = try? c.decode(Int.self, forKey: .chapterIndex)
        isExtra = try? c.decode(Int.self, forKey: .isExtra)
        progressPosition = try? c.decode(Double.self, forKey: .progressPosition)
    }

    func displayTitle(_ n: Int) -> String {
        if let t = title, !t.isEmpty { return t }
        return "第 \(n) 章"
    }
}

struct RecentItem: Decodable, Identifiable, Hashable {
    let id: String
    let bookId: String
    var chapterId: String?
    var position: Double?
    var duration: Double?
    var bookTitle: String?
    var coverUrl: String?
    var libraryId: String?
    var chapterTitle: String?
    var updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, bookId, chapterId, position, duration, bookTitle, coverUrl, libraryId, chapterTitle, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bookId = try c.decode(String.self, forKey: .bookId)
        id = (try? c.decode(String.self, forKey: .id)) ?? bookId
        chapterId = try? c.decode(String.self, forKey: .chapterId)
        position = try? c.decode(Double.self, forKey: .position)
        duration = try? c.decode(Double.self, forKey: .duration)
        bookTitle = try? c.decode(String.self, forKey: .bookTitle)
        coverUrl = try? c.decode(String.self, forKey: .coverUrl)
        libraryId = try? c.decode(String.self, forKey: .libraryId)
        chapterTitle = try? c.decode(String.self, forKey: .chapterTitle)
        updatedAt = try? c.decode(String.self, forKey: .updatedAt)
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let s = Int(seconds)
    let h = s / 3600
    let m = (s % 3600) / 60
    let sec = s % 60
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
    return String(format: "%d:%02d", m, sec)
}

// MARK: - 书单 / 书签 / 历史 / 媒体库

struct PageResponse<T: Decodable>: Decodable {
    let items: [T]
    var total: Int?
    var page: Int?
    var pageSize: Int?
}

struct ActivityBook: Decodable, Identifiable, Hashable {
    let bookId: String
    var bookTitle: String?
    var coverUrl: String?
    var libraryId: String?
    var chapterCount: Int?
    var updatedAt: String?
    var latestChapterId: String?
    var latestChapterTitle: String?
    var latestPosition: Double?
    var latestDuration: Double?
    var latestNote: String?

    var id: String { bookId }
}

struct BookmarkItem: Decodable, Identifiable, Hashable {
    let id: String
    let bookId: String
    let chapterId: String
    var chapterTitle: String?
    var chapterDuration: Double?
    var position: Double
    var note: String?
    var createdAt: String?
}

struct HistorySummary: Decodable {
    var books: Int?
    var chapters: Int?
    var positionSeconds: Double?

    var text: String {
        let b = books ?? 0
        let c = chapters ?? 0
        let hours = (positionSeconds ?? 0) / 3600
        let time = hours >= 1 ? String(format: "约 %.1f 小时", hours) : "约 \(Int((positionSeconds ?? 0) / 60)) 分钟"
        return "最近听过 \(b) 本 / \(c) 章，\(time)"
    }
}

struct LibraryInfo: Decodable, Identifiable, Hashable {
    let id: String
    var name: String
    var libraryType: String?
}

struct PlaylistItem: Decodable, Identifiable, Hashable {
    var itemType: String
    var itemId: String
    var book: Book?
    var series: Series?
    var id: String { itemType + ":" + itemId }
    var isSeries: Bool { itemType == "series" }
    var title: String { isSeries ? (series?.displayTitle ?? "系列") : (book?.displayTitle ?? "未命名") }

    enum CodingKeys: String, CodingKey { case itemType, itemId, book, series }
    init(itemType: String, itemId: String, book: Book? = nil, series: Series? = nil) {
        self.itemType = itemType; self.itemId = itemId; self.book = book; self.series = series
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        itemType = (try? c.decode(String.self, forKey: .itemType)) ?? "book"
        itemId = try c.decode(String.self, forKey: .itemId)
        book = try? c.decode(Book.self, forKey: .book)
        series = try? c.decode(Series.self, forKey: .series)
    }
    var payload: [String: String] { ["item_type": itemType, "item_id": itemId] }
}

struct Playlist: Decodable, Identifiable, Hashable {
    let id: String
    var title: String
    var description: String?
    var bookIds: [String]?
    var books: [Book]?
    var items: [PlaylistItem]?
    var bookCount: Int?

    var count: Int { bookCount ?? books?.count ?? bookIds?.count ?? 0 }

    /// 书单条目（书和系列，保持顺序）；老接口没有 items 时用 books 兜底
    var entries: [PlaylistItem] {
        if let i = items, !i.isEmpty { return i }
        return (books ?? []).map { PlaylistItem(itemType: "book", itemId: $0.id, book: $0) }
    }
}

struct PlaylistRoute: Hashable {
    let id: String
}
