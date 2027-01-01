import SwiftUI
import AVKit
import AVFoundation
import Combine

struct DetailView: View {
    @EnvironmentObject var store: AisouStore
    let movieId: String
    let onBack: () -> Void
    let onPlay: (MovieDetail, Int, Int) -> Void
    let onMovie: (String) -> Void
    let onNeedLogin: () -> Void
    let onToast: (String) -> Void

    @State private var detail: MovieDetail? = nil
    @State private var loading = true
    @State private var error: String? = nil
    @State private var favorite = false
    @State private var sourceIndex = 0
    @State private var reloadKey = 0
    @State private var synopsisExpanded = false

    private let episodeColumns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
    private let relatedColumns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ZStack {
            AisouTheme.bg.ignoresSafeArea()
            if loading && detail == nil {
                ProgressView().tint(AisouTheme.accent)
            } else if let d = detail {
                content(d)
            } else {
                VStack(spacing: 12) {
                    Text(error ?? "影片不存在").font(.system(size: 14)).foregroundColor(AisouTheme.muted)
                    Button("返回") { onBack() }
                        .buttonStyle(.borderedProminent).tint(AisouTheme.accent)
                }
            }
        }
        .task(id: "\(movieId)|\(store.loggedIn)|\(reloadKey)") {
            await load()
        }
    }

    private func content(_ d: MovieDetail) -> some View {
        let sources = d.playableSources()
        let episodes: [Episode] = sources.indices.contains(sourceIndex) ? sources[sourceIndex].episodes : []
        let lastHistory = store.local.history().first(where: { $0.movieId == d.id })
        let hasResume = lastHistory != nil && lastHistory?.sourceIndex == sourceIndex
        let resumeEpisode: Int = {
            guard hasResume, let h = lastHistory, !episodes.isEmpty else { return 0 }
            return min(max(h.episodeIndex, 0), episodes.count - 1)
        }()
        let synopsis = d.content.isEmpty ? d.blurb : d.content
        return VStack(spacing: 0) {
            HStack(spacing: 4) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(AisouTheme.text)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                Text("影片详情")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(AisouTheme.text)
                Spacer()
                Button {
                    let added = store.toggleFavorite(d.toMovie())
                    favorite = added
                    onToast(added ? "已收藏" : "已取消收藏")
                } label: {
                    Image(systemName: favorite ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(favorite ? AisouTheme.accent : AisouTheme.text)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 6)
            .padding(.top, 4)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ZStack(alignment: .bottom) {
                        RemoteImage(url: d.backdrop.isEmpty ? d.poster : d.backdrop)
                            .frame(height: 190)
                            .frame(maxWidth: .infinity)
                            .clipped()
                        LinearGradient(colors: [.clear, AisouTheme.bg.opacity(0.92)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 110)
                    }
                    .frame(height: 190)
                    .clipped()

                    HStack(alignment: .top, spacing: 14) {
                        RemoteImage(url: d.poster)
                            .frame(width: 104, height: 148)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(d.title)
                                .font(.system(size: 19, weight: .heavy))
                                .foregroundColor(AisouTheme.text)
                            HStack(spacing: 8) {
                                if let score = d.score, score > 0 {
                                    Text("评分 " + String(format: "%.1f", score))
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(AisouTheme.gold)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3)
                                        .background(AisouTheme.gold.opacity(0.16))
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                }
                                if !d.remarks.isEmpty {
                                    Text(d.remarks)
                                        .font(.system(size: 11))
                                        .foregroundColor(AisouTheme.muted)
                                        .lineLimit(1)
                                }
                            }
                            let metaParts: [String?] = [d.typeName.isEmpty ? d.categoryName : d.typeName, d.year.map { String($0) }, d.area, d.language]
                            let meta = metaParts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                            if !meta.isEmpty {
                                Text(meta).font(.system(size: 12)).foregroundColor(AisouTheme.muted).lineLimit(2)
                            }
                            let updated = aisouFormatDate(d.updatedAt)
                            if !updated.isEmpty {
                                Text("更新：\(updated)").font(.system(size: 11)).foregroundColor(AisouTheme.faint)
                            }
                            if !d.genres.isEmpty {
                                Text(d.genres.prefix(5).joined(separator: " · "))
                                    .font(.system(size: 11))
                                    .foregroundColor(AisouTheme.faint)
                                    .lineLimit(2)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)

                    if d.locked {
                        VStack(spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "lock.fill").foregroundColor(AisouTheme.gold)
                                Text("会员专享影片").font(.system(size: 15, weight: .bold)).foregroundColor(AisouTheme.text)
                            }
                            Text(d.lockReason ?? "会员专享：请注册并联系管理员开通会员后观看")
                                .font(.system(size: 12)).foregroundColor(AisouTheme.muted).multilineTextAlignment(.center)
                            if store.loggedIn {
                                Text("当前账号：\(store.member?.account ?? "") · 开通会员后点击刷新")
                                    .font(.system(size: 11)).foregroundColor(AisouTheme.faint)
                            }
                            Button {
                                if store.loggedIn {
                                    Task {
                                        await store.refreshMember()
                                        reloadKey += 1
                                    }
                                } else {
                                    onNeedLogin()
                                }
                            } label: {
                                Text(store.loggedIn ? "刷新会员状态" : "登录 / 注册")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(AisouTheme.accent)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 4)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(14)
                        .aisouCard()
                        .padding(.horizontal, 16)
                    } else if sources.isEmpty {
                        Text("该影片暂无可用的原生播放线路")
                            .font(.system(size: 13))
                            .foregroundColor(AisouTheme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .aisouCard()
                            .padding(.horizontal, 16)
                    } else {
                        let resumeName = episodes.indices.contains(resumeEpisode) ? episodes[resumeEpisode].name : ""
                        let playLabel = hasResume ? (resumeName.isEmpty ? "继续播放" : "继续播放 \(resumeName)") : "立即播放"
                        VStack(spacing: 10) {
                            Button {
                                onPlay(d, sourceIndex, resumeEpisode)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "play.fill")
                                    Text(playLabel).font(.system(size: 15, weight: .bold))
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(AisouTheme.accent)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            Button {
                                let added = store.toggleFavorite(d.toMovie())
                                favorite = added
                                onToast(added ? "已收藏" : "已取消收藏")
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: favorite ? "bookmark.fill" : "bookmark")
                                    Text(favorite ? "已收藏" : "收藏影片").font(.system(size: 13, weight: .medium))
                                }
                                .foregroundColor(favorite ? AisouTheme.accent : AisouTheme.text)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 16)
                    }

                    if !synopsis.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("剧情简介").font(.system(size: 15, weight: .bold)).foregroundColor(AisouTheme.text)
                            Text(synopsis)
                                .font(.system(size: 13))
                                .foregroundColor(AisouTheme.muted)
                                .lineSpacing(5)
                                .lineLimit(synopsisExpanded ? nil : 4)
                            if synopsis.count > 90 {
                                Button {
                                    synopsisExpanded.toggle()
                                } label: {
                                    Text(synopsisExpanded ? "收起" : "展开全部")
                                        .font(.system(size: 12))
                                        .foregroundColor(AisouTheme.accent)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    if (d.director != nil && !(d.director ?? "").isEmpty) || !d.actors.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            if let director = d.director, !director.isEmpty {
                                Text("导演：\(director)").font(.system(size: 12)).foregroundColor(AisouTheme.muted)
                            }
                            if !d.actors.isEmpty {
                                Text("主演：\(d.actors.joined(separator: " / "))")
                                    .font(.system(size: 12))
                                    .foregroundColor(AisouTheme.muted)
                                    .lineSpacing(4)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .aisouCard()
                        .padding(.horizontal, 16)
                    }

                    if !d.locked && !sources.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("播放线路").font(.system(size: 15, weight: .bold)).foregroundColor(AisouTheme.text)
                                Spacer()
                                Text("\(sources.count) 条原生线路").font(.system(size: 11)).foregroundColor(AisouTheme.faint)
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(sources.indices, id: \.self) { idx in
                                        let src = sources[idx]
                                        ChipButton(title: src.label.isEmpty ? src.name : src.label, selected: sourceIndex == idx) {
                                            sourceIndex = idx
                                        }
                                    }
                                }
                            }
                            Text("选集（共 \(episodes.count) 集）")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(AisouTheme.text)
                                .padding(.top, 4)
                            LazyVGrid(columns: episodeColumns, spacing: 8) {
                                ForEach(episodes.indices, id: \.self) { idx in
                                    let ep = episodes[idx]
                                    Button {
                                        onPlay(d, sourceIndex, idx)
                                    } label: {
                                        Text(ep.name)
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundColor(AisouTheme.text)
                                            .lineLimit(1)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 9)
                                            .background(AisouTheme.surface2)
                                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
                                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(14)
                        .aisouCard()
                        .padding(.horizontal, 16)
                    }

                    if !d.related.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("猜你喜欢")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(AisouTheme.text)
                            LazyVGrid(columns: relatedColumns, spacing: 12) {
                                ForEach(d.related) { m in
                                    PosterCard(movie: m)
                                        .onTapGesture { onMovie(m.id) }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    Spacer(minLength: 24)
                }
            }
        }
    }

    private func load() async {
        loading = true
        error = nil
        do {
            let (d, member) = try await store.api.detail(id: movieId)
            detail = d
            if let member = member {
                store.member = member
                store.loggedIn = true
            }
            let sources = d.playableSources()
            if let h = store.local.history().first(where: { $0.movieId == movieId }), sources.indices.contains(h.sourceIndex) {
                sourceIndex = h.sourceIndex
            } else {
                sourceIndex = 0
            }
            favorite = store.local.isFavorite(movieId)
        } catch {
            self.error = (error as? ApiError)?.message ?? error.localizedDescription
        }
        loading = false
    }
}

struct PlayerView: View {
    @EnvironmentObject var store: AisouStore
    @Environment(\.scenePhase) private var scenePhase
    let route: PlayerRoute
    let onBack: () -> Void

    @AppStorage("aisou_skip_intro") private var skipIntro = true
    @AppStorage("aisou_skip_outro") private var skipOutro = true
    @AppStorage("aisou_intro_seconds") private var introSeconds = 90
    @AppStorage("aisou_outro_seconds") private var outroSeconds = 60
    @AppStorage("aisou_fullscreen_fill") private var fullscreenFill = true

    @State private var player = AVPlayer()
    @State private var sourceIndex: Int
    @State private var episodeIndex: Int
    @State private var isPlaying = false
    @State private var isLoading = false
    @State private var isBuffering = false
    @State private var currentTime: Double = 0
    @State private var duration: Double = 0
    @State private var scrubTime: Double? = nil
    @State private var controlsVisible = true
    @State private var showSettings = false
    @State private var isFullscreen = false
    @State private var hudText: String? = nil
    @State private var hudToken = 0
    @State private var lastInteraction = Date()
    @State private var dragMode = 0
    @State private var dragStartTime: Double = 0
    @State private var dragStartBrightness: CGFloat = 0.5
    @State private var dragStartX: CGFloat = 0
    @State private var dragStartVolume: Float = 1
    @State private var dragTargetTime: Double = 0
    @State private var introHandled = false
    @State private var outroHandled = false
    @State private var endHandled = false
    @State private var playerError: String? = nil
    @State private var originalScreenBrightness: CGFloat? = nil
    @State private var pendingResume: Double = 0
    @State private var resumeApplied = false
    @State private var lastProgressSave = Date.distantPast

    private let timer = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()
    private let episodeColumns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    init(route: PlayerRoute, onBack: @escaping () -> Void) {
        self.route = route
        self.onBack = onBack
        let sources = route.movie.playableSources()
        let s = sources.indices.contains(route.sourceIndex) ? route.sourceIndex : 0
        let count = sources.indices.contains(s) ? max(sources[s].episodes.count, 1) : 1
        _sourceIndex = State(initialValue: s)
        _episodeIndex = State(initialValue: min(max(route.episodeIndex, 0), count - 1))
    }

    private var playSources: [Source] {
        route.movie.playableSources()
    }

    private var episodes: [Episode] {
        let sources = playSources
        if sources.indices.contains(sourceIndex), !sources[sourceIndex].episodes.isEmpty {
            return sources[sourceIndex].episodes
        }
        return []
    }

    private var currentEpisode: Episode? {
        episodes.indices.contains(episodeIndex) ? episodes[episodeIndex] : nil
    }

    private var playUrl: String {
        guard let ep = currentEpisode, ep.isDirect else { return "" }
        return ep.url
    }

    private var isDirect: Bool { currentEpisode?.isDirect == true && !playUrl.isEmpty }

    private var showVideoLoading: Bool { isDirect && (isLoading || isBuffering) }

    var body: some View {
        ZStack {
            AisouTheme.surface.ignoresSafeArea()

            if isFullscreen {
                videoStage
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Button(action: onBack) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(AisouTheme.text)
                                .frame(width: 40, height: 40)
                        }
                        .buttonStyle(.plain)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(route.movie.title)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(AisouTheme.text)
                                .lineLimit(1)
                            Text(currentEpisode?.name ?? "")
                                .font(.system(size: 11))
                                .foregroundColor(AisouTheme.muted)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
                    .background(AisouTheme.surface)

                    videoStage
                        .aspectRatio(16.0 / 9.0, contentMode: .fit)
                        .frame(maxWidth: .infinity)

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(route.movie.title)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(AisouTheme.text)
                        let srcLabel = playSources.indices.contains(sourceIndex) ? playSources[sourceIndex].label : ""
                        Text([currentEpisode?.name ?? "", srcLabel, isDirect ? "原生播放" : "暂无原生线路"].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.system(size: 12))
                            .foregroundColor(AisouTheme.muted)

                        if episodes.count > 1 {
                            HStack(spacing: 8) {
                                Button("上一集") {
                                    saveProgressNow()
                                    if episodeIndex > 0 { episodeIndex -= 1 }
                                }
                                .disabled(episodeIndex <= 0)
                                .font(.system(size: 13))
                                .foregroundColor(episodeIndex > 0 ? AisouTheme.text : AisouTheme.faint)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))

                                Button("下一集") {
                                    saveProgressNow()
                                    if episodeIndex < episodes.count - 1 { episodeIndex += 1 }
                                }
                                .disabled(episodeIndex >= episodes.count - 1)
                                .font(.system(size: 13))
                                .foregroundColor(episodeIndex < episodes.count - 1 ? AisouTheme.text : AisouTheme.faint)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }

                        if playSources.count > 1 {
                            Text("切换线路").font(.system(size: 13, weight: .bold)).foregroundColor(AisouTheme.text)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(playSources.indices, id: \.self) { idx in
                                        let src = playSources[idx]
                                        ChipButton(title: src.label.isEmpty ? src.name : src.label, selected: sourceIndex == idx) {
                                            sourceIndex = idx
                                            let count = max(src.episodes.count, 1)
                                            episodeIndex = min(episodeIndex, max(0, count - 1))
                                        }
                                    }
                                }
                            }
                        }

                        Text("选集").font(.system(size: 15, weight: .bold)).foregroundColor(AisouTheme.text)
                        LazyVGrid(columns: episodeColumns, spacing: 8) {
                            ForEach(episodes.indices, id: \.self) { idx in
                                let ep = episodes[idx]
                                Button {
                                    saveProgressNow()
                                    episodeIndex = idx
                                } label: {
                                    Text(ep.name)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(idx == episodeIndex ? .white : AisouTheme.text)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(idx == episodeIndex ? AisouTheme.accent : AisouTheme.surface2)
                                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(idx == episodeIndex ? Color.clear : AisouTheme.line, lineWidth: 1))
                                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(14)
                }
                }
            }
        }
        .statusBarHidden(isFullscreen)
        .persistentSystemOverlays(isFullscreen ? .hidden : .automatic)
        .onAppear {
            originalScreenBrightness = UIScreen.main.brightness
            player.allowsExternalPlayback = true
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try? AVAudioSession.sharedInstance().setActive(true)
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active {
                saveProgressNow()
                player.pause()
                isPlaying = false
            }
        }
        .onDisappear {
            if isFullscreen {
                isFullscreen = false
                applyOrientation(landscape: false)
            }
            saveProgressNow()
            player.pause()
            if let brightness = originalScreenBrightness {
                UIScreen.main.brightness = brightness
            }
        }
        .onReceive(timer) { _ in
            syncPlayerState()
        }
        .task(id: "\(sourceIndex)|\(episodeIndex)") {
            let prev = store.local.history().first {
                $0.movieId == route.movie.id && $0.sourceIndex == sourceIndex && $0.episodeIndex == episodeIndex
            }
            store.addHistory(route.movie, sourceIndex: sourceIndex, episodeIndex: episodeIndex)
            pendingResume = prev?.position ?? 0
            resumeApplied = false
            controlsVisible = true
            lastInteraction = Date()
            playCurrent()
        }
        .sheet(isPresented: $showSettings) {
            PlayerSettingsSheet(
                skipIntro: $skipIntro,
                skipOutro: $skipOutro,
                introSeconds: $introSeconds,
                outroSeconds: $outroSeconds,
                fullscreenFill: $fullscreenFill
            )
            .presentationDetents([.medium, .large])
        }
    }

    private var videoStage: some View {
        ZStack {
            Color.black
            if isDirect && !playUrl.isEmpty {
                PlayerLayerView(player: player, fillScreen: isFullscreen && fullscreenFill)
            } else {
                VStack(spacing: 6) {
                    Text("该剧集暂无原生播放线路").font(.system(size: 13)).foregroundColor(Color.white.opacity(0.82))
                    if episodes.count > 1 {
                        Text("请切换其他剧集或线路").font(.system(size: 11)).foregroundColor(Color.white.opacity(0.65))
                    }
                }
            }

            if isDirect && !playUrl.isEmpty {
                gestureLayer
                if controlsVisible || !isPlaying {
                    controlsLayer
                }
                if let text = hudText {
                    hudView(text)
                }
                if let err = playerError {
                    Text(err)
                        .font(.system(size: 12))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.72))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }

            fixedPlayerActions
        }
        .background(Color.black)
        .clipped()
    }

    private var windowSafeAreaInsets: UIEdgeInsets {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow })?.safeAreaInsets ?? .zero
    }

    private var fixedPlayerActions: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle().fill(Color.black.opacity(0.5)).frame(width: 36, height: 36)
                AirPlayRoutePicker().frame(width: 36, height: 36)
            }
            Button {
                toggleFullscreen()
                controlsVisible = true
                lastInteraction = Date()
            } label: {
                Image(systemName: isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.black.opacity(0.5))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            Button {
                showSettings = true
                lastInteraction = Date()
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.black.opacity(0.5))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.trailing, (isFullscreen ? windowSafeAreaInsets.right : 0) + 8)
        .padding(.bottom, (isFullscreen ? windowSafeAreaInsets.bottom : 0) + 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }

    private var gestureLayer: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        controlsVisible.toggle()
                    }
                    lastInteraction = Date()
                }
                .gesture(
                    DragGesture(minimumDistance: 12, coordinateSpace: .local)
                        .onChanged { value in handleDragChanged(value, in: geo.size) }
                        .onEnded { value in handleDragEnded(value, in: geo.size) }
                )
        }
    }

    private var controlsLayer: some View {
        ZStack {
            Color.black.opacity(0.22)
            if showVideoLoading {
                VStack(spacing: 8) {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(1.15)
                    Text("加载中…")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.9))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .background(Color.black.opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .allowsHitTesting(false)
            } else {
                Button {
                    togglePlay()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 56, height: 56)
                        .background(Color.black.opacity(0.5))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }

            VStack {
                Spacer()
                HStack(spacing: 8) {
                    Text(formatTime(scrubTime ?? currentTime))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white)
                        .monospacedDigit()
                    Slider(
                        value: Binding(
                            get: { min(max(scrubTime ?? currentTime, 0), max(duration, 1)) },
                            set: { scrubTime = $0 }
                        ),
                        in: 0...max(duration, 1),
                        onEditingChanged: { editing in
                            lastInteraction = Date()
                            if !editing {
                                if let target = scrubTime { seek(to: target) }
                                scrubTime = nil
                            }
                        }
                    )
                    .tint(AisouTheme.accent)
                    Text(formatTime(duration))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white)
                        .monospacedDigit()
                }
                .padding(.leading, (isFullscreen ? windowSafeAreaInsets.left : 0) + 10)
                .padding(.trailing, 124 + (isFullscreen ? windowSafeAreaInsets.right : 0))
                .padding(.bottom, (isFullscreen ? windowSafeAreaInsets.bottom : 0) + 6)
            }
        }
    }

    private func hudView(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Color.black.opacity(0.68))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func showHud(_ text: String, autoHide: Bool = true) {
        hudText = text
        hudToken += 1
        let token = hudToken
        if autoHide {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if hudToken == token {
                    hudText = nil
                }
            }
        }
    }

    private func handleDragChanged(_ value: DragGesture.Value, in size: CGSize) {
        let tx = value.translation.width
        let ty = value.translation.height
        if dragMode == 0 {
            dragStartTime = currentTime
            dragStartBrightness = UIScreen.main.brightness
            dragStartX = value.startLocation.x
            dragStartVolume = player.volume
            dragMode = abs(tx) >= abs(ty) ? 1 : 2
        }
        if dragMode == 1 {
            let delta = Double(tx / max(size.width, 1)) * 120.0
            let target = min(max(dragStartTime + delta, 0), max(duration, 0))
            dragTargetTime = target
            let deltaSeconds = Int((target - dragStartTime).rounded())
            let prefix = deltaSeconds >= 0 ? "快进 +\(deltaSeconds)s" : "快退 \(deltaSeconds)s"
            showHud("\(prefix)\n\(formatTime(target)) / \(formatTime(duration))")
        } else if dragStartX < size.width / 2 {
            let delta = Double(-ty / max(size.height, 1))
            let brightness = min(max(dragStartBrightness + CGFloat(delta), 0.02), 1.0)
            UIScreen.main.brightness = brightness
            showHud("亮度 \(Int((brightness * 100).rounded()))%")
        } else {
            let delta = Float(-ty / max(size.height, 1))
            let volume = min(max(dragStartVolume + delta, 0), 1)
            player.volume = volume
            showHud("音量 \(Int((volume * 100).rounded()))%")
        }
        lastInteraction = Date()
    }

    private func handleDragEnded(_ value: DragGesture.Value, in size: CGSize) {
        if dragMode == 1 {
            let target = dragTargetTime
            seek(to: target)
            showHud("已跳转至 \(formatTime(target))")
        }
        dragMode = 0
        lastInteraction = Date()
    }

    private func toggleFullscreen() {
        let next = !isFullscreen
        isFullscreen = next
        controlsVisible = true
        lastInteraction = Date()
        applyOrientation(landscape: next)
    }

    private func applyOrientation(landscape: Bool) {
        let mask: UIInterfaceOrientationMask = landscape ? .landscape : .portrait
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        guard let windowScene = scene else { return }
        windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
        windowScene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }

    private func togglePlay() {
        controlsVisible = true
        lastInteraction = Date()
        if isPlaying {
            saveProgressNow()
            player.pause()
            isPlaying = false
        } else {
            if player.currentItem == nil || (duration > 0 && currentTime >= duration - 0.5) {
                pendingResume = 0
                playCurrent()
            } else {
                player.play()
                isPlaying = true
            }
        }
    }

    private func playCurrent() {
        guard isDirect, !playUrl.isEmpty, let url = URL(string: playUrl) else {
            player.pause()
            isPlaying = false
            isLoading = false
            isBuffering = false
            return
        }
        introHandled = false
        outroHandled = false
        endHandled = false
        currentTime = 0
        duration = 0
        scrubTime = nil
        playerError = nil
        isLoading = true
        isBuffering = false
        resumeApplied = false
        lastProgressSave = Date.distantPast
        player.allowsExternalPlayback = true
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        player.play()
        isPlaying = true
    }

    private func saveProgressNow() {
        guard isDirect else { return }
        var pos = currentTime
        if !pos.isFinite || pos <= 0 {
            let t = player.currentTime().seconds
            pos = t.isFinite ? max(0, t) : 0
        }
        guard pos > 0 else { return }
        var dur = duration
        if (!dur.isFinite || dur <= 0), let item = player.currentItem {
            let d = item.duration.seconds
            dur = d.isFinite ? max(0, d) : 0
        }
        store.updateHistoryProgress(movieId: route.movie.id, sourceIndex: sourceIndex, episodeIndex: episodeIndex,
                                    position: pos, duration: dur.isFinite ? dur : 0)
        lastProgressSave = Date()
    }

    private func seek(to seconds: Double) {
        guard seconds.isFinite else { return }
        let upper = duration > 0 ? duration : seconds
        let clamped = min(max(seconds, 0), upper)
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = clamped
    }

    private func syncPlayerState() {
        guard isDirect else { return }
        let t = player.currentTime().seconds
        if t.isFinite {
            let positive = max(0, t)
            if abs(positive - currentTime) > 0.05 { currentTime = positive }
        }
        if let item = player.currentItem {
            let d = item.duration.seconds
            if d.isFinite && d > 0 && abs(d - duration) > 0.2 {
                duration = d
            }
            if let err = item.error {
                playerError = "播放失败：\(err.localizedDescription)"
                isLoading = false
                isBuffering = false
            } else if item.status == .failed {
                isLoading = false
                isBuffering = false
            } else if item.status == .readyToPlay && player.timeControlStatus == .playing {
                isLoading = false
            }
            if item.status == .readyToPlay && !resumeApplied {
                let d = item.duration.seconds
                if pendingResume > 3, d.isFinite, d > 0, pendingResume < d - 3 {
                    seek(to: pendingResume)
                    showHud("已从 \(formatTime(pendingResume)) 继续播放")
                }
                resumeApplied = true
            }
        }
        if currentTime > 0, Date().timeIntervalSince(lastProgressSave) >= 2 {
            store.updateHistoryProgress(movieId: route.movie.id, sourceIndex: sourceIndex, episodeIndex: episodeIndex,
                                        position: currentTime, duration: duration)
            lastProgressSave = Date()
        }
        let playing = player.timeControlStatus == .playing
        if isPlaying != playing { isPlaying = playing }
        let waiting = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
        if playing {
            isLoading = false
            if isBuffering { isBuffering = false }
        } else if waiting {
            isBuffering = true
        } else if player.timeControlStatus == .paused && !isLoading {
            isBuffering = false
        }

        handleAutoSkip()

        if !endHandled, duration > 1, currentTime >= duration - 0.35, !playing {
            endHandled = true
            if episodeIndex < episodes.count - 1 {
                saveProgressNow()
                episodeIndex += 1
            } else {
                controlsVisible = true
            }
        }
        if controlsVisible && isPlaying && Date().timeIntervalSince(lastInteraction) > 3.5 {
            controlsVisible = false
        }
    }

    private func handleAutoSkip() {
        guard isDirect, duration > 1 else { return }
        if skipIntro && !introHandled {
            let intro = Double(introSeconds)
            if intro > 0 && intro < duration - 5 && duration > intro * 2 {
                if currentTime < intro - 0.5 {
                    seek(to: intro)
                }
                introHandled = true
            } else {
                introHandled = true
            }
        }
        if skipOutro && !outroHandled {
            let outro = Double(outroSeconds)
            if outro > 0 && outro < duration && duration > outro * 2 {
                if currentTime >= duration - outro {
                    outroHandled = true
                    if episodeIndex < episodes.count - 1 {
                        saveProgressNow()
                        episodeIndex += 1
                    } else {
                        seek(to: max(duration - 0.3, 0))
                    }
                }
            }
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds > 0 else { return "00:00" }
        let total = Int(seconds)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}

struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    let fillScreen: Bool

    func makeUIView(context: Context) -> AisouPlayerLayerView {
        let view = AisouPlayerLayerView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        applyGravity(to: view)
        return view
    }

    func updateUIView(_ uiView: AisouPlayerLayerView, context: Context) {
        uiView.playerLayer.player = player
        applyGravity(to: uiView)
    }

    private func applyGravity(to view: AisouPlayerLayerView) {
        let gravity: AVLayerVideoGravity = fillScreen ? .resizeAspectFill : .resizeAspect
        if view.playerLayer.videoGravity != gravity {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            view.playerLayer.videoGravity = gravity
            CATransaction.commit()
        }
    }
}

final class AisouPlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct AirPlayRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = UIColor(red: 1.0, green: 0.30, blue: 0.30, alpha: 1.0)
        view.prioritizesVideoDevices = true
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

struct PlayerSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var skipIntro: Bool
    @Binding var skipOutro: Bool
    @Binding var introSeconds: Int
    @Binding var outroSeconds: Int
    @Binding var fullscreenFill: Bool

    var body: some View {
        ZStack {
            AisouTheme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("播放设置")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(AisouTheme.text)
                        Spacer()
                        Button("完成") { dismiss() }
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(AisouTheme.accent)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $fullscreenFill) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("全屏铺满屏幕")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(AisouTheme.text)
                                Text("按当前手机屏幕比例等比铺满，关闭后保持视频原始比例")
                                    .font(.system(size: 11))
                                    .foregroundColor(AisouTheme.muted)
                            }
                        }
                        .tint(AisouTheme.accent)
                        Divider().background(AisouTheme.line)
                        Toggle(isOn: $skipIntro) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("跳过片头")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(AisouTheme.text)
                                Text("从片头时长结束后开始播放")
                                    .font(.system(size: 11))
                                    .foregroundColor(AisouTheme.muted)
                            }
                        }
                        .tint(AisouTheme.accent)
                        if skipIntro {
                            Stepper(value: $introSeconds, in: 10...600, step: 10) {
                                Text("片头时长：\(introSeconds) 秒")
                                    .font(.system(size: 13))
                                    .foregroundColor(AisouTheme.text)
                            }
                            .tint(AisouTheme.accent)
                        }
                        Divider().background(AisouTheme.line)
                        Toggle(isOn: $skipOutro) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("跳过片尾")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(AisouTheme.text)
                                Text("自动跳过片尾并播放下一集")
                                    .font(.system(size: 11))
                                    .foregroundColor(AisouTheme.muted)
                            }
                        }
                        .tint(AisouTheme.accent)
                        if skipOutro {
                            Stepper(value: $outroSeconds, in: 10...600, step: 10) {
                                Text("片尾时长：\(outroSeconds) 秒")
                                    .font(.system(size: 13))
                                    .foregroundColor(AisouTheme.text)
                            }
                            .tint(AisouTheme.accent)
                        }
                    }
                    .padding(14)
                    .aisouCard()

                    VStack(alignment: .leading, spacing: 6) {
                        Text("手势操作")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(AisouTheme.text)
                        Text("左右滑动画面：快进 / 快退\n上下滑动画面：调节屏幕亮度\n点击画面：显示 / 隐藏控制栏")
                            .font(.system(size: 12))
                            .foregroundColor(AisouTheme.muted)
                            .lineSpacing(4)
                    }
                    .padding(14)
                    .aisouCard()
                }
                .padding(16)
            }
        }
        .preferredColorScheme(.light)
    }
}
