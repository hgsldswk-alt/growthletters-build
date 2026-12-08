import AVFoundation
import AVKit
import PhotosUI
import SwiftUI

struct DraftMediaBar: View {
    let model: AppModel
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var videoItem: PhotosPickerItem?
    @State private var busy = false
    @State private var recorder = VoiceRecorder()

    private var photoCount: Int { (model.draft.photo == nil ? 0 : 1) + (model.draft.extraPhotos ?? []).count }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let extras = model.draft.extraPhotos, !extras.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(extras, id: \.self) { id in
                            StoredPhoto(id: id, model: model, thumbnail: true)
                                .overlay(alignment: .topTrailing) {
                                    Button { model.removeDraftExtraPhoto(id) } label: {
                                        Image(systemName: "xmark.circle.fill").foregroundStyle(.white, .black.opacity(0.55))
                                    }
                                    .buttonStyle(.plain).frame(minWidth: 30, minHeight: 30)
                                    .accessibilityLabel(L.t("photo.remove"))
                                }
                        }
                    }
                }.accessibilityIdentifier("write.media.photos")
            }
            HStack(spacing: 14) {
                if model.draft.photo != nil {
                    PhotosPicker(selection: $photoItems, maxSelectionCount: max(1, LetterMedia.maxPhotos - photoCount), matching: .images) {
                        MediaChip(symbol: "photo.stack", title: L.f("media.morePhotos", photoCount, LetterMedia.maxPhotos))
                    }
                    .disabled(busy || photoCount >= LetterMedia.maxPhotos)
                    .accessibilityIdentifier("write.media.morePhotos")
                }
                if model.draft.audio == nil {
                    Button { toggleRecording() } label: {
                        MediaChip(symbol: recorder.recording ? "stop.circle.fill" : "mic",
                                  title: recorder.recording ? L.f("media.recording", Int(recorder.elapsed)) : L.t("media.voice"))
                    }.buttonStyle(.plain).accessibilityIdentifier("write.media.voice")
                }
                if model.draft.video == nil {
                    PhotosPicker(selection: $videoItem, matching: .videos) {
                        MediaChip(symbol: "video", title: L.t("media.video"))
                    }.disabled(busy).accessibilityIdentifier("write.media.video")
                }
                if busy { ProgressView() }
            }
            if let audio = model.draft.audio {
                HStack {
                    AudioPlayerRow(id: audio, model: model)
                    Spacer()
                    TextAction(title: L.t("photo.remove"), id: "write.media.voice.remove") { model.setDraftAudio(nil) }
                }
            }
            if model.draft.video != nil {
                HStack {
                    Label(L.t("media.videoAdded"), systemImage: "video.fill").font(.subheadline).foregroundStyle(Theme.accentInk)
                    Spacer()
                    TextAction(title: L.t("photo.remove"), id: "write.media.video.remove") { model.setDraftVideo(nil) }
                }.accessibilityIdentifier("write.media.videoAdded")
            }
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            busy = true
            Task {
                defer {
                    busy = false
                    photoItems = []
                }
                for item in items {
                    guard let raw = try? await item.loadTransferable(type: Data.self),
                          let clean = try? await Task.detached(operation: { try PhotoCodec.clean(raw) }).value else {
                        model.error = GrowthError.photo.message
                        continue
                    }
                    model.addDraftExtraPhoto(clean)
                }
            }
        }
        .onChange(of: videoItem) { _, item in
            guard let item else { return }
            busy = true
            Task {
                defer {
                    busy = false
                    videoItem = nil
                }
                guard let data = try? await item.loadTransferable(type: Data.self) else {
                    model.error = GrowthError.photo.message
                    return
                }
                let seconds = await MediaFile.duration(data, ext: "mov")
                guard data.count <= LetterMedia.maxVideoBytes, seconds <= LetterMedia.maxVideoSeconds + 0.5 else {
                    model.error = L.t("media.videoTooLong")
                    return
                }
                model.setDraftVideo(data)
            }
        }
        .onChange(of: recorder.recording) { _, now in
            if !now, let data = recorder.stop() { model.setDraftAudio(data) }
        }
        .onDisappear { if recorder.recording, let data = recorder.stop() { model.setDraftAudio(data) } }
    }

    private func toggleRecording() {
        if recorder.recording {
            if let data = recorder.stop() { model.setDraftAudio(data) }
        } else {
            Task {
                guard await AVAudioApplication.requestRecordPermission() else {
                    model.error = L.t("media.micDenied")
                    return
                }
                if !recorder.start() { model.error = L.t("media.micDenied") }
            }
        }
    }
}

private struct MediaChip: View {
    let symbol: String
    let title: String

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accentInk)
            .frame(minHeight: 44).contentShape(Rectangle())
    }
}

struct LetterMediaView: View {
    let model: AppModel
    let letter: Letter

    var body: some View {
        if let extras = letter.extraPhotos, !extras.isEmpty {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(extras, id: \.self) { StoredPhoto(id: $0, model: model).id($0) }
            }.accessibilityIdentifier("read.media.photos")
        }
        if let audio = letter.audio { AudioPlayerRow(id: audio, model: model).accessibilityIdentifier("read.media.voice") }
        if let video = letter.video { StoredVideo(id: video, model: model).id(video) }
    }
}

struct AudioPlayerRow: View {
    let id: UUID
    let model: AppModel
    @State private var player: AVAudioPlayer?
    @State private var playing = false

    var body: some View {
        Button {
            Task { await toggle() }
        } label: {
            Label(playing ? L.t("media.stop") : L.t("media.play"), systemImage: playing ? "stop.circle.fill" : "play.circle.fill")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accentInk)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onDisappear {
            player?.stop()
            playing = false
        }
    }

    private func toggle() async {
        if playing {
            player?.stop()
            playing = false
            return
        }
        if player == nil, let data = await model.photo(id) {
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            player = try? AVAudioPlayer(data: data)
        }
        guard let player else {
            model.error = GrowthError.storage.message
            return
        }
        player.currentTime = 0
        playing = player.play()
        let length = player.duration
        try? await Task.sleep(for: .seconds(length + 0.2))
        if !player.isPlaying { playing = false }
    }
}

struct StoredVideo: View {
    let id: UUID
    let model: AppModel
    @State private var player: AVPlayer?

    var body: some View {
        Group {
            if let player { VideoPlayer(player: player) } else { Color.black.opacity(0.06).overlay(ProgressView()) }
        }
        .frame(height: 220).clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityIdentifier("read.media.video")
        .task(id: id) {
            guard let data = await model.photo(id), let url = try? MediaFile.temporary(data, ext: "mov") else { return }
            player = AVPlayer(url: url)
        }
        .onDisappear { player?.pause() }
    }
}

enum MediaFile {
    static func temporary(_ data: Data, ext: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
        try data.write(to: url, options: .completeFileProtection)
        return url
    }

    static func duration(_ data: Data, ext: String) async -> Double {
        guard let url = try? temporary(data, ext: ext) else { return .infinity }
        defer { try? FileManager.default.removeItem(at: url) }
        guard let time = try? await AVURLAsset(url: url).load(.duration) else { return .infinity }
        return time.seconds.isFinite ? time.seconds : .infinity
    }
}

@Observable
final class VoiceRecorder {
    private(set) var recording = false
    private(set) var elapsed: TimeInterval = 0
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var url: URL?

    func start() -> Bool {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            let rec = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 22_050, AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 48_000])
            guard rec.record(forDuration: LetterMedia.maxAudioSeconds) else { return false }
            recorder = rec
            self.url = url
            recording = true
            elapsed = 0
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                guard let self, let rec = self.recorder else { return }
                if rec.isRecording { self.elapsed = rec.currentTime } else { self.recording = false }
            }
            return true
        } catch { return false }
    }

    func stop() -> Data? {
        recorder?.stop()
        timer?.invalidate()
        timer = nil
        recording = false
        recorder = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        guard let url else { return nil }
        defer {
            try? FileManager.default.removeItem(at: url)
            self.url = nil
        }
        guard let data = try? Data(contentsOf: url), !data.isEmpty, data.count <= LetterMedia.maxAudioBytes else { return nil }
        return data
    }
}
