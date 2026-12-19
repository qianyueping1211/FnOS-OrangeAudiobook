package com.orange.audiobook.data

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.intOrNull
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * 兼容后端返回 Boolean 或 Int (0/1) 的布尔字段。
 */
object FlexibleBooleanSerializer : KSerializer<Boolean?> {
    override val descriptor = PrimitiveSerialDescriptor("FlexibleBoolean", PrimitiveKind.BOOLEAN)
    override fun deserialize(decoder: Decoder): Boolean? {
        if (decoder is JsonDecoder) {
            val elem = decoder.decodeJsonElement()
            if (elem is JsonPrimitive) {
                elem.booleanOrNull?.let { return it }
                elem.intOrNull?.let { return it != 0 }
            }
            return null
        }
        return runCatching { decoder.decodeBoolean() }.getOrNull()
    }
    override fun serialize(encoder: Encoder, value: Boolean?) {
        if (value != null) encoder.encodeBoolean(value)
    }
}

/**
 * 兼容后端返回 String 或 Int 的 ID 字段。
 */
object FlexibleStringIdSerializer : KSerializer<String> {
    override val descriptor = PrimitiveSerialDescriptor("FlexibleStringId", PrimitiveKind.STRING)
    override fun deserialize(decoder: Decoder): String {
        if (decoder is JsonDecoder) {
            val elem = decoder.decodeJsonElement()
            if (elem is JsonPrimitive) return elem.content
        }
        return decoder.decodeString()
    }
    override fun serialize(encoder: Encoder, value: String) {
        encoder.encodeString(value)
    }
}

@Serializable
data class UserInfo(
    val id: String = "",
    val username: String = "",
    val role: String? = null
)

@Serializable
data class LoginResponse(
    val token: String = "",
    val user: UserInfo = UserInfo()
)

@Serializable
data class Book(
    val id: String = "",
    @SerialName("library_id") val libraryId: String? = null,
    val title: String? = null,
    val author: String? = null,
    val narrator: String? = null,
    @SerialName("cover_url") val coverUrl: String? = null,
    val description: String? = null,
    @SerialName("library_type") val libraryType: String? = null,
    @SerialName("is_favorite")
    @Serializable(with = FlexibleBooleanSerializer::class)
    val isFavorite: Boolean? = null,
    @SerialName("created_at") val createdAt: String? = null,
    @SerialName("progress_percent") val progressPercent: Double? = null,
    val tags: String? = null,
    val genre: String? = null,
    val year: Int? = null,
    @SerialName("skip_intro") val skipIntro: Int? = null,
    @SerialName("skip_outro") val skipOutro: Int? = null
) {
    val displayTitle: String
        get() = if (!title.isNullOrBlank()) title else "未命名"

    val progressBadge: String?
        get() {
            val p = progressPercent ?: return null
            val n = min(100, max(0, p.roundToInt()))
            return when {
                n >= 100 -> "已读"
                n == 0 -> "未读"
                else -> "$n%"
            }
        }

    val creditText: String
        get() {
            val a = author?.trim().orEmpty()
            val n = narrator?.trim().orEmpty()
            return when {
                a.isNotEmpty() && n.isNotEmpty() && a != n -> "$a · $n"
                a.isNotEmpty() -> a
                n.isNotEmpty() -> n
                else -> ""
            }
        }
}

@Serializable
data class Chapter(
    val id: String = "",
    val title: String? = null,
    val duration: Double? = null,
    @SerialName("chapter_index") val chapterIndex: Int? = null,
    @SerialName("is_extra") val isExtra: Int? = null,
    @SerialName("progress_position") val progressPosition: Double? = null
) {
    fun displayTitle(n: Int): String = if (!title.isNullOrBlank()) title else "第 $n 章"
}

@Serializable
data class RecentItem(
    val id: String = "",
    @SerialName("book_id") val bookId: String = "",
    @SerialName("chapter_id") val chapterId: String? = null,
    val position: Double? = null,
    val duration: Double? = null,
    @SerialName("book_title") val bookTitle: String? = null,
    @SerialName("cover_url") val coverUrl: String? = null,
    @SerialName("library_id") val libraryId: String? = null,
    @SerialName("chapter_title") val chapterTitle: String? = null,
    @SerialName("updated_at") val updatedAt: String? = null
) {
    val stableId: String get() = id.ifEmpty { bookId }
}

@Serializable
data class PageResponse<T>(
    val items: List<T> = emptyList(),
    val total: Int? = null,
    val page: Int? = null,
    @SerialName("page_size") val pageSize: Int? = null
)

@Serializable
data class ActivityBook(
    @SerialName("book_id") val bookId: String = "",
    @SerialName("book_title") val bookTitle: String? = null,
    @SerialName("cover_url") val coverUrl: String? = null,
    @SerialName("library_id") val libraryId: String? = null,
    @SerialName("chapter_count") val chapterCount: Int? = null,
    @SerialName("updated_at") val updatedAt: String? = null,
    @SerialName("latest_chapter_id") val latestChapterId: String? = null,
    @SerialName("latest_chapter_title") val latestChapterTitle: String? = null,
    @SerialName("latest_position") val latestPosition: Double? = null,
    @SerialName("latest_duration") val latestDuration: Double? = null,
    @SerialName("latest_note") val latestNote: String? = null
)

@Serializable
data class BookmarkItem(
    val id: String = "",
    @SerialName("book_id") val bookId: String = "",
    @SerialName("chapter_id") val chapterId: String = "",
    @SerialName("chapter_title") val chapterTitle: String? = null,
    @SerialName("chapter_duration") val chapterDuration: Double? = null,
    val position: Double = 0.0,
    val note: String? = null,
    @SerialName("created_at") val createdAt: String? = null
)

@Serializable
data class HistorySummary(
    val books: Int? = null,
    val chapters: Int? = null,
    @SerialName("position_seconds") val positionSeconds: Double? = null
) {
    val text: String
        get() {
            val b = books ?: 0
            val c = chapters ?: 0
            val secs = positionSeconds ?: 0.0
            val hours = secs / 3600.0
            val time = if (hours >= 1.0) String.format("约 %.1f 小时", hours) else "约 ${(secs / 60.0).toInt()} 分钟"
            return "最近听过 $b 本 / $c 章，$time"
        }
}

@Serializable
data class LibraryInfo(
    val id: String = "",
    val name: String = "",
    @SerialName("library_type") val libraryType: String? = null
)

@Serializable
data class Series(
    val id: String = "",
    @SerialName("library_id") val libraryId: String? = null,
    val title: String? = null,
    val author: String? = null,
    val narrator: String? = null,
    val description: String? = null,
    @SerialName("cover_url") val coverUrl: String? = null,
    val books: List<Book>? = null
) {
    val displayTitle: String get() = if (!title.isNullOrBlank()) title else "未命名系列"
}

@Serializable
data class PlaylistItem(
    @SerialName("item_type") val itemType: String = "book",
    @SerialName("item_id") val itemId: String = "",
    val book: Book? = null,
    val series: Series? = null
) {
    val key: String get() = "$itemType:$itemId"
    val isSeries: Boolean get() = itemType == "series"
    val title: String get() = if (isSeries) (series?.displayTitle ?: "系列") else (book?.displayTitle ?: "未命名")
    fun toPayload(): Map<String, String> = mapOf("item_type" to itemType, "item_id" to itemId)
}

@Serializable
data class Playlist(
    val id: String = "",
    val title: String = "",
    val description: String? = null,
    @SerialName("book_ids") val bookIds: List<String>? = null,
    val books: List<Book>? = null,
    val items: List<PlaylistItem>? = null,
    @SerialName("book_count") val bookCount: Int? = null
) {
    val count: Int get() = bookCount ?: books?.size ?: bookIds?.size ?: 0
    val entries: List<PlaylistItem>
        get() = if (!items.isNullOrEmpty()) items else (books.orEmpty().map {
            PlaylistItem(itemType = "book", itemId = it.id, book = it)
        })
}

@Serializable
data class OnlineBookItem(
    @Serializable(with = FlexibleStringIdSerializer::class)
    val id: String = "",
    val title: String? = null,
    val author: String? = null,
    val narrator: String? = null,
    @SerialName("cover_url") val coverUrl: String? = null,
    val intro: String? = null,
    val sourceId: String? = null
) {
    val creditText: String
        get() {
            val a = author?.trim().orEmpty()
            val n = narrator?.trim().orEmpty()
            return when {
                a.isNotEmpty() && n.isNotEmpty() && a != n -> "$a · $n"
                a.isNotEmpty() -> a
                n.isNotEmpty() -> n
                else -> ""
            }
        }
}

@Serializable
data class BookSource(
    val id: String = "",
    val name: String? = null,
    @SerialName("book_source") val bookSource: Boolean? = null
)

@Serializable
data class SourcesResponse(
    val sources: List<BookSource>? = null
)

@Serializable
data class OnlineSearchResponse(
    val items: List<OnlineBookItem>? = null
)

@Serializable
data class ImportResponse(
    @SerialName("book_id") val bookId: String? = null
)

@Serializable
data class ScrapeMetadataDTO(
    val title: String? = null,
    val author: String? = null,
    val narrator: String? = null,
    val description: String? = null,
    @SerialName("cover_url") val coverUrl: String? = null,
    val tags: List<String>? = null,
    val genre: String? = null
)

@Serializable
data class ScrapeDiffDTO(
    val current: ScrapeMetadataDTO = ScrapeMetadataDTO(),
    val scraped: ScrapeMetadataDTO = ScrapeMetadataDTO()
)

fun formatTime(seconds: Double): String {
    if (!seconds.isFinite() || seconds < 0.0) return "0:00"
    val s = seconds.toInt()
    val h = s / 3600
    val m = (s % 3600) / 60
    val sec = s % 60
    return if (h > 0) String.format("%d:%02d:%02d", h, m, sec) else String.format("%d:%02d", m, sec)
}

fun sortedChapters(chapters: List<Chapter>): List<Chapter> {
    return chapters.withIndex()
        .sortedBy { (idx, ch) -> ch.chapterIndex ?: idx }
        .map { it.value }
}
