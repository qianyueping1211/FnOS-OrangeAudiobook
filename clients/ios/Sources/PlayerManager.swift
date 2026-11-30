import Foundation
import AVFoundation
import MediaPlayer
import UIKit

@MainActor
final class PlayerManager: ObservableObject {
    static let shared = PlayerManager()

    @Published var book: Book?
    @Published var chapters: [Chapter] = []
    @Published var index = 0
    @Published var isPlaying = false
    @Published var isBuffering = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var rate: Float = 1.0
    @Published var sleepEnd: Date?
    @Published var sleepAtChapterEnd = false
    /// 还要播完几集后停止（0 表示没有设置）
    @Published var sleepEpisodes = 0
    @Published var errorText: String?
    @Published var showFullPlayer = false

    private let player = AVPlayer()
    private var loadTask: Task<Void, Never>?
    private var sleepTask: Task<Void, Never>?
    private var statusObs: NSKeyValueObservation?
    private var controlObs: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var pendingSeek: Double?
    private var lastSync = Date.distantPast
    private var artwork: MPMediaItemArtwork?
    private var artworkBookId: String?

    var chapterTitle: String {
        guard chapters.indices.contains(index) else { return "" }
        return chapters[index].displayTitle(index + 1)
    }

    private init() {
        player.automaticallyWaitsToMinimizeStalling = true
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [])
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] t in
            let secs = t.seconds
            Task { @MainActor in self?.tick(secs) }
        }
        controlObs = player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] p, _ in
            let st = p.timeControlStatus
            Task { @MainActor in self?.controlChanged(st) }
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optValue = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor in self?.handleInterruption(typeValue, optValue) }
        }
        setupRemoteCommands()
    }

    nonisolated private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlay() }
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        c.skipForwardCommand.preferredIntervals = [NSNumber(value: Prefs.skipForward)]
        c.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(Double(Prefs.skipForward)) }
            return .success
        }
        c.skipBackwardCommand.preferredIntervals = [NSNumber(value: Prefs.skipBack)]
        c.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(-Double(Prefs.skipBack)) }
            return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            let pos = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime ?? 0
            Task { @MainActor in self?.seek(to: pos) }
            return .success
        }
    }

    nonisolated private static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    // MARK: - Public controls

    func start(book: Book, chapters: [Chapter], index: Int, position: Double? = nil) {
        guard chapters.indices.contains(index) else { return }
        if self.book?.id != book.id {
            artwork = nil
            artworkBookId = nil
            rate = Float(SettingsStore.shared.playbackSpeed)
            player.defaultRate = rate
        }
        self.book = book
        self.chapters = chapters
        load(index: index, start: position ?? chapters[index].progressPosition ?? 0)
    }

    func load(index newIndex: Int, start: Double) {
        guard chapters.indices.contains(newIndex), let book = book else { return }
        if player.currentItem != nil { report(position: currentTime, start: nil) }
        index = newIndex
        let ch = chapters[newIndex]
        currentTime = start
        duration = ch.duration ?? 0
        errorText = nil
        isBuffering = true
        loadTask?.cancel()
        loadTask = Task { @MainActor in
            if book.libraryType == "source" { await prepare(ch.id) }
            if Task.isCancelled { return }
            guard let url = APIClient.shared.streamURL(ch.id) else {
                errorText = "无法生成播放地址"
                return
            }
            try? AVAudioSession.sharedInstance().setActive(true)
            // 飞牛网关需要会话 Cookie，AVPlayer 不一定会自动带上，显式传入
            let cookies = HTTPCookieStorage.shared.cookies(for: url) ?? []
            let asset = AVURLAsset(url: url, options: [AVURLAssetHTTPCookiesKey: cookies])
            let item = AVPlayerItem(asset: asset)
            observe(item)
            pendingSeek = start > 1 ? start : nil
            player.replaceCurrentItem(with: item)
            player.defaultRate = rate
            player.play()
            report(position: start, start: start)
            loadArtworkIfNeeded()
            updateNowPlaying()
        }
    }

    func togglePlay() {
        if player.timeControlStatus == .paused { resume() } else { pause() }
    }

    func resume() {
        guard player.currentItem != nil else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.defaultRate = rate
        player.play()
    }

    func pause() {
        player.pause()
        report(position: currentTime, start: nil)
        updateNowPlaying()
    }

    func stop() {
        loadTask?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        book = nil
        chapters = []
        isPlaying = false
        showFullPlayer = false
        cancelSleep()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func next() {
        if index + 1 < chapters.count { load(index: index + 1, start: 0) }
    }

    func previous() {
        if currentTime > 5 || index == 0 {
            seek(to: 0)
        } else {
            load(index: index - 1, start: 0)
        }
    }

    func skip(_ delta: Double) {
        let target = max(0, min(currentTime + delta, duration > 0 ? duration : currentTime + delta))
        seek(to: target)
    }

    func seek(to seconds: Double) {
        currentTime = seconds
        let t = CMTime(seconds: seconds, preferredTimescale: 600)
        player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                self?.report(position: seconds, start: nil)
                self?.updateNowPlaying()
            }
        }
    }

    func setRate(_ r: Float) {
        rate = r
        player.defaultRate = r
        if player.timeControlStatus != .paused { player.rate = r }
        updateNowPlaying()
    }

    func setSleep(minutes: Int) {
        cancelSleep()
        let end = Date().addingTimeInterval(Double(minutes) * 60)
        sleepEnd = end
        sleepTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(minutes) * 60 * 1_000_000_000)
            if Task.isCancelled { return }
            pause()
            sleepEnd = nil
        }
    }

    func setSleepAtChapterEnd() {
        cancelSleep()
        sleepAtChapterEnd = true
    }

    func setSleep(episodes: Int) {
        cancelSleep()
        sleepEpisodes = max(1, episodes)
    }

    func cancelSleep() {
        sleepTask?.cancel()
        sleepTask = nil
        sleepEnd = nil
        sleepAtChapterEnd = false
        sleepEpisodes = 0
    }

    // MARK: - Internals

    private func prepare(_ chapterId: String) async {
        for _ in 0..<90 {
            if Task.isCancelled { return }
            do {
                let (_, status) = try await APIClient.shared.raw("GET", "/api/stream/\(chapterId)", query: ["prepare": "true"])
                if status != 202 { return }
            } catch {
                return
            }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
    }

    private func observe(_ item: AVPlayerItem) {
        statusObs = item.observe(\.status, options: [.new]) { [weak self] it, _ in
            let status = it.status
            let dur = it.duration.seconds
            let err = it.error?.localizedDescription
            Task { @MainActor in self?.itemStatus(status, duration: dur, error: err) }
        }
        if let o = endObserver { NotificationCenter.default.removeObserver(o) }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.itemEnded() }
        }
    }

    private func itemStatus(_ status: AVPlayerItem.Status, duration dur: Double, error: String?) {
        switch status {
        case .readyToPlay:
            if dur.isFinite, dur > 0 { duration = dur }
            if let p = pendingSeek {
                pendingSeek = nil
                seek(to: p)
            }
            updateNowPlaying()
        case .failed:
            errorText = error ?? "播放失败"
            isBuffering = false
        default:
            break
        }
    }

    private func controlChanged(_ st: AVPlayer.TimeControlStatus) {
        isPlaying = st != .paused
        isBuffering = st == .waitingToPlayAtSpecifiedRate
        updateNowPlaying()
    }

    private func itemEnded() {
        report(position: duration, start: nil)
        if sleepAtChapterEnd {
            sleepAtChapterEnd = false
            player.pause()
            return
        }
        if sleepEpisodes > 0 {
            sleepEpisodes -= 1
            if sleepEpisodes == 0 {
                player.pause()
                return
            }
        }
        if index + 1 < chapters.count {
            load(index: index + 1, start: 0)
        } else {
            player.pause()
        }
    }

    private func tick(_ secs: Double) {
        guard secs.isFinite, player.currentItem != nil else { return }
        if pendingSeek == nil { currentTime = secs }
        if player.timeControlStatus == .playing, Date().timeIntervalSince(lastSync) > 15 {
            report(position: secs, start: nil)
            updateNowPlaying()
        }
    }

    private func handleInterruption(_ typeValue: UInt?, _ optValue: UInt?) {
        guard let tv = typeValue, let type = AVAudioSession.InterruptionType(rawValue: tv) else { return }
        if type == .ended {
            if let ov = optValue, AVAudioSession.InterruptionOptions(rawValue: ov).contains(.shouldResume) {
                resume()
            }
        }
    }

    private func report(position: Double, start: Double?) {
        guard let book = book, chapters.indices.contains(index) else { return }
        lastSync = Date()
        var body: [String: Any] = [
            "book_id": book.id,
            "chapter_id": chapters[index].id,
            "position": position,
            "duration": duration
        ]
        if let s = start { body["playback_start"] = s }
        Task.detached {
            _ = try? await APIClient.shared.raw("POST", "/api/progress", body: body)
        }
    }

    private func loadArtworkIfNeeded() {
        guard let book = book, artworkBookId != book.id else { return }
        artworkBookId = book.id
        guard let url = APIClient.shared.coverURL(book.coverUrl, libraryId: book.libraryId, bookId: book.id, width: 600) else { return }
        let bookId = book.id
        Task { @MainActor in
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = UIImage(data: data) else { return }
            if self.book?.id == bookId {
                self.artwork = PlayerManager.makeArtwork(image)
                self.updateNowPlaying()
            }
        }
    }

    private func updateNowPlaying() {
        guard let book = book else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: chapterTitle,
            MPMediaItemPropertyAlbumTitle: book.displayTitle,
            MPMediaItemPropertyArtist: book.author ?? "",
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: Double(rate)
        ]
        if let a = artwork { info[MPMediaItemPropertyArtwork] = a }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
