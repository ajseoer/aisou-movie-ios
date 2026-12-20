import SwiftUI
import AVKit
import WebKit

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

    private let episodeColumns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    private var episodes: [Episode] {
        guard let d = detail else { return [] }
        if d.sources.indices.contains(sourceIndex), !d.sources[sourceIndex].episodes.isEmpty {
            return d.sources[sourceIndex].episodes
        }
        return d.episodes
    }

    var body: some View {
        ZStack {
            AisouTheme.bg.ignoresSafeArea()
            if loading {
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
        .task(id: "\(movieId)|\(store.loggedIn)") {
            await load()
        }
    }

    private func content(_ d: MovieDetail) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(AisouTheme.text)
                        .frame(width: 40, height: 40)
                }
                Text(d.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(AisouTheme.text)
                    .lineLimit(1)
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
            }
            .padding(.horizontal, 6)
            .padding(.top, 4)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ZStack(alignment: .bottomLeading) {
                        RemoteImage(url: d.backdrop.isEmpty ? d.poster : d.backdrop)
                            .frame(height: 210)
                            .frame(maxWidth: .infinity)
                            .clipped()
                        LinearGradient(colors: [.clear, AisouTheme.bg.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 120)
                    }
                    .frame(height: 210)
                    .clipped()

                    HStack(alignment: .top, spacing: 12) {
                        RemoteImage(url: d.poster)
                            .frame(width: 104, height: 148)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 5) {
                            Text(d.title)
                                .font(.system(size: 20, weight: .heavy))
                                .foregroundColor(AisouTheme.text)
                            let metaParts: [String?] = [d.year.map { String($0) }, d.area, d.typeName.isEmpty ? d.categoryName : d.typeName]
                            let meta = metaParts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                            if !meta.isEmpty {
                                Text(meta).font(.system(size: 12)).foregroundColor(AisouTheme.muted)
                            }
                            if !d.remarks.isEmpty {
                                Text(d.remarks).font(.system(size: 12)).foregroundColor(AisouTheme.warm)
                            }
                            if let score = d.score, score > 0 {
                                Text("评分 \(String(format: "%.1f", score))")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(AisouTheme.gold)
                            }
                            if let director = d.director, !director.isEmpty {
                                Text("导演：\(director)").font(.system(size: 11)).foregroundColor(AisouTheme.muted).lineLimit(1)
                            }
                            if !d.actors.isEmpty {
                                Text("主演：\(d.actors.prefix(4).joined(separator: " / "))")
                                    .font(.system(size: 11)).foregroundColor(AisouTheme.muted).lineLimit(2)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)

                    if !d.genres.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(d.genres, id: \.self) { g in
                                    Text(g)
                                        .font(.system(size: 11))
                                        .foregroundColor(AisouTheme.muted)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(AisouTheme.surface2)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }

                    let intro = d.content.isEmpty ? d.blurb : d.content
                    if !intro.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("剧情简介").font(.system(size: 15, weight: .bold)).foregroundColor(AisouTheme.text)
                            Text(intro).font(.system(size: 13)).foregroundColor(AisouTheme.muted).lineSpacing(5)
                        }
                        .padding(.horizontal, 16)
                    }

                    if d.locked {
                        VStack(spacing: 8) {
                            Image(systemName: "lock.fill").font(.system(size: 28)).foregroundColor(AisouTheme.gold)
                            Text("会员专享").font(.system(size: 16, weight: .bold)).foregroundColor(AisouTheme.text)
                            Text(d.lockReason ?? "会员专享：请注册并联系管理员开通会员后观看")
                                .font(.system(size: 12)).foregroundColor(AisouTheme.muted).multilineTextAlignment(.center)
                            Button {
                                if store.loggedIn {
                                    Task { await store.refreshMember() }
                                } else {
                                    onNeedLogin()
                                }
                            } label: {
                                Text(store.loggedIn ? "刷新会员信息" : "登录 / 注册后查看会员权益")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 11)
                                    .background(AisouTheme.accent)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 4)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(18)
                        .aisouCard()
                        .padding(.horizontal, 16)
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("播放线路").font(.system(size: 15, weight: .bold)).foregroundColor(AisouTheme.text)
                            if !d.sources.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(d.sources.indices, id: \.self) { idx in
                                            let src = d.sources[idx]
                                            ChipButton(title: src.label.isEmpty ? src.name : src.label, selected: sourceIndex == idx) {
                                                sourceIndex = idx
                                            }
                                        }
                                    }
                                }
                            }
                            if episodes.isEmpty {
                                Text("暂无可播放剧集").font(.system(size: 12)).foregroundColor(AisouTheme.muted)
                            } else {
                                Text("选集（共 \(episodes.count) 集）").font(.system(size: 15, weight: .bold)).foregroundColor(AisouTheme.text)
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
                                Button {
                                    onPlay(d, sourceIndex, 0)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "play.fill")
                                        Text("立即播放 \(episodes.first?.name ?? "")")
                                            .font(.system(size: 15, weight: .bold))
                                    }
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(AisouTheme.accent)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .padding(.top, 4)
                            }
                        }
                        .padding(14)
                        .aisouCard()
                        .padding(.horizontal, 16)
                    }

                    if !d.related.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("相关推荐")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(AisouTheme.text)
                                .padding(.horizontal, 16)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(d.related) { m in
                                        PosterCard(movie: m)
                                            .frame(width: 112)
                                            .onTapGesture { onMovie(m.id) }
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                        .padding(.top, 4)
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
            let (d, _) = try await store.api.detail(id: movieId)
            detail = d
            sourceIndex = 0
            favorite = store.local.isFavorite(movieId)
        } catch {
            self.error = (error as? ApiError)?.message ?? error.localizedDescription
        }
        loading = false
    }
}

struct PlayerView: View {
    @EnvironmentObject var store: AisouStore
    let route: PlayerRoute
    let onBack: () -> Void

    @State private var player = AVPlayer()
    @State private var sourceIndex: Int
    @State private var episodeIndex: Int

    init(route: PlayerRoute, onBack: @escaping () -> Void) {
        self.route = route
        self.onBack = onBack
        let s = route.movie.sources.indices.contains(route.sourceIndex) ? route.sourceIndex : 0
        _sourceIndex = State(initialValue: s)
        _episodeIndex = State(initialValue: route.episodeIndex)
    }

    private var episodes: [Episode] {
        let d = route.movie
        if d.sources.indices.contains(sourceIndex), !d.sources[sourceIndex].episodes.isEmpty {
            return d.sources[sourceIndex].episodes
        }
        return d.episodes
    }

    private var currentEpisode: Episode? {
        episodes.indices.contains(episodeIndex) ? episodes[episodeIndex] : nil
    }

    private var playUrl: String {
        guard let ep = currentEpisode else { return route.movie.playPageURL }
        if ep.isDirect { return ep.url }
        return ep.pageURL.isEmpty ? ep.url : ep.pageURL
    }

    private var isDirect: Bool { currentEpisode?.isDirect == true }

    private let episodeColumns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 40, height: 40)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(route.movie.title)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(currentEpisode?.name ?? "")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .padding(.horizontal, 4)
                .padding(.top, 4)
                .background(Color.black)

                ZStack {
                    Color.black
                    if isDirect && !playUrl.isEmpty {
                        VideoPlayer(player: player)
                    } else if !playUrl.isEmpty {
                        WebContainerView(urlString: playUrl)
                    } else {
                        Text("暂无可用播放地址").font(.system(size: 13)).foregroundColor(AisouTheme.muted)
                    }
                }
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .frame(maxWidth: .infinity)

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(route.movie.title)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(AisouTheme.text)
                        let srcLabel = route.movie.sources.indices.contains(sourceIndex) ? route.movie.sources[sourceIndex].label : ""
                        Text([currentEpisode?.name ?? "", srcLabel, isDirect ? "原生播放" : "网页播放"].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.system(size: 12))
                            .foregroundColor(AisouTheme.muted)

                        if episodes.count > 1 {
                            HStack(spacing: 8) {
                                Button("上一集") {
                                    if episodeIndex > 0 { episodeIndex -= 1 }
                                }
                                .disabled(episodeIndex <= 0)
                                .font(.system(size: 13))
                                .foregroundColor(episodeIndex > 0 ? AisouTheme.text : AisouTheme.faint)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))

                                Button("下一集") {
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

                        if route.movie.sources.count > 1 {
                            Text("切换线路").font(.system(size: 13, weight: .bold)).foregroundColor(AisouTheme.text)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(route.movie.sources.indices, id: \.self) { idx in
                                        let src = route.movie.sources[idx]
                                        ChipButton(title: src.label.isEmpty ? src.name : src.label, selected: sourceIndex == idx) {
                                            sourceIndex = idx
                                            let count = src.episodes.isEmpty ? route.movie.episodes.count : src.episodes.count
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
        .task(id: "\(sourceIndex)|\(episodeIndex)") {
            store.addHistory(route.movie, sourceIndex: sourceIndex, episodeIndex: episodeIndex)
            playCurrent()
        }
        .onDisappear { player.pause() }
    }

    private func playCurrent() {
        guard isDirect, !playUrl.isEmpty, let url = URL(string: playUrl) else {
            player.pause()
            return
        }
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        player.play()
    }
}

struct WebContainerView: UIViewRepresentable {
    let urlString: String

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.scrollView.isScrollEnabled = true
        webView.backgroundColor = .black
        webView.isOpaque = false
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        guard let url = URL(string: urlString) else { return }
        if uiView.url?.absoluteString != urlString {
            uiView.load(URLRequest(url: url))
        }
    }
}
