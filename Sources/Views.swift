import SwiftUI
import UniformTypeIdentifiers

// MARK: - 목록 화면
struct LibraryView: View {
    @EnvironmentObject var audio: AudioManager
    @State private var showPicker = false
    @State private var showPlayer = false

    var body: some View {
        NavigationView {
            Group {
                if audio.tracks.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 54)).foregroundColor(.secondary)
                        Text("음악이 없습니다").font(.headline)
                        Text("오른쪽 위 + 버튼으로 파일을 추가하세요")
                            .font(.subheadline).foregroundColor(.secondary)
                    }
                } else {
                    List {
                        ForEach(Array(audio.tracks.enumerated()), id: \.element.id) { i, t in
                            Button { audio.play(index: i) } label: {
                                HStack(spacing: 12) {
                                    ArtworkView(image: t.artwork, size: 46, radius: 8)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(t.title).lineLimit(1)
                                            .foregroundColor(audio.currentIndex == i ? .accentColor : .primary)
                                        Text(t.artist).font(.caption).foregroundColor(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    if audio.currentIndex == i {
                                        Image(systemName: audio.isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                                            .foregroundColor(.accentColor)
                                    }
                                }
                            }
                        }
                        .onDelete(perform: audio.delete)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("음악")
            .toolbar {
                Button { showPicker = true } label: { Image(systemName: "plus") }
            }
            .safeAreaInset(edge: .bottom) {
                if let t = audio.currentTrack {
                    MiniPlayer(track: t) { showPlayer = true }
                }
            }
        }
        .navigationViewStyle(.stack)
        .sheet(isPresented: $showPicker) {
            DocumentPicker { audio.importFiles($0) }
        }
        .sheet(isPresented: $showPlayer) {
            PlayerView().environmentObject(audio)
        }
    }
}

// MARK: - 미니 플레이어
struct MiniPlayer: View {
    @EnvironmentObject var audio: AudioManager
    let track: Track
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(image: track.artwork, size: 40, radius: 6)
            Text(track.title).lineLimit(1)
            Spacer()
            Button { audio.togglePlay() } label: {
                Image(systemName: audio.isPlaying ? "pause.fill" : "play.fill").font(.title3)
            }
            Button { audio.next() } label: { Image(systemName: "forward.fill").font(.title3) }
        }
        .foregroundColor(.primary)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

// MARK: - 전체 플레이어
struct PlayerView: View {
    @EnvironmentObject var audio: AudioManager
    @State private var dragging = false
    @State private var sliderValue: Double = 0

    var body: some View {
        VStack(spacing: 24) {
            Capsule().fill(Color.secondary.opacity(0.4)).frame(width: 40, height: 5).padding(.top, 8)
            Spacer()
            ArtworkView(image: audio.currentTrack?.artwork, size: 300, radius: 24)
                .shadow(radius: 16, y: 8)
            VStack(spacing: 4) {
                Text(audio.currentTrack?.title ?? "-").font(.title2.bold()).lineLimit(1)
                Text(audio.currentTrack?.artist ?? "").foregroundColor(.secondary).lineLimit(1)
            }
            .padding(.horizontal)

            VStack(spacing: 4) {
                Slider(
                    value: Binding(
                        get: { dragging ? sliderValue : audio.currentTime },
                        set: { sliderValue = $0 }),
                    in: 0...max(audio.duration, 1),
                    onEditingChanged: { editing in
                        dragging = editing
                        if !editing { audio.seek(to: sliderValue) }
                    })
                HStack {
                    Text(fmt(dragging ? sliderValue : audio.currentTime))
                    Spacer()
                    Text("-" + fmt(max(audio.duration - (dragging ? sliderValue : audio.currentTime), 0)))
                }
                .font(.caption).foregroundColor(.secondary)
            }
            .padding(.horizontal, 32)

            HStack(spacing: 44) {
                Button { audio.previous() } label: { Image(systemName: "backward.fill").font(.system(size: 30)) }
                Button { audio.togglePlay() } label: {
                    Image(systemName: audio.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 72))
                }
                Button { audio.next() } label: { Image(systemName: "forward.fill").font(.system(size: 30)) }
            }
            .foregroundColor(.primary)
            Spacer()
        }
    }

    private func fmt(_ t: TimeInterval) -> String {
        let s = Int(t.isFinite ? t : 0)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - 앨범아트
struct ArtworkView: View {
    let image: UIImage?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        Group {
            if let image = image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [.purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note").font(.system(size: size * 0.4)).foregroundColor(.white.opacity(0.9))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

// MARK: - 파일 선택기
struct DocumentPicker: UIViewControllerRepresentable {
    let onPick: ([URL]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: [.audio], asCopy: true)
        vc.allowsMultipleSelection = true
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void
        init(_ onPick: @escaping ([URL]) -> Void) { self.onPick = onPick }
        func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { onPick(urls) }
    }
}
