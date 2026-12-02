import AVFoundation
import MediaPlayer
import UIKit

struct Track: Identifiable {
    let id = UUID()
    let url: URL
    var title: String
    var artist: String
    var artwork: UIImage?
}

final class AudioManager: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var tracks: [Track] = []
    @Published var currentIndex: Int?
    @Published var isPlaying = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0

    private var player: AVAudioPlayer?
    private var timer: Timer?
    private let exts = ["mp3", "m4a", "aac", "wav", "flac", "aiff", "caf"]

    var currentTrack: Track? {
        guard let i = currentIndex, tracks.indices.contains(i) else { return nil }
        return tracks[i]
    }

    override init() {
        super.init()
        setupSession()
        setupRemoteCommands()
        loadLibrary()
    }

    // MARK: - Session (백그라운드 재생)
    private func setupSession() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default)
        try? s.setActive(true)
        NotificationCenter.default.addObserver(
            self, selector: #selector(handleInterruption(_:)),
            name: AVAudioSession.interruptionNotification, object: s)
    }

    @objc private func handleInterruption(_ n: Notification) {
        guard let v = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: v) else { return }
        DispatchQueue.main.async {
            if type == .began {
                self.isPlaying = false
                self.stopTimer()
            } else if let o = n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt,
                      AVAudioSession.InterruptionOptions(rawValue: o).contains(.shouldResume) {
                try? AVAudioSession.sharedInstance().setActive(true)
                self.player?.play()
                self.isPlaying = true
                self.startTimer()
            }
        }
    }

    // MARK: - 잠금화면 / 제어센터
    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in self?.resume(); return .success }
        c.pauseCommand.addTarget { [weak self] _ in self?.pause(); return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in self?.togglePlay(); return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in self?.next(); return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in self?.previous(); return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            if let e = e as? MPChangePlaybackPositionCommandEvent { self?.seek(to: e.positionTime) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let t = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: t.title,
            MPMediaItemPropertyArtist: t.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let img = t.artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    // MARK: - 라이브러리
    private var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    func loadLibrary() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: documentsURL, includingPropertiesForKeys: nil)) ?? []
        tracks = files
            .filter { exts.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map(makeTrack)
    }

    private func makeTrack(_ url: URL) -> Track {
        let asset = AVAsset(url: url)
        var title = url.deletingPathExtension().lastPathComponent
        var artist = "알 수 없는 아티스트"
        var art: UIImage?
        for item in asset.commonMetadata {
            switch item.commonKey?.rawValue {
            case "title": if let s = item.stringValue, !s.isEmpty { title = s }
            case "artist": if let s = item.stringValue, !s.isEmpty { artist = s }
            case "artwork": if let d = item.dataValue { art = UIImage(data: d) }
            default: break
            }
        }
        return Track(url: url, title: title, artist: artist, artwork: art)
    }

    func importFiles(_ urls: [URL]) {
        for src in urls {
            var dst = documentsURL.appendingPathComponent(src.lastPathComponent)
            if FileManager.default.fileExists(atPath: dst.path) {
                let name = src.deletingPathExtension().lastPathComponent
                dst = documentsURL.appendingPathComponent("\(name)-\(UUID().uuidString.prefix(4)).\(src.pathExtension)")
            }
            try? FileManager.default.copyItem(at: src, to: dst)
        }
        let playingURL = currentTrack?.url
        loadLibrary()
        currentIndex = tracks.firstIndex { $0.url == playingURL }
    }

    func delete(at offsets: IndexSet) {
        let playingURL = currentTrack?.url
        for i in offsets {
            if tracks[i].url == playingURL { stop() }
            try? FileManager.default.removeItem(at: tracks[i].url)
        }
        tracks.remove(atOffsets: offsets)
        currentIndex = tracks.firstIndex { $0.url == playingURL }
    }

    // MARK: - 재생 제어
    func play(index: Int) {
        guard tracks.indices.contains(index) else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: tracks[index].url)
            p.delegate = self
            p.prepareToPlay()
            p.play()
            player = p
            currentIndex = index
            duration = p.duration
            currentTime = 0
            isPlaying = true
            startTimer()
            updateNowPlaying()
        } catch {
            print("재생 실패:", error)
        }
    }

    func togglePlay() {
        guard player != nil else {
            if !tracks.isEmpty { play(index: 0) }
            return
        }
        isPlaying ? pause() : resume()
    }

    func resume() {
        guard let p = player else { return }
        p.play(); isPlaying = true; startTimer(); updateNowPlaying()
    }

    func pause() {
        player?.pause(); isPlaying = false; stopTimer()
        currentTime = player?.currentTime ?? 0
        updateNowPlaying()
    }

    func stop() {
        player?.stop(); player = nil
        isPlaying = false; currentTime = 0; duration = 0
        stopTimer(); updateNowPlaying()
    }

    func next() {
        guard !tracks.isEmpty else { return }
        play(index: ((currentIndex ?? -1) + 1) % tracks.count)
    }

    func previous() {
        guard !tracks.isEmpty else { return }
        if currentTime > 3 { seek(to: 0); return }
        let i = (currentIndex ?? 0) - 1
        play(index: i < 0 ? tracks.count - 1 : i)
    }

    func seek(to time: TimeInterval) {
        player?.currentTime = time
        currentTime = time
        updateNowPlaying()
    }

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self = self, let p = self.player else { return }
            self.currentTime = p.currentTime
        }
    }

    private func stopTimer() { timer?.invalidate(); timer = nil }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { self.next() }
    }
}
