import SwiftUI
import UIKit

struct AisouRootView: View {
    @EnvironmentObject var store: AisouStore
    @State private var tab = 0
    @State private var browseCategory = "all"
    @State private var detailId: String? = nil
    @State private var playerRoute: PlayerRoute? = nil
    @State private var showAuth = false

    var body: some View {
        ZStack {
            AisouTheme.bg.ignoresSafeArea()

            if let route = playerRoute {
                PlayerView(route: route, onBack: { playerRoute = nil })
            } else if let id = detailId {
                DetailView(
                    movieId: id,
                    onBack: { detailId = nil },
                    onPlay: { detail, si, ei in
                        store.addHistory(detail, sourceIndex: si, episodeIndex: ei)
                        playerRoute = PlayerRoute(movie: detail, sourceIndex: si, episodeIndex: ei)
                    },
                    onMovie: { detailId = $0 },
                    onNeedLogin: { showAuth = true },
                    onToast: { store.showToast($0) }
                )
            } else {
                TabView(selection: $tab) {
                    HomeView(onMovie: { detailId = $0 }, onCategory: { key in
                        browseCategory = key
                        tab = 1
                    })
                        .tabItem { Label("首页", systemImage: "house.fill") }
                        .tag(0)
                    BrowseView(category: $browseCategory, onMovie: { detailId = $0 })
                        .tabItem { Label("分类", systemImage: "square.grid.2x2.fill") }
                        .tag(1)
                    SearchView(onMovie: { detailId = $0 })
                        .tabItem { Label("搜索", systemImage: "magnifyingglass") }
                        .tag(2)
                    LibraryView(onMovie: { detailId = $0 })
                        .tabItem { Label("收藏", systemImage: "bookmark.fill") }
                        .tag(3)
                    ProfileView(onLogin: { showAuth = true }, onLibrary: { tab = 3 })
                        .tabItem { Label("我的", systemImage: "person.fill") }
                        .tag(4)
                }
                .tint(AisouTheme.accent)
                .onAppear {
                    let appearance = UITabBarAppearance()
                    appearance.configureWithOpaqueBackground()
                    appearance.backgroundColor = UIColor(AisouTheme.surface)
                    UITabBar.appearance().standardAppearance = appearance
                    UITabBar.appearance().scrollEdgeAppearance = appearance
                }
            }

            if let toast = store.toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 13))
                        .foregroundColor(AisouTheme.text)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color(hex: 0x2A2F3A).opacity(0.96))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding(.bottom, (detailId == nil && playerRoute == nil) ? 78 : 30)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $showAuth) {
            AuthView()
                .environmentObject(store)
                .presentationDetents([.medium, .large])
        }
        .task {
            await store.bootstrap()
            let info = await AppUpdate.fetch()
            _ = AppUpdate.evaluate(info)
        }
        .onChange(of: tab) { newValue in
            if newValue == 3 { store.reloadLocal() }
        }
    }
}

// MARK: - Home

struct HomeView: View {
    @EnvironmentObject var store: AisouStore
    let onMovie: (String) -> Void
    let onCategory: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("爱搜影视")
                            .font(.system(size: 24, weight: .heavy))
                            .foregroundColor(AisouTheme.text)
                        Text("最新电影 · 热播剧集 · 动漫综艺")
                            .font(.system(size: 11))
                            .foregroundColor(AisouTheme.muted)
                    }
                    Spacer()
                    Button {
                        Task { await store.loadHome() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(AisouTheme.text)
                            .frame(width: 38, height: 38)
                            .background(AisouTheme.surface)
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 12)

                if store.homeLoading && store.home == nil {
                    ProgressView().tint(AisouTheme.accent)
                        .frame(maxWidth: .infinity, minHeight: 320)
                } else if let err = store.homeError, store.home == nil {
                    VStack(spacing: 12) {
                        Text("加载失败：\(err)")
                            .font(.system(size: 13))
                            .foregroundColor(AisouTheme.muted)
                        Button("重新加载") { Task { await store.loadHome() } }
                            .buttonStyle(.borderedProminent)
                            .tint(AisouTheme.accent)
                    }
                    .frame(maxWidth: .infinity, minHeight: 320)
                } else if let home = store.home {
                    if !home.featured.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(home.featured) { m in
                                    FeaturedCard(movie: m) { onMovie(m.id) }
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(home.categories) { c in
                                Button {
                                    onCategory(c.key)
                                } label: {
                                    Text(c.name)
                                        .font(.system(size: 13))
                                        .foregroundColor(AisouTheme.text)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(AisouTheme.surface2)
                                        .overlay(Capsule().stroke(AisouTheme.line, lineWidth: 1))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.top, 14)

                    ForEach(home.sections) { section in
                        HomeSectionView(section: section, onMovie: onMovie)
                    }
                }
                Spacer(minLength: 24)
            }
        }
        .background(AisouTheme.bg)
    }
}

private struct FeaturedCard: View {
    let movie: Movie
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(url: movie.backdrop.isEmpty ? movie.poster : movie.backdrop)
                    .frame(width: 280, height: 170)
                    .clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.55), .black.opacity(0.92)], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        if let score = movie.score, score > 0 {
                            Text(String(format: "%.1f", score))
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(AisouTheme.gold)
                        }
                        Text(movie.typeName.isEmpty ? movie.categoryName : movie.typeName)
                            .font(.system(size: 11))
                            .foregroundColor(AisouTheme.muted)
                    }
                    Text(movie.title)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    if !movie.remarks.isEmpty {
                        Text(movie.remarks)
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.8))
                            .lineLimit(1)
                    }
                }
                .padding(14)
            }
            .frame(width: 280, height: 170)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(alignment: .topLeading) {
                if !movie.badge.isEmpty {
                    Text(movie.badge)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(AisouTheme.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .padding(10)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

private struct HomeSectionView: View {
    let section: HomeSection
    let onMovie: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(section.title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(AisouTheme.text)
                    if !section.subtitle.isEmpty {
                        Text(section.subtitle)
                            .font(.system(size: 11))
                            .foregroundColor(AisouTheme.muted)
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 16)

            if section.style == "wide" {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(section.items) { m in
                            WideCard(movie: m) { onMovie(m.id) }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(section.items) { m in
                            PosterCard(movie: m)
                                .frame(width: 112)
                                .onTapGesture { onMovie(m.id) }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
        .padding(.top, 20)
    }
}

struct PosterCard: View {
    let movie: Movie

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                RemoteImage(url: movie.poster)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(0.68, contentMode: .fit)
                    .clipped()
                VStack {
                    HStack {
                        if let score = movie.score, score > 0 {
                            Text(String(format: "%.1f", score))
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(AisouTheme.gold)
                        }
                        Spacer()
                    }
                    Spacer()
                    HStack {
                        Spacer()
                        if !movie.remarks.isEmpty {
                            Text(movie.remarks)
                                .font(.system(size: 9))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.black.opacity(0.72))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                    }
                }
                .padding(6)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Text(movie.title)
                .font(.system(size: 12))
                .foregroundColor(AisouTheme.text)
                .lineLimit(1)
                .padding(.top, 6)
            Text(movie.typeName.isEmpty ? (movie.year.map { String($0) } ?? "") : movie.typeName)
                .font(.system(size: 10))
                .foregroundColor(AisouTheme.muted)
                .lineLimit(1)
        }
    }
}

private struct WideCard: View {
    let movie: Movie
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .bottomLeading) {
                    RemoteImage(url: movie.backdrop.isEmpty ? movie.poster : movie.backdrop)
                        .frame(width: 210, height: 118)
                        .clipped()
                    if !movie.badge.isEmpty {
                        Text(movie.badge)
                            .font(.system(size: 9))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.72))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .padding(6)
                    }
                }
                .frame(width: 210, height: 118)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text(movie.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(AisouTheme.text)
                    .lineLimit(1)
            }
            .frame(width: 210, alignment: .leading)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Browse

struct BrowseView: View {
    @EnvironmentObject var store: AisouStore
    @Binding var category: String
    let onMovie: (String) -> Void

    @State private var sort = "time"
    @State private var items: [Movie] = []
    @State private var page = 1
    @State private var hasMore = false
    @State private var loading = false
    @State private var error: String? = nil
    @State private var loadToken = UUID()

    private let sorts: [(String, String)] = [("time", "最新"), ("hits", "最热"), ("score", "高分")]
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    private var categories: [Category] {
        let defaults = [
            Category(key: "all", name: "全部"),
            Category(key: "movie", name: "电影"),
            Category(key: "series", name: "剧集"),
            Category(key: "variety", name: "综艺"),
            Category(key: "anime", name: "动漫"),
            Category(key: "short", name: "短剧")
        ]
        let cats = store.home?.categories ?? []
        if cats.isEmpty { return defaults }
        return cats.contains(where: { $0.key == "all" }) ? cats : [Category(key: "all", name: "全部")] + cats
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("分类浏览")
                    .font(.system(size: 24, weight: .heavy))
                    .foregroundColor(AisouTheme.text)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(categories) { c in
                            ChipButton(title: c.name, selected: category == c.key) { category = c.key }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(sorts.indices, id: \.self) { idx in
                            let s = sorts[idx]
                            ChipButton(title: s.1, selected: sort == s.0) { sort = s.0 }
                        }
                    }
                    .padding(.horizontal, 16)
                }

                if loading && items.isEmpty {
                    ProgressView().tint(AisouTheme.accent)
                        .frame(maxWidth: .infinity, minHeight: 260)
                } else if let err = error, items.isEmpty {
                    VStack(spacing: 10) {
                        Text("加载失败：\(err)").font(.system(size: 13)).foregroundColor(AisouTheme.muted)
                        Button("重试") { Task { await load(reset: true) } }
                            .buttonStyle(.borderedProminent).tint(AisouTheme.accent)
                    }
                    .frame(maxWidth: .infinity, minHeight: 260)
                } else {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(items) { m in
                            PosterCard(movie: m).onTapGesture { onMovie(m.id) }
                        }
                    }
                    .padding(.horizontal, 16)

                    if hasMore {
                        Button {
                            Task { await load(reset: false) }
                        } label: {
                            HStack(spacing: 6) {
                                if loading { ProgressView().tint(AisouTheme.text) }
                                Text(loading ? "加载中…" : "加载更多")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(AisouTheme.text)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(AisouTheme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                    } else if !items.isEmpty {
                        Text("— 已经到底了 —")
                            .font(.system(size: 11))
                            .foregroundColor(AisouTheme.faint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .background(AisouTheme.bg)
        .task(id: "\(category)|\(sort)") { await load(reset: true) }
    }

    private func load(reset: Bool) async {
        if !reset && loading { return }
        let token = UUID()
        loadToken = token
        loading = true
        error = nil
        if reset {
            items = []
            page = 1
            hasMore = false
        }
        do {
            let p = reset ? 1 : page + 1
            let r = try await store.api.list(category: category, page: p, sort: sort)
            guard loadToken == token else { return }
            items = reset ? r.items : items + r.items
            page = r.page
            hasMore = r.hasMore
        } catch {
            guard loadToken == token else { return }
            self.error = (error as? ApiError)?.message ?? error.localizedDescription
        }
        if loadToken == token { loading = false }
    }
}

// MARK: - Search

struct SearchView: View {
    @EnvironmentObject var store: AisouStore
    let onMovie: (String) -> Void

    @State private var query = ""
    @State private var items: [Movie] = []
    @State private var searched = false
    @State private var loading = false
    @State private var error: String? = nil
    @State private var searchToken = UUID()

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("搜索")
                    .font(.system(size: 24, weight: .heavy))
                    .foregroundColor(AisouTheme.text)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                HStack(spacing: 8) {
                    TextField("搜索电影、剧集、综艺、动漫…", text: $query)
                        .foregroundColor(AisouTheme.text)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 11)
                        .background(AisouTheme.surface)
                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .submitLabel(.search)
                        .onSubmit { Task { await doSearch() } }
                    Button {
                        Task { await doSearch() }
                    } label: {
                        Text("搜索")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                            .background(AisouTheme.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)

                if loading {
                    ProgressView().tint(AisouTheme.accent).frame(maxWidth: .infinity, minHeight: 220)
                } else if let err = error {
                    Text("搜索失败：\(err)").font(.system(size: 13)).foregroundColor(AisouTheme.muted).padding(.horizontal, 16)
                } else if !searched {
                    VStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 40))
                            .foregroundColor(AisouTheme.faint)
                        Text("输入片名开始搜索").font(.system(size: 14)).foregroundColor(AisouTheme.muted)
                        Text("支持电影 / 剧集 / 综艺 / 动漫 / 短剧").font(.system(size: 11)).foregroundColor(AisouTheme.faint)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 60)
                } else if items.isEmpty {
                    Text("没有找到相关影片").font(.system(size: 13)).foregroundColor(AisouTheme.muted).padding(.horizontal, 16)
                } else {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(items) { m in
                            PosterCard(movie: m).onTapGesture { onMovie(m.id) }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 24)
        }
        .background(AisouTheme.bg)
    }

    private func doSearch() async {
        let wd = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if wd.isEmpty { return }
        let token = UUID()
        searchToken = token
        loading = true
        searched = true
        error = nil
        do {
            let result = try await store.api.search(wd: wd).items
            guard searchToken == token else { return }
            items = result
        } catch {
            guard searchToken == token else { return }
            self.error = (error as? ApiError)?.message ?? error.localizedDescription
            items = []
        }
        if searchToken == token { loading = false }
    }
}

// MARK: - Library

struct LibraryView: View {
    @EnvironmentObject var store: AisouStore
    let onMovie: (String) -> Void
    @State private var tab = 0

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("我的片库")
                    .font(.system(size: 24, weight: .heavy))
                    .foregroundColor(AisouTheme.text)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                HStack(spacing: 8) {
                    ChipButton(title: "收藏 \(store.favorites.count)", selected: tab == 0) { tab = 0 }
                    ChipButton(title: "历史 \(store.history.count)", selected: tab == 1) { tab = 1 }
                    if tab == 1 && !store.history.isEmpty {
                        Spacer()
                        Button("清空历史") { store.clearHistory() }
                            .font(.system(size: 12))
                            .foregroundColor(AisouTheme.muted)
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)

                if tab == 0 {
                    if store.favorites.isEmpty {
                        emptyState(icon: "bookmark", title: "还没有收藏影片", sub: "在影片详情页点击右上角收藏")
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(store.favorites) { m in
                                PosterCard(movie: m).onTapGesture { onMovie(m.id) }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                } else {
                    if store.history.isEmpty {
                        emptyState(icon: "clock", title: "还没有观看记录", sub: "播放影片后会自动记录到这里")
                    } else {
                        VStack(spacing: 10) {
                            ForEach(store.history) { h in
                                Button {
                                    onMovie(h.movieId)
                                } label: {
                                    HStack(spacing: 12) {
                                        RemoteImage(url: h.poster)
                                            .frame(width: 62, height: 86)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(h.title)
                                                .font(.system(size: 14, weight: .bold))
                                                .foregroundColor(AisouTheme.text)
                                                .lineLimit(1)
                                            Text("看到：\(h.episodeName.isEmpty ? "第\(h.episodeIndex + 1)集" : h.episodeName)")
                                                .font(.system(size: 12))
                                                .foregroundColor(AisouTheme.muted)
                                            Spacer(minLength: 0)
                                        }
                                        Spacer()
                                        Image(systemName: "play.fill").foregroundColor(AisouTheme.accent)
                                    }
                                    .padding(10)
                                    .aisouCard(radius: 12)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .background(AisouTheme.bg)
        .onAppear { store.reloadLocal() }
    }

    private func emptyState(icon: String, title: String, sub: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 40)).foregroundColor(AisouTheme.faint)
            Text(title).font(.system(size: 14, weight: .medium)).foregroundColor(AisouTheme.muted)
            Text(sub).font(.system(size: 11)).foregroundColor(AisouTheme.faint)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 70)
    }
}

// MARK: - Profile

struct ProfileView: View {
    @EnvironmentObject var store: AisouStore
    let onLogin: () -> Void
    let onLibrary: () -> Void
    @State private var showInfo = false
    @State private var updateInfo: AppUpdateInfo? = nil
    @State private var updateAvailable = false
    @State private var checkingUpdate = false
    @State private var checkMessage: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("我的")
                    .font(.system(size: 24, weight: .heavy))
                    .foregroundColor(AisouTheme.text)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                if store.loggedIn {
                    loggedInCard
                } else {
                    guestCard
                }

                VStack(spacing: 0) {
                    profileRow("我的收藏与观看历史") { onLibrary() }
                    Divider().background(AisouTheme.line).padding(.horizontal, 14)
                    profileRow("会员说明") { showInfo = true }
                    Divider().background(AisouTheme.line).padding(.horizontal, 14)
                    profileRow("检查更新", trailing: checkTrailing) {
                        Task { await refreshUpdate(manual: true) }
                    }
                }
                .aisouCard(radius: 16)
                .padding(.horizontal, 16)

                HStack(spacing: 8) {
                    Text("爱搜影视 \(AisouConstants.appVersion) · 原生客户端")
                        .font(.system(size: 11))
                        .foregroundColor(AisouTheme.faint)
                    if updateAvailable, let info = updateInfo {
                        Button {
                            openUpdate()
                        } label: {
                            HStack(spacing: 3) {
                                Text("提示更新").font(.system(size: 10, weight: .bold))
                                if let v = info.versionName, !v.isEmpty {
                                    Text("v\(v)").font(.system(size: 10))
                                }
                            }
                            .foregroundColor(AisouTheme.warm)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AisouTheme.warm.opacity(0.16))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                Text("电影 / 剧集 / 综艺 / 动漫 / 短剧")
                    .font(.system(size: 11))
                    .foregroundColor(AisouTheme.faint)
                    .padding(.horizontal, 20)
                Spacer(minLength: 24)
            }
        }
        .background(AisouTheme.bg)
        .task {
            while !Task.isCancelled {
                await refreshUpdate(manual: false)
                try? await Task.sleep(nanoseconds: 15_000_000_000)
            }
        }
        .alert("会员说明", isPresented: $showInfo) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("爱搜影视会员可解锁全部影片播放源与剧集。请注册账号后联系管理员开通会员；开通后在本页点击「刷新会员信息」即可生效。")
        }
    }

    private var checkTrailing: String {
        if checkingUpdate { return "检查中…" }
        if updateAvailable, let info = updateInfo {
            let v = info.versionName ?? ""
            return v.isEmpty ? "发现新版本" : "发现新版本 \(v)"
        }
        return checkMessage ?? ""
    }

    private func openUpdate() {
        if let url = AppUpdate.openURL(updateInfo) {
            UIApplication.shared.open(url)
        }
    }

    @MainActor
    private func refreshUpdate(manual: Bool) async {
        if checkingUpdate && manual { return }
        if manual {
            checkingUpdate = true
            checkMessage = nil
        }
        let info = await AppUpdate.fetch()
        if let info = info {
            updateInfo = info
            updateAvailable = AppUpdate.evaluate(info)
            if manual {
                if updateAvailable {
                    checkMessage = nil
                    checkingUpdate = false
                    openUpdate()
                    return
                } else {
                    checkMessage = "已是最新版本"
                }
            } else if updateAvailable {
                checkMessage = nil
            }
        } else if manual {
            checkMessage = "检查失败，请稍后重试"
        }
        checkingUpdate = false
    }

    private var guestCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "person.crop.circle")
                .font(.system(size: 48))
                .foregroundColor(AisouTheme.muted)
            Text("登录后解锁会员影片")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(AisouTheme.text)
            Text("注册账号并联系管理员开通会员后即可观看")
                .font(.system(size: 11))
                .foregroundColor(AisouTheme.muted)
            Button(action: onLogin) {
                Text("登录 / 注册")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10)
                    .background(AisouTheme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .aisouCard()
        .padding(.horizontal, 16)
    }

    private var loggedInCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(String((store.member?.nickname ?? "影").prefix(1)))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(AisouTheme.accent)
                    .frame(width: 52, height: 52)
                    .background(AisouTheme.accent.opacity(0.18))
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.member?.nickname ?? "影迷")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(AisouTheme.text)
                    Text(store.member?.account ?? "")
                        .font(.system(size: 11))
                        .foregroundColor(AisouTheme.muted)
                }
                Spacer()
                Text(store.member?.isMember == true ? "会员" : "普通用户")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(store.member?.isMember == true ? AisouTheme.gold : AisouTheme.muted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(store.member?.isMember == true ? AisouTheme.gold.opacity(0.16) : AisouTheme.surface2)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            let m = store.member
            let status: String = {
                guard let m = m, m.isMember else { return "未开通会员 · 联系管理员开通后可观看全部影片" }
                if m.isPermanent { return "永久会员 · 已解锁全部片源" }
                if let exp = m.expiresAt, !exp.isEmpty { return "会员有效期至 \(exp) · 剩余 \(m.daysLeft ?? 0) 天" }
                return "会员已生效"
            }()
            Text(status)
                .font(.system(size: 12))
                .foregroundColor(store.member?.isMember == true ? AisouTheme.green : AisouTheme.muted)

            HStack(spacing: 8) {
                Button("刷新会员信息") { Task { await store.refreshMember() } }
                    .font(.system(size: 12))
                    .foregroundColor(AisouTheme.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
                Button("退出登录") { Task { await store.logout() } }
                    .font(.system(size: 12))
                    .foregroundColor(AisouTheme.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .aisouCard()
        .padding(.horizontal, 16)
    }

    private func profileRow(_ title: String, trailing: String = "", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(.system(size: 14, weight: .medium)).foregroundColor(AisouTheme.text)
                Spacer()
                if !trailing.isEmpty {
                    Text(trailing)
                        .font(.system(size: 11))
                        .foregroundColor(trailing.hasPrefix("发现新版本") ? AisouTheme.warm : AisouTheme.muted)
                        .padding(.trailing, 4)
                }
                Text("›").font(.system(size: 18)).foregroundColor(AisouTheme.faint)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Auth

struct AuthView: View {
    @EnvironmentObject var store: AisouStore
    @Environment(\.dismiss) private var dismiss
    @State private var mode = 0
    @State private var account = ""
    @State private var password = ""
    @State private var password2 = ""
    @State private var nickname = ""
    @State private var loading = false
    @State private var error: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(mode == 0 ? "登录" : "注册")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(AisouTheme.text)
                    Spacer()
                    Button(mode == 0 ? "去注册" : "去登录") {
                        mode = 1 - mode
                        error = nil
                    }
                    .font(.system(size: 13))
                    .foregroundColor(AisouTheme.accent)
                }
                Text(mode == 0 ? "登录后可同步会员权益与解锁片源" : "注册后联系管理员开通会员")
                    .font(.system(size: 12))
                    .foregroundColor(AisouTheme.muted)

                AisouTextField(title: "账号（3-30位）", text: $account)
                AisouTextField(title: "密码（8-72位）", text: $password, secure: true)
                if mode == 1 {
                    AisouTextField(title: "确认密码", text: $password2, secure: true)
                    AisouTextField(title: "昵称（选填）", text: $nickname)
                }
                if let error = error {
                    Text(error).font(.system(size: 12)).foregroundColor(AisouTheme.accent)
                }
                Button {
                    submit()
                } label: {
                    HStack(spacing: 8) {
                        if loading { ProgressView().tint(.white) }
                        Text(loading ? "请稍候…" : (mode == 0 ? "登录" : "注册并登录"))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(AisouTheme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(loading || account.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)
                .opacity(account.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty ? 0.5 : 1)

                Button("取消") { dismiss() }
                    .font(.system(size: 13))
                    .foregroundColor(AisouTheme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
            .padding(22)
        }
        .background(AisouTheme.surface)
    }

    private func submit() {
        if loading { return }
        let acc = account.trimmingCharacters(in: .whitespacesAndNewlines)
        if acc.isEmpty || password.isEmpty {
            error = "请输入账号和密码"
            return
        }
        if mode == 1 && password != password2 {
            error = "两次输入的密码不一致"
            return
        }
        loading = true
        error = nil
        Task {
            do {
                if mode == 0 {
                    _ = try await store.login(account: acc, password: password)
                } else {
                    _ = try await store.register(account: acc, password: password, passwordConfirm: password2, nickname: nickname)
                }
                store.showToast("登录成功")
                dismiss()
            } catch {
                self.error = (error as? ApiError)?.message ?? error.localizedDescription
            }
            loading = false
        }
    }
}
