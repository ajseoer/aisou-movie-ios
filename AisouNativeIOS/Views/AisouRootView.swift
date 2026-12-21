import SwiftUI
import UIKit

private enum AppRoute {
    case main
    case detail(String)
    case player(PlayerRoute)
    case search
    case library(Int)
    case topics
    case topic(String)
    case newsDetail(String)
    case gbook
}

struct AisouRootView: View {
    @EnvironmentObject var store: AisouStore
    @State private var stack: [AppRoute] = [.main]
    @State private var mainTab = 0
    @State private var showAuth = false
    @State private var categoryKey = "movie"
    @State private var categoryTypeId = 0
    @State private var categoryArea = ""
    @State private var categorySort = "time"

    private var current: AppRoute { stack.last ?? .main }

    private func push(_ route: AppRoute) {
        stack.append(route)
    }

    private func pop() {
        if stack.count > 1 { stack.removeLast() }
    }

    private func goMain(_ tab: Int) {
        mainTab = tab
        stack = [.main]
    }

    var body: some View {
        ZStack {
            AisouTheme.bg.ignoresSafeArea()
            switch current {
            case .main:
                TabView(selection: $mainTab) {
                    HomeView(
                        onSearch: { push(.search) },
                        onMovie: { push(.detail($0)) },
                        onCategory: { key, typeId in
                            categoryKey = key
                            categoryTypeId = typeId
                            categoryArea = ""
                            categorySort = "time"
                            goMain(1)
                        },
                        onRank: { goMain(2) },
                        onNews: { goMain(3) },
                        onTopics: { push(.topics) },
                        onGbook: { push(.gbook) }
                    )
                    .tabItem { Label("首页", systemImage: "house.fill") }
                    .tag(0)

                    CategoryView(
                        categories: store.home?.categories.isEmpty == false ? (store.home?.categories ?? []) : aisouDefaultCategories(),
                        category: $categoryKey,
                        selectedType: $categoryTypeId,
                        selectedArea: $categoryArea,
                        selectedSort: $categorySort,
                        onMovie: { push(.detail($0)) }
                    )
                    .tabItem { Label("分类", systemImage: "square.grid.2x2.fill") }
                    .tag(1)

                    RankView(onMovie: { push(.detail($0)) })
                        .tabItem { Label("榜单", systemImage: "trophy.fill") }
                        .tag(2)

                    NewsView(onNews: { push(.newsDetail($0)) })
                        .tabItem { Label("资讯", systemImage: "newspaper.fill") }
                        .tag(3)

                    ProfileView(
                        onLogin: { showAuth = true },
                        onLibrary: { push(.library(0)) },
                        onTopics: { push(.topics) },
                        onGbook: { push(.gbook) }
                    )
                    .tabItem { Label("我的", systemImage: "person.fill") }
                    .tag(4)
                }
                .tint(AisouTheme.accent)

            case .detail(let id):
                DetailView(
                    movieId: id,
                    onBack: { pop() },
                    onPlay: { detail, si, ei in
                        store.addHistory(detail, sourceIndex: si, episodeIndex: ei)
                        push(.player(PlayerRoute(movie: detail, sourceIndex: si, episodeIndex: ei)))
                    },
                    onMovie: { push(.detail($0)) },
                    onNeedLogin: { showAuth = true },
                    onToast: { store.showToast($0) }
                )

            case .player(let route):
                PlayerView(route: route, onBack: { pop() })

            case .search:
                SearchView(
                    hotSearch: store.home?.hotSearch.isEmpty == false ? (store.home?.hotSearch ?? []) : aisouDefaultHotSearch(),
                    onBack: { pop() },
                    onMovie: { push(.detail($0)) }
                )

            case .library(let tab):
                LibraryView(initialTab: tab, onBack: { pop() }, onMovie: { push(.detail($0)) })

            case .topics:
                TopicsView(onBack: { pop() }, onTopic: { push(.topic($0)) })

            case .topic(let id):
                TopicDetailView(topicId: id, onBack: { pop() }, onMovie: { push(.detail($0)) })

            case .newsDetail(let id):
                NewsDetailView(
                    newsId: id,
                    onBack: { pop() },
                    onMovie: { push(.detail($0)) },
                    onOpenNews: { push(.newsDetail($0)) }
                )

            case .gbook:
                GbookView(onBack: { pop() })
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
                        .padding(.bottom, stack.count == 1 ? 78 : 30)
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
        .onAppear {
            let appearance = UITabBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = UIColor(AisouTheme.surface)
            UITabBar.appearance().standardAppearance = appearance
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
    }
}

func aisouDefaultCategories() -> [Category] {
    [
        Category(key: "movie", name: "电影", rootId: 1),
        Category(key: "series", name: "电视剧", rootId: 2),
        Category(key: "variety", name: "综艺", rootId: 3),
        Category(key: "anime", name: "动漫", rootId: 4),
        Category(key: "trailer", name: "预告片", rootId: 5),
        Category(key: "short", name: "短剧", rootId: 18),
        Category(key: "comic", name: "漫剧", rootId: 54)
    ]
}

func aisouDefaultHotSearch() -> [String] {
    ["变形金刚", "火影忍者", "复仇者联盟", "战狼", "红海行动"]
}

// MARK: - Shared UI

struct LoadingView: View {
    var text: String = "加载中…"
    var body: some View {
        VStack(spacing: 10) {
            ProgressView().tint(AisouTheme.accent)
            Text(text).font(.system(size: 12)).foregroundColor(AisouTheme.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ErrorStateView: View {
    let message: String
    let onRetry: () -> Void
    var body: some View {
        VStack(spacing: 12) {
            Text(message)
                .font(.system(size: 13))
                .foregroundColor(AisouTheme.muted)
                .multilineTextAlignment(.center)
            Button("重试", action: onRetry)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(AisouTheme.accent)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .buttonStyle(.plain)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    var sub: String = ""
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 28))
                .foregroundColor(AisouTheme.faint)
                .frame(width: 64, height: 64)
                .background(AisouTheme.surface2)
                .clipShape(Circle())
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(AisouTheme.muted)
            if !sub.isEmpty {
                Text(sub)
                    .font(.system(size: 11))
                    .foregroundColor(AisouTheme.faint)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct TopBarView<Actions: View>: View {
    let title: String
    var onBack: (() -> Void)? = nil
    let actions: Actions

    init(title: String, onBack: (() -> Void)? = nil, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.onBack = onBack
        self.actions = actions()
    }

    var body: some View {
        HStack(spacing: 4) {
            if let onBack = onBack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(AisouTheme.text)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
            }
            Text(title)
                .font(.system(size: 18, weight: .heavy))
                .foregroundColor(AisouTheme.text)
                .lineLimit(1)
            Spacer()
            actions
        }
        .padding(.leading, onBack == nil ? 16 : 6)
        .padding(.trailing, 10)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }
}

extension TopBarView where Actions == EmptyView {
    init(title: String, onBack: (() -> Void)? = nil) {
        self.title = title
        self.onBack = onBack
        self.actions = EmptyView()
    }
}

struct PosterCard: View {
    let movie: Movie
    var showMeta: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                RemoteImage(url: movie.poster)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(0.68, contentMode: .fit)
                    .clipped()
                VStack {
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
                    Spacer()
                    HStack {
                        if let score = movie.score, score > 0 {
                            Text(String(format: "%.1f", score))
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(AisouTheme.gold)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.black.opacity(0.72))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        Spacer()
                    }
                }
                .padding(6)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            if showMeta {
                Text(movie.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(AisouTheme.text)
                    .lineLimit(1)
                    .padding(.top, 6)
                Text(aisouMovieMeta(movie))
                    .font(.system(size: 10))
                    .foregroundColor(AisouTheme.faint)
                    .lineLimit(1)
                    .padding(.top, 2)
            }
        }
    }
}

// MARK: - Home

struct HomeView: View {
    @EnvironmentObject var store: AisouStore
    let onSearch: () -> Void
    let onMovie: (String) -> Void
    let onCategory: (String, Int) -> Void
    let onRank: () -> Void
    let onNews: () -> Void
    let onTopics: () -> Void
    let onGbook: () -> Void

    @State private var offsets: [String: Int] = [:]
    @State private var showCopyright = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text("爱搜影视")
                                .font(.system(size: 24, weight: .heavy))
                                .foregroundColor(AisouTheme.text)
                            Button {
                                showCopyright = true
                            } label: {
                                Text("版权更新提示")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(AisouTheme.gold)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(AisouTheme.gold.opacity(0.16))
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                        Text("电影 · 剧集 · 综艺 · 动漫 · 资讯")
                            .font(.system(size: 11))
                            .foregroundColor(AisouTheme.faint)
                    }
                    Spacer()
                    Button {
                        Task { await store.loadHome() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(AisouTheme.muted)
                            .frame(width: 38, height: 38)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 8)

                Button(action: onSearch) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 14))
                            .foregroundColor(AisouTheme.muted)
                        Text("搜索电影、电视剧、综艺、动漫")
                            .font(.system(size: 13))
                            .foregroundColor(AisouTheme.faint)
                        Spacer()
                        Text("搜索")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(AisouTheme.accent)
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 11)
                    .background(AisouTheme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)

                HStack(spacing: 8) {
                    QuickEntryButton(title: "榜单", icon: "trophy.fill", action: onRank)
                    QuickEntryButton(title: "专题", icon: "rectangle.stack.fill", action: onTopics)
                    QuickEntryButton(title: "资讯", icon: "newspaper.fill", action: onNews)
                    QuickEntryButton(title: "留言", icon: "bubble.left.and.bubble.right.fill", action: onGbook)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                let cats = (store.home?.categories.isEmpty == false) ? (store.home?.categories ?? []) : aisouDefaultCategories()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(cats) { cat in
                            ChipButton(title: cat.name, selected: false) {
                                onCategory(cat.key, 0)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.top, 14)

                if store.homeLoading && store.home == nil {
                    LoadingView().frame(height: 280)
                } else if let err = store.homeError, store.home == nil {
                    ErrorStateView(message: "加载失败：\(err)") {
                        Task { await store.loadHome() }
                    }
                    .frame(height: 280)
                } else if let home = store.home {
                    if !home.featured.isEmpty {
                        Text("影视推荐")
                            .font(.system(size: 17, weight: .heavy))
                            .foregroundColor(AisouTheme.text)
                            .padding(.horizontal, 16)
                            .padding(.top, 18)
                            .padding(.bottom, 8)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(home.featured.prefix(6)) { movie in
                                    HeroCard(movie: movie)
                                        .onTapGesture { onMovie(movie.id) }
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }

                    ForEach(home.sections) { section in
                        let offset = offsets[section.id] ?? 0
                        let category = cats.first(where: { $0.key == section.category })
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(alignment: .center) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(section.title)
                                        .font(.system(size: 17, weight: .heavy))
                                        .foregroundColor(AisouTheme.text)
                                    if !section.subtitle.isEmpty {
                                        Text(section.subtitle)
                                            .font(.system(size: 11))
                                            .foregroundColor(AisouTheme.faint)
                                    }
                                }
                                Spacer()
                                if section.items.count > 6 {
                                    Button("换一换") {
                                        let next = offset + 6
                                        offsets[section.id] = next < section.items.count ? next : 0
                                    }
                                    .font(.system(size: 12))
                                    .foregroundColor(AisouTheme.muted)
                                    .buttonStyle(.plain)
                                    .padding(.horizontal, 6)
                                }
                                Button("更多 ›") {
                                    onCategory(section.category, 0)
                                }
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(AisouTheme.accent)
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 20)

                            if let subs = category?.subtypes, !subs.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ChipButton(title: "全部", selected: false) {
                                            onCategory(section.category, 0)
                                        }
                                        ForEach(subs) { sub in
                                            ChipButton(title: sub.name, selected: false) {
                                                onCategory(section.category, sub.id)
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                                .padding(.top, 8)
                            }

                            let shown = aisouHomeShowItems(section.items, offset: offset)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 12) {
                                ForEach(shown) { movie in
                                    PosterCard(movie: movie)
                                        .onTapGesture { onMovie(movie.id) }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 10)
                        }
                    }
                    Spacer(minLength: 24)
                }
            }
        }
        .background(AisouTheme.bg)
        .alert("版权更新提示", isPresented: $showCopyright) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("本站所有影片资料与播放资源均来自互联网公开引用站点，仅供学习交流，版权归原作者及版权方所有。如内容涉及侵权，请联系管理员（微信：aisoboke）删除处理。\n\n影片、榜单、专题、资讯与求片留言内容随爱搜电影网实时同步更新。")
        }
    }
}

private func aisouHomeShowItems(_ items: [Movie], offset: Int) -> [Movie] {
    if items.isEmpty { return [] }
    let dropped = Array(items.dropFirst(offset).prefix(6))
    return dropped.isEmpty ? Array(items.prefix(6)) : dropped
}

private struct QuickEntryButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(AisouTheme.accent)
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(AisouTheme.text)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(AisouTheme.surface)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private struct HeroCard: View {
    let movie: Movie

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(url: movie.backdrop.isEmpty ? movie.poster : movie.backdrop)
                .frame(width: 280, height: 158)
                .clipped()
            LinearGradient(colors: [.clear, Color.black.opacity(0.86)], startPoint: .top, endPoint: .bottom)
                .frame(width: 280, height: 158)
            VStack(alignment: .leading, spacing: 3) {
                Text(movie.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                let metaParts: [String] = [
                    movie.score.flatMap { $0 > 0 ? String(format: "%.1f分", $0) : nil },
                    movie.year.map { String($0) },
                    movie.typeName.isEmpty ? nil : movie.typeName,
                    movie.remarks.isEmpty ? nil : movie.remarks
                ].compactMap { $0 }
                Text(metaParts.joined(separator: " · "))
                    .font(.system(size: 11))
                    .foregroundColor(Color.white.opacity(0.78))
                    .lineLimit(1)
            }
            .padding(12)
        }
        .frame(width: 280, height: 158)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Profile

struct ProfileView: View {
    @EnvironmentObject var store: AisouStore
    let onLogin: () -> Void
    let onLibrary: () -> Void
    let onTopics: () -> Void
    let onGbook: () -> Void

    @State private var showInfo = false
    @State private var updateInfo: AppUpdateInfo? = nil
    @State private var updateAvailable = false
    @State private var checkingUpdate = false
    @State private var checkMessage: String? = nil

    private var checkTrailing: String {
        if checkingUpdate { return "检查中…" }
        if updateAvailable { return "发现新版本 \((updateInfo?.versionName ?? ""))".trimmingCharacters(in: .whitespaces) }
        if let msg = checkMessage { return msg }
        return ""
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("我的")
                    .font(.system(size: 23, weight: .heavy))
                    .foregroundColor(AisouTheme.text)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                if store.loggedIn {
                    loggedInCard
                } else {
                    guestCard
                }

                VStack(spacing: 0) {
                    profileRow("我的片库", action: onLibrary)
                    Divider().background(AisouTheme.line).padding(.horizontal, 14)
                    profileRow("求片留言", action: onGbook)
                    Divider().background(AisouTheme.line).padding(.horizontal, 14)
                    profileRow("专题", action: onTopics)
                    Divider().background(AisouTheme.line).padding(.horizontal, 14)
                    profileRow("会员说明") { showInfo = true }
                    Divider().background(AisouTheme.line).padding(.horizontal, 14)
                    profileRow("检查更新", trailing: checkTrailing) {
                        guard !checkingUpdate else { return }
                        checkingUpdate = true
                        checkMessage = nil
                        Task {
                            let info = await AppUpdate.fetch()
                            if let info = info {
                                updateInfo = info
                                updateAvailable = AppUpdate.evaluate(info)
                                if updateAvailable {
                                    checkingUpdate = false
                                    openUpdate()
                                } else {
                                    checkMessage = "已是最新版本"
                                    checkingUpdate = false
                                }
                            } else {
                                checkMessage = "检查失败，请稍后重试"
                                checkingUpdate = false
                            }
                        }
                    }
                    Divider().background(AisouTheme.line).padding(.horizontal, 14)
                    profileRow("联系我们", trailing: "微信 \(AisouConstants.wechat)") {
                        UIPasteboard.general.string = AisouConstants.wechat
                        store.showToast("微信号已复制：\(AisouConstants.wechat)")
                    }
                    Divider().background(AisouTheme.line).padding(.horizontal, 14)
                    profileRow("APP 下载") {
                        openUpdate()
                    }
                }
                .aisouCard(radius: 16)
                .padding(.horizontal, 16)

                HStack(spacing: 8) {
                    Text("爱搜影视 \(AisouConstants.appVersion) · 原生客户端")
                        .font(.system(size: 11))
                        .foregroundColor(AisouTheme.faint)
                    if updateAvailable {
                        Button {
                            openUpdate()
                        } label: {
                            HStack(spacing: 3) {
                                Text("提示更新").font(.system(size: 10, weight: .bold))
                                if let v = updateInfo?.versionName, !v.isEmpty {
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

                Text("电影 / 剧集 / 综艺 / 动漫 / 短剧 / 漫剧")
                    .font(.system(size: 11))
                    .foregroundColor(AisouTheme.faint)
                    .padding(.horizontal, 20)
                Spacer(minLength: 24)
            }
        }
        .background(AisouTheme.bg)
        .task {
            while !Task.isCancelled {
                let info = await AppUpdate.fetch()
                if let info = info {
                    updateInfo = info
                    updateAvailable = AppUpdate.evaluate(info)
                    if updateAvailable { checkMessage = nil }
                }
                try? await Task.sleep(nanoseconds: 15_000_000_000)
            }
        }
        .alert("会员说明", isPresented: $showInfo) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("爱搜影视会员可解锁全部影片播放源与剧集。请注册账号后联系管理员开通会员；开通后在本页点击「刷新会员信息」即可生效。")
        }
    }

    private var guestCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "person.fill")
                .font(.system(size: 28))
                .foregroundColor(AisouTheme.muted)
                .frame(width: 58, height: 58)
                .background(AisouTheme.surface2)
                .clipShape(Circle())
            Text("登录后解锁会员影片")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(AisouTheme.text)
            Text("注册账号并联系管理员开通会员后即可观看")
                .font(.system(size: 11))
                .foregroundColor(AisouTheme.muted)
                .multilineTextAlignment(.center)
            Button("登录 / 注册", action: onLogin)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 22)
                .padding(.vertical, 10)
                .background(AisouTheme.accent)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .buttonStyle(.plain)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .aisouCard(radius: 18)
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
                    Text(store.member?.displayName ?? "影迷")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(AisouTheme.text)
                    Text(store.member?.account ?? "")
                        .font(.system(size: 11))
                        .foregroundColor(AisouTheme.muted)
                }
                Spacer()
                Text(store.member?.isMember == true ? "会员" : "普通用户")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(store.member?.isMember == true ? AisouTheme.gold : AisouTheme.muted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(store.member?.isMember == true ? AisouTheme.gold.opacity(0.16) : AisouTheme.surface2)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            Text(memberStatusText)
                .font(.system(size: 12))
                .foregroundColor(store.member?.isMember == true ? AisouTheme.green : AisouTheme.muted)
            HStack(spacing: 8) {
                Button {
                    Task { await store.refreshMember() }
                } label: {
                    Text("刷新会员信息")
                        .font(.system(size: 12))
                        .foregroundColor(AisouTheme.text)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
                Button {
                    Task {
                        await store.logout()
                        store.showToast("已退出登录")
                    }
                } label: {
                    Text("退出登录")
                        .font(.system(size: 12))
                        .foregroundColor(AisouTheme.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .aisouCard(radius: 18)
        .padding(.horizontal, 16)
    }

    private var memberStatusText: String {
        guard let m = store.member else { return "未开通会员 · 联系管理员开通后可观看全部影片" }
        if !m.isMember { return "未开通会员 · 联系管理员开通后可观看全部影片" }
        if m.isPermanent { return "永久会员 · 已解锁全部片源" }
        if let exp = m.expiresAt { return "会员有效期至 \(exp) · 剩余 \(m.daysLeft ?? 0) 天" }
        return "会员已生效"
    }

    private func profileRow(_ title: String, trailing: String = "", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(AisouTheme.text)
                Spacer()
                if !trailing.isEmpty {
                    Text(trailing)
                        .font(.system(size: 11))
                        .foregroundColor(trailing.hasPrefix("发现新版本") ? AisouTheme.warm : AisouTheme.muted)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AisouTheme.faint)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func openUpdate() {
        if let url = AppUpdate.openURL(updateInfo) {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - Library

struct LibraryView: View {
    @EnvironmentObject var store: AisouStore
    let initialTab: Int
    let onBack: () -> Void
    let onMovie: (String) -> Void

    @State private var tab = 0
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(spacing: 0) {
            TopBarView(title: "我的片库", onBack: onBack)
            HStack(spacing: 8) {
                ChipButton(title: "收藏 \(store.favorites.count)", selected: tab == 0) { tab = 0 }
                ChipButton(title: "历史 \(store.history.count)", selected: tab == 1) { tab = 1 }
                Spacer()
                if tab == 1 && !store.history.isEmpty {
                    Button("清空历史") {
                        store.clearHistory()
                    }
                    .font(.system(size: 12))
                    .foregroundColor(AisouTheme.muted)
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)

            if tab == 0 {
                if store.favorites.isEmpty {
                    EmptyStateView(icon: "bookmark", title: "还没有收藏影片", sub: "在影片详情页点击收藏即可添加")
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(store.favorites) { m in
                                PosterCard(movie: m).onTapGesture { onMovie(m.id) }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                    }
                }
            } else {
                if store.history.isEmpty {
                    EmptyStateView(icon: "clock", title: "还没有观看记录", sub: "播放影片后会自动记录到这里")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(store.history) { h in
                                Button {
                                    onMovie(h.movieId)
                                } label: {
                                    HStack(spacing: 12) {
                                        RemoteImage(url: h.poster)
                                            .frame(width: 52, height: 72)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(h.title)
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundColor(AisouTheme.text)
                                                .lineLimit(1)
                                            Text([h.episodeName, aisouHistoryTime(h.updated)].filter { !$0.isEmpty }.joined(separator: " · "))
                                                .font(.system(size: 11))
                                                .foregroundColor(AisouTheme.muted)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(AisouTheme.faint)
                                    }
                                    .padding(10)
                                    .aisouCard(radius: 12)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                    }
                }
            }
        }
        .background(AisouTheme.bg)
        .onAppear {
            store.reloadLocal()
            tab = min(max(initialTab, 0), 1)
        }
    }
}

private func aisouHistoryTime(_ ts: Double) -> String {
    guard ts > 0 else { return "" }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "MM-dd HH:mm"
    return formatter.string(from: Date(timeIntervalSince1970: ts))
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
        ZStack {
            AisouTheme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(mode == 0 ? "登录爱搜影视" : "注册账号")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundColor(AisouTheme.text)
                        Spacer()
                        Button("关闭") { dismiss() }
                            .font(.system(size: 14))
                            .foregroundColor(AisouTheme.muted)
                    }
                    HStack(spacing: 8) {
                        ChipButton(title: "登录", selected: mode == 0) { mode = 0; error = nil }
                        ChipButton(title: "注册", selected: mode == 1) { mode = 1; error = nil }
                    }
                    VStack(spacing: 12) {
                        AisouTextField(title: "账号", text: $account)
                        AisouTextField(title: "密码", text: $password, secure: true)
                        if mode == 1 {
                            AisouTextField(title: "确认密码", text: $password2, secure: true)
                            AisouTextField(title: "昵称（可选）", text: $nickname)
                        }
                    }
                    .padding(14)
                    .aisouCard()

                    if let error = error {
                        Text(error).font(.system(size: 12)).foregroundColor(AisouTheme.accent)
                    }

                    Button {
                        submit()
                    } label: {
                        HStack {
                            if loading {
                                ProgressView().tint(.white)
                            } else {
                                Text(mode == 0 ? "登录" : "注册")
                                    .font(.system(size: 15, weight: .bold))
                            }
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(AisouTheme.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(loading)
                }
                .padding(16)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func submit() {
        if loading { return }
        error = nil
        if account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty {
            error = "请输入账号和密码"
            return
        }
        if mode == 1 && password != password2 {
            error = "两次输入的密码不一致"
            return
        }
        loading = true
        Task {
            do {
                if mode == 0 {
                    _ = try await store.login(account: account, password: password)
                } else {
                    _ = try await store.register(account: account, password: password, passwordConfirm: password2, nickname: nickname)
                }
                loading = false
                dismiss()
            } catch {
                loading = false
                self.error = (error as? ApiError)?.message ?? error.localizedDescription
            }
        }
    }
}
