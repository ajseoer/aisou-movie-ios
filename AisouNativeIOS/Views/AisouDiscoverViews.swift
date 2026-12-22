import SwiftUI
import UIKit

private let aisouThreeColumns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

private func aisouFallbackFilters(_ category: String, _ categories: [Category]) -> FiltersData {
    var types: [TypeOption] = [TypeOption(id: 0, name: "全部")]
    if let cat = categories.first(where: { $0.key == category }) {
        types.append(contentsOf: cat.subtypes)
    }
    var areas: [FilterOption] = [FilterOption(key: "", name: "全部")]
    for a in ["大陆", "香港", "台湾", "美国", "法国", "英国", "日本", "韩国", "德国", "泰国", "印度", "意大利", "西班牙", "加拿大", "其他"] {
        areas.append(FilterOption(key: a, name: a))
    }
    let sorts = [FilterOption(key: "time", name: "最新"), FilterOption(key: "hits", name: "推荐"), FilterOption(key: "score", name: "评分")]
    return FiltersData(types: types, areas: areas, sorts: sorts)
}

// MARK: - Category

struct CategoryView: View {
    @EnvironmentObject var store: AisouStore
    let categories: [Category]
    @Binding var category: String
    @Binding var selectedType: Int
    @Binding var selectedArea: String
    @Binding var selectedSort: String
    let onMovie: (String) -> Void

    @State private var filters = FiltersData()
    @State private var items: [Movie] = []
    @State private var page = 1
    @State private var hasMore = false
    @State private var loading = false
    @State private var error: String? = nil
    @State private var loadToken = UUID()

    var body: some View {
        VStack(spacing: 0) {
            TopBarView(title: "分类")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(categories) { cat in
                        ChipButton(title: cat.name, selected: category == cat.key) {
                            category = cat.key
                            selectedType = 0
                            selectedArea = ""
                            selectedSort = "time"
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            filterRow("类型") {
                ForEach(filters.types) { t in
                    ChipButton(title: t.name, selected: selectedType == t.id) { selectedType = t.id }
                }
            }
            filterRow("地区") {
                ForEach(filters.areas) { a in
                    ChipButton(title: a.name, selected: selectedArea == a.key) { selectedArea = a.key }
                }
            }
            filterRow("排序") {
                ForEach(filters.sorts) { s in
                    ChipButton(title: s.name, selected: selectedSort == s.key) { selectedSort = s.key }
                }
            }
            .padding(.bottom, 4)

            if loading && items.isEmpty {
                LoadingView()
            } else if let err = error, items.isEmpty {
                ErrorStateView(message: "加载失败：\(err)") {
                    Task { await loadFirst() }
                }
            } else if items.isEmpty {
                EmptyStateView(icon: "film", title: "暂无影片", sub: "换个筛选条件试试")
            } else {
                ScrollView {
                    LazyVGrid(columns: aisouThreeColumns, spacing: 12) {
                        ForEach(items) { m in
                            PosterCard(movie: m)
                                .onTapGesture { onMovie(m.id) }
                                .onAppear {
                                    if m.id == items.last?.id { loadMore() }
                                }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)

                    if hasMore {
                        if loading {
                            ProgressView().tint(AisouTheme.accent).padding(.vertical, 14)
                        } else {
                            Button("加载更多") { loadMore() }
                                .font(.system(size: 12))
                                .foregroundColor(AisouTheme.text)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 9)
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
                                .buttonStyle(.plain)
                                .padding(.vertical, 14)
                        }
                    } else {
                        Text("— 已经到底了 —")
                            .font(.system(size: 11))
                            .foregroundColor(AisouTheme.faint)
                            .padding(.vertical, 16)
                    }
                }
            }
        }
        .background(AisouTheme.bg)
        .task(id: "\(category)|\(selectedType)|\(selectedArea)|\(selectedSort)") {
            await loadFirst()
        }
        .task(id: category) {
            await loadFilters()
        }
    }

    private func filterRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(AisouTheme.faint)
                .frame(width: 34, alignment: .leading)
                .padding(.leading, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { content() }
                    .padding(.trailing, 16)
            }
        }
        .padding(.top, 6)
    }

    private func loadFilters() async {
        do {
            let f = try await store.api.filters(category: category)
            filters = f.types.isEmpty ? aisouFallbackFilters(category, categories) : f
        } catch {
            filters = aisouFallbackFilters(category, categories)
        }
    }

    private func loadFirst() async {
        let token = UUID()
        loadToken = token
        loading = true
        error = nil
        items = []
        page = 1
        hasMore = false
        do {
            let r = try await store.api.list(category: category, typeId: selectedType, area: selectedArea, sort: selectedSort, page: 1, limit: 24)
            guard loadToken == token else { return }
            items = r.items
            page = r.page
            hasMore = r.hasMore
        } catch {
            guard loadToken == token else { return }
            self.error = (error as? ApiError)?.message ?? error.localizedDescription
        }
        guard loadToken == token else { return }
        loading = false
    }

    private func loadMore() {
        if loading || !hasMore { return }
        let token = loadToken
        loading = true
        error = nil
        Task {
            do {
                let r = try await store.api.list(category: category, typeId: selectedType, area: selectedArea, sort: selectedSort, page: page + 1, limit: 24)
                guard loadToken == token else { return }
                items.append(contentsOf: r.items)
                page = r.page
                hasMore = r.hasMore
            } catch {
                guard loadToken == token else { return }
                self.error = (error as? ApiError)?.message ?? error.localizedDescription
            }
            guard loadToken == token else { return }
            loading = false
        }
    }
}

// MARK: - Rank

struct RankView: View {
    @EnvironmentObject var store: AisouStore
    let onMovie: (String) -> Void

    @State private var sections: [RankSection] = []
    @State private var selectedKey = "movie"
    @State private var loading = true
    @State private var error: String? = nil
    @State private var reloadNonce = 0

    var body: some View {
        VStack(spacing: 0) {
            TopBarView(title: "榜单", actions: {
                Button {
                    reloadNonce += 1
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(AisouTheme.muted)
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
            })

            if loading && sections.isEmpty {
                LoadingView()
            } else if let err = error, sections.isEmpty {
                ErrorStateView(message: "加载失败：\(err)") { reloadNonce += 1 }
            } else if sections.isEmpty {
                EmptyStateView(icon: "trophy", title: "暂无榜单数据", sub: "稍后再来看看")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(sections) { sec in
                            ChipButton(title: sec.name, selected: selectedKey == sec.key) { selectedKey = sec.key }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 8)

                let section = sections.first(where: { $0.key == selectedKey }) ?? sections[0]
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(Array(section.items.enumerated()), id: \.offset) { idx, m in
                            RankRowView(movie: m, rank: idx + 1)
                                .onTapGesture { onMovie(m.id) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
        }
        .background(AisouTheme.bg)
        .task(id: reloadNonce) { await load() }
    }

    private func load() async {
        loading = true
        error = nil
        do {
            let data = try await store.api.rank()
            sections = data
            if !data.isEmpty && !data.contains(where: { $0.key == selectedKey }) {
                selectedKey = data[0].key
            }
        } catch {
            self.error = (error as? ApiError)?.message ?? error.localizedDescription
        }
        loading = false
    }
}

private struct RankRowView: View {
    let movie: Movie
    let rank: Int

    private var rankColor: Color {
        switch rank {
        case 1: return AisouTheme.accent
        case 2: return AisouTheme.warm
        case 3: return AisouTheme.gold
        default: return AisouTheme.muted
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Text("\(rank)")
                .font(.system(size: 18, weight: .heavy))
                .foregroundColor(rankColor)
                .frame(width: 26)
            RemoteImage(url: movie.poster)
                .frame(width: 54, height: 76)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(movie.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(AisouTheme.text)
                    .lineLimit(1)
                Text(aisouMovieMeta(movie))
                    .font(.system(size: 11))
                    .foregroundColor(AisouTheme.muted)
                    .lineLimit(1)
                if let score = movie.score, score > 0 {
                    Text("评分 " + String(format: "%.1f", score))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(AisouTheme.gold)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text("热度").font(.system(size: 10)).foregroundColor(AisouTheme.faint)
                Text(aisouFormatHits(movie.hits))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(AisouTheme.accent)
            }
        }
        .padding(10)
        .aisouCard(radius: 12)
    }
}

// MARK: - News

struct NewsView: View {
    @EnvironmentObject var store: AisouStore
    let onNews: (String) -> Void

    @State private var items: [NewsItem] = []
    @State private var total = 0
    @State private var page = 1
    @State private var hasMore = false
    @State private var loading = true
    @State private var error: String? = nil
    @State private var loadToken = UUID()
    @State private var reloadNonce = 0

    var body: some View {
        VStack(spacing: 0) {
            TopBarView(title: "影视资讯", actions: {
                Button {
                    reloadNonce += 1
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(AisouTheme.muted)
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
            })

            if loading && items.isEmpty {
                LoadingView()
            } else if let err = error, items.isEmpty {
                ErrorStateView(message: "加载失败：\(err)") { reloadNonce += 1 }
            } else if items.isEmpty {
                EmptyStateView(icon: "newspaper", title: "暂无资讯", sub: "稍后再来看看")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("最新资讯")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(AisouTheme.text)
                            Spacer()
                            Text("共 \(total) 篇")
                                .font(.system(size: 11))
                                .foregroundColor(AisouTheme.faint)
                        }
                        .padding(.top, 2)
                        .padding(.bottom, 2)

                        ForEach(items) { item in
                            NewsCardView(item: item)
                                .onTapGesture { onNews(item.id) }
                                .onAppear {
                                    if item.id == items.last?.id { loadMore() }
                                }
                        }

                        if hasMore {
                            HStack {
                                Spacer()
                                if loading {
                                    ProgressView().tint(AisouTheme.accent)
                                } else {
                                    Button("加载更多") { loadMore() }
                                        .font(.system(size: 12))
                                        .foregroundColor(AisouTheme.text)
                                        .padding(.horizontal, 18)
                                        .padding(.vertical, 9)
                                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
                                        .buttonStyle(.plain)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 10)
                        } else {
                            HStack {
                                Spacer()
                                Text("— 已经到底了 —")
                                    .font(.system(size: 11))
                                    .foregroundColor(AisouTheme.faint)
                                Spacer()
                            }
                            .padding(.vertical, 12)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
        }
        .background(AisouTheme.bg)
        .task(id: reloadNonce) { await loadFirst() }
    }

    private func loadFirst() async {
        let token = UUID()
        loadToken = token
        loading = true
        error = nil
        items = []
        page = 1
        hasMore = false
        do {
            let r = try await store.api.news(page: 1, limit: 20)
            guard loadToken == token else { return }
            items = r.items
            total = r.total
            page = r.page
            hasMore = r.hasMore
        } catch {
            guard loadToken == token else { return }
            self.error = (error as? ApiError)?.message ?? error.localizedDescription
        }
        guard loadToken == token else { return }
        loading = false
    }

    private func loadMore() {
        if loading || !hasMore { return }
        let token = loadToken
        loading = true
        error = nil
        Task {
            do {
                let r = try await store.api.news(page: page + 1, limit: 20)
                guard loadToken == token else { return }
                items.append(contentsOf: r.items)
                total = r.total
                page = r.page
                hasMore = r.hasMore
            } catch {
                guard loadToken == token else { return }
                self.error = (error as? ApiError)?.message ?? error.localizedDescription
            }
            guard loadToken == token else { return }
            loading = false
        }
    }
}

private struct NewsCardView: View {
    let item: NewsItem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if !item.poster.isEmpty && !item.poster.contains("notu") {
                RemoteImage(url: item.poster)
                    .frame(width: 104, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(AisouTheme.text)
                    .lineLimit(2)
                    .lineSpacing(2)
                if !item.blurb.isEmpty {
                    Text(item.blurb)
                        .font(.system(size: 11))
                        .foregroundColor(AisouTheme.muted)
                        .lineLimit(2)
                        .lineSpacing(2)
                }
                Text([item.timeText, item.source, item.author].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 10))
                    .foregroundColor(AisouTheme.faint)
                    .lineLimit(1)
                    .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .aisouCard(radius: 14)
    }
}

struct NewsDetailView: View {
    @EnvironmentObject var store: AisouStore
    let newsId: String
    let onBack: () -> Void
    let onMovie: (String) -> Void
    let onOpenNews: (String) -> Void

    @State private var article: NewsArticle? = nil
    @State private var loading = true
    @State private var error: String? = nil
    @State private var reloadNonce = 0

    var body: some View {
        VStack(spacing: 0) {
            TopBarView(title: "资讯详情", onBack: onBack)
            if loading && article == nil {
                LoadingView()
            } else if let err = error, article == nil {
                ErrorStateView(message: "加载失败：\(err)") { reloadNonce += 1 }
            } else if let a = article {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(a.title)
                            .font(.system(size: 21, weight: .heavy))
                            .foregroundColor(AisouTheme.text)
                            .lineSpacing(4)
                        let metaParts: [String] = [
                            a.source.isEmpty ? nil : "来源：\(a.source)",
                            a.author.isEmpty ? nil : a.author,
                            a.timeText.isEmpty ? nil : a.timeText
                        ].compactMap { $0 }
                        Text(metaParts.joined(separator: " · "))
                            .font(.system(size: 11))
                            .foregroundColor(AisouTheme.faint)
                        if !a.poster.isEmpty && !a.poster.contains("notu") {
                            RemoteImage(url: a.poster)
                                .frame(height: 180)
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        if a.paragraphs.isEmpty && !a.blurb.isEmpty {
                            Text(a.blurb)
                                .font(.system(size: 14))
                                .foregroundColor(AisouTheme.text.opacity(0.88))
                                .lineSpacing(8)
                        }
                        ForEach(Array(a.paragraphs.enumerated()), id: \.offset) { _, p in
                            Text(p)
                                .font(.system(size: 14))
                                .foregroundColor(AisouTheme.text.opacity(0.88))
                                .lineSpacing(8)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if !a.tags.isEmpty {
                            Text(a.tags.map { "#\($0)" }.joined(separator: "  "))
                                .font(.system(size: 12))
                                .foregroundColor(AisouTheme.muted)
                                .padding(.top, 2)
                        }
                        if !a.relatedMovies.isEmpty {
                            Text("文中提及影片")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(AisouTheme.text)
                                .padding(.top, 4)
                            LazyVGrid(columns: aisouThreeColumns, spacing: 12) {
                                ForEach(a.relatedMovies) { m in
                                    PosterCard(movie: m)
                                        .onTapGesture { onMovie(m.id) }
                                }
                            }
                        }
                        if let prev = a.prev {
                            Button {
                                onOpenNews(prev.id)
                            } label: {
                                HStack {
                                    Text("上一篇").font(.system(size: 11)).foregroundColor(AisouTheme.faint)
                                    Text(prev.title)
                                        .font(.system(size: 13))
                                        .foregroundColor(AisouTheme.text)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(12)
                                .aisouCard(radius: 12)
                            }
                            .buttonStyle(.plain)
                        }
                        if let next = a.next {
                            Button {
                                onOpenNews(next.id)
                            } label: {
                                HStack {
                                    Text("下一篇").font(.system(size: 11)).foregroundColor(AisouTheme.faint)
                                    Text(next.title)
                                        .font(.system(size: 13))
                                        .foregroundColor(AisouTheme.text)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(12)
                                .aisouCard(radius: 12)
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer(minLength: 24)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                }
            } else {
                LoadingView()
            }
        }
        .background(AisouTheme.bg)
        .task(id: "\(newsId)|\(reloadNonce)") { await load() }
    }

    private func load() async {
        loading = true
        error = nil
        article = nil
        do {
            article = try await store.api.newsDetail(id: newsId)
        } catch {
            self.error = (error as? ApiError)?.message ?? error.localizedDescription
        }
        loading = false
    }
}

// MARK: - Topics

struct TopicsView: View {
    @EnvironmentObject var store: AisouStore
    let onBack: () -> Void
    let onTopic: (String) -> Void

    @State private var topics: [Topic] = []
    @State private var loading = true
    @State private var error: String? = nil
    @State private var reloadNonce = 0

    var body: some View {
        VStack(spacing: 0) {
            TopBarView(title: "专题", onBack: onBack, actions: {
                Button {
                    reloadNonce += 1
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(AisouTheme.muted)
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
            })
            if loading && topics.isEmpty {
                LoadingView()
            } else if let err = error, topics.isEmpty {
                ErrorStateView(message: "加载失败：\(err)") { reloadNonce += 1 }
            } else if topics.isEmpty {
                EmptyStateView(icon: "rectangle.stack", title: "暂无专题", sub: "共 0 个专辑")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("影片专辑 · 共 \(topics.count) 个专题")
                            .font(.system(size: 11))
                            .foregroundColor(AisouTheme.faint)
                        ForEach(topics) { topic in
                            Button {
                                onTopic(topic.id)
                            } label: {
                                HStack(spacing: 12) {
                                    if !topic.poster.isEmpty {
                                        RemoteImage(url: topic.poster)
                                            .frame(width: 112, height: 70)
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(topic.name)
                                            .font(.system(size: 15, weight: .bold))
                                            .foregroundColor(AisouTheme.text)
                                            .lineLimit(1)
                                        if !topic.blurb.isEmpty {
                                            Text(topic.blurb)
                                                .font(.system(size: 11))
                                                .foregroundColor(AisouTheme.muted)
                                                .lineLimit(2)
                                        }
                                        Text("共 \(topic.count) 部影片")
                                            .font(.system(size: 10))
                                            .foregroundColor(AisouTheme.faint)
                                    }
                                    Spacer(minLength: 4)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(AisouTheme.faint)
                                }
                                .padding(12)
                                .aisouCard(radius: 14)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
        }
        .background(AisouTheme.bg)
        .task(id: reloadNonce) { await load() }
    }

    private func load() async {
        loading = true
        error = nil
        do {
            topics = try await store.api.topics()
        } catch {
            self.error = (error as? ApiError)?.message ?? error.localizedDescription
        }
        loading = false
    }
}

struct TopicDetailView: View {
    @EnvironmentObject var store: AisouStore
    let topicId: String
    let onBack: () -> Void
    let onMovie: (String) -> Void

    @State private var topic: Topic? = nil
    @State private var loading = true
    @State private var error: String? = nil
    @State private var reloadNonce = 0

    var body: some View {
        VStack(spacing: 0) {
            TopBarView(title: (topic?.name.isEmpty == false ? (topic?.name ?? "专题详情") : "专题详情"), onBack: onBack)
            if loading && topic == nil {
                LoadingView()
            } else if let err = error, topic == nil {
                ErrorStateView(message: "加载失败：\(err)") { reloadNonce += 1 }
            } else if let t = topic {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !t.poster.isEmpty {
                            RemoteImage(url: t.poster)
                                .frame(height: 180)
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        Text(t.name)
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundColor(AisouTheme.text)
                        let sub = [t.subtitle, t.blurb, t.remarks, t.timeText].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !sub.isEmpty {
                            Text(sub)
                                .font(.system(size: 12))
                                .foregroundColor(AisouTheme.muted)
                                .lineSpacing(4)
                        }
                        ForEach(Array(t.paragraphs.enumerated()), id: \.offset) { _, p in
                            Text(p)
                                .font(.system(size: 14))
                                .foregroundColor(AisouTheme.text.opacity(0.88))
                                .lineSpacing(7)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text("专题影片（共 \(t.movies.count) 部）")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(AisouTheme.text)
                            .padding(.top, 4)
                        if t.movies.isEmpty {
                            Text("该专题暂未收录影片")
                                .font(.system(size: 13))
                                .foregroundColor(AisouTheme.muted)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 40)
                        } else {
                            LazyVGrid(columns: aisouThreeColumns, spacing: 12) {
                                ForEach(t.movies) { m in
                                    PosterCard(movie: m)
                                        .onTapGesture { onMovie(m.id) }
                                }
                            }
                        }
                        Spacer(minLength: 24)
                    }
                    .padding(.horizontal, 16)
                }
            } else {
                LoadingView()
            }
        }
        .background(AisouTheme.bg)
        .task(id: "\(topicId)|\(reloadNonce)") { await load() }
    }

    private func load() async {
        loading = true
        error = nil
        topic = nil
        do {
            topic = try await store.api.topic(id: topicId)
        } catch {
            self.error = (error as? ApiError)?.message ?? error.localizedDescription
        }
        loading = false
    }
}

// MARK: - Gbook

struct GbookView: View {
    @EnvironmentObject var store: AisouStore
    let onBack: () -> Void

    @State private var items: [GbookMessage] = []
    @State private var total = 0
    @State private var page = 1
    @State private var hasMore = false
    @State private var notice = ""
    @State private var loading = true
    @State private var loadingMore = false
    @State private var error: String? = nil
    @State private var reloadNonce = 0
    @State private var name = ""
    @State private var content = ""
    @State private var sending = false
    @State private var submitError: String? = nil
    @State private var submitOk: String? = nil

    var body: some View {
        VStack(spacing: 0) {
            TopBarView(title: "求片留言", onBack: onBack)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("在线留言 / 求片")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(AisouTheme.text)
                        Text(store.loggedIn
                             ? "已登录：\(store.member?.displayName ?? "")（昵称留空时显示会员昵称）"
                             : "请留下昵称和您想看的影片，管理员会尽快处理")
                            .font(.system(size: 11))
                            .foregroundColor(AisouTheme.muted)
                        TextField("昵称（可选）", text: $name)
                            .font(.system(size: 13))
                            .foregroundColor(AisouTheme.text)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(AisouTheme.surface2)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .onChange(of: name) { v in
                                if v.count > 20 { name = String(v.prefix(20)) }
                            }
                        TextField("输入留言或求片内容，不超过 200 字", text: $content, axis: .vertical)
                            .font(.system(size: 13))
                            .foregroundColor(AisouTheme.text)
                            .lineLimit(3...5)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(AisouTheme.surface2)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .onChange(of: content) { v in
                                if v.count > 200 { content = String(v.prefix(200)) }
                            }
                        HStack {
                            if let submitError = submitError {
                                Text(submitError).font(.system(size: 11)).foregroundColor(AisouTheme.accent)
                            } else if let submitOk = submitOk {
                                Text(submitOk).font(.system(size: 11)).foregroundColor(AisouTheme.green)
                            }
                            Spacer()
                            Text("\(content.count)/200")
                                .font(.system(size: 11))
                                .foregroundColor(content.count >= 200 ? AisouTheme.accent : AisouTheme.faint)
                        }
                        Button {
                            submit()
                        } label: {
                            HStack {
                                if sending {
                                    ProgressView().tint(.white)
                                } else {
                                    Text("提交留言").font(.system(size: 14, weight: .bold))
                                }
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? AisouTheme.faint : AisouTheme.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(sending || content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(14)
                    .aisouCard(radius: 16)

                    if !notice.isEmpty {
                        Text(notice)
                            .font(.system(size: 11))
                            .foregroundColor(AisouTheme.faint)
                            .lineSpacing(3)
                    }

                    Text("全部留言（\(total)）")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(AisouTheme.text)

                    if loading && items.isEmpty {
                        LoadingView().frame(height: 140)
                    } else if let err = error, items.isEmpty {
                        ErrorStateView(message: "加载失败：\(err)") { reloadNonce += 1 }
                            .frame(height: 180)
                    } else if items.isEmpty {
                        EmptyStateView(icon: "bubble.left.and.bubble.right", title: "还没有留言", sub: "欢迎留言求片，管理员会尽快处理")
                            .frame(height: 170)
                    } else {
                        ForEach(items) { msg in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    Text(String(msg.name.prefix(1)))
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(AisouTheme.accent)
                                        .frame(width: 28, height: 28)
                                        .background(AisouTheme.accent.opacity(0.16))
                                        .clipShape(Circle())
                                    Text(msg.name)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(AisouTheme.text)
                                    Spacer()
                                    Text(msg.timeText)
                                        .font(.system(size: 10))
                                        .foregroundColor(AisouTheme.faint)
                                }
                                Text(msg.content)
                                    .font(.system(size: 13))
                                    .foregroundColor(AisouTheme.text.opacity(0.9))
                                    .lineSpacing(4)
                                    .fixedSize(horizontal: false, vertical: true)
                                if !msg.reply.isEmpty {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("管理员回复" + (msg.replyTimeText.isEmpty ? "" : " · \(msg.replyTimeText)"))
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(AisouTheme.accent)
                                        Text(msg.reply)
                                            .font(.system(size: 12))
                                            .foregroundColor(AisouTheme.muted)
                                            .lineSpacing(3)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(AisouTheme.surface2)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                            }
                            .padding(12)
                            .aisouCard(radius: 12)
                        }
                        if hasMore {
                            HStack {
                                Spacer()
                                if loadingMore {
                                    ProgressView().tint(AisouTheme.accent)
                                } else {
                                    Button("加载更多留言") { loadMore() }
                                        .font(.system(size: 12))
                                        .foregroundColor(AisouTheme.text)
                                        .padding(.horizontal, 18)
                                        .padding(.vertical, 9)
                                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
                                        .buttonStyle(.plain)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 8)
                        }
                    }
                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
            }
        }
        .background(AisouTheme.bg)
        .task(id: reloadNonce) { await loadFirst() }
    }

    private func loadFirst() async {
        loading = true
        error = nil
        do {
            let r = try await store.api.gbook(page: 1, limit: 20)
            items = r.items
            total = r.total
            page = r.page
            hasMore = r.hasMore
            notice = r.notice
        } catch {
            self.error = (error as? ApiError)?.message ?? error.localizedDescription
        }
        loading = false
    }

    private func loadMore() {
        if loadingMore || !hasMore { return }
        loadingMore = true
        Task {
            do {
                let r = try await store.api.gbook(page: page + 1, limit: 20)
                items.append(contentsOf: r.items)
                total = r.total
                page = r.page
                hasMore = r.hasMore
            } catch {
                store.showToast((error as? ApiError)?.message ?? "加载失败")
            }
            loadingMore = false
        }
    }

    private func submit() {
        if sending { return }
        let c = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if c.isEmpty {
            submitError = "请输入留言内容"
            return
        }
        sending = true
        submitError = nil
        submitOk = nil
        Task {
            do {
                let msg = try await store.api.gbookAdd(name: name, content: c)
                content = ""
                submitOk = msg
                store.showToast(msg)
                sending = false
                await loadFirst()
            } catch {
                sending = false
                submitError = (error as? ApiError)?.message ?? "提交失败"
            }
        }
    }
}

// MARK: - Search

struct SearchView: View {
    @EnvironmentObject var store: AisouStore
    let hotSearch: [String]
    let onBack: () -> Void
    let onMovie: (String) -> Void

    @State private var query = ""
    @State private var searched = false
    @State private var history: [String] = []
    @State private var items: [Movie] = []
    @State private var page = 1
    @State private var hasMore = false
    @State private var loading = false
    @State private var error: String? = nil
    @State private var loadToken = UUID()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(AisouTheme.text)
                        .frame(width: 38, height: 40)
                }
                .buttonStyle(.plain)
                HStack(spacing: 6) {
                    TextField("搜索电影、电视剧、综艺、动漫", text: $query)
                        .font(.system(size: 13))
                        .foregroundColor(AisouTheme.text)
                        .submitLabel(.search)
                        .onSubmit { doSearch(query) }
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Button {
                        doSearch(query)
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(AisouTheme.accent)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(AisouTheme.surface)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.trailing, 12)
            }
            .padding(.top, 10)
            .padding(.bottom, 6)

            if !searched {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !history.isEmpty {
                            HStack {
                                Text("搜索历史")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(AisouTheme.text)
                                Spacer()
                                Button("清空") {
                                    store.local.clearSearchHistory()
                                    history = []
                                }
                                .font(.system(size: 12))
                                .foregroundColor(AisouTheme.muted)
                                .buttonStyle(.plain)
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(history, id: \.self) { word in
                                        ChipButton(title: word, selected: false) { doSearch(word) }
                                    }
                                }
                            }
                        }
                        Text("热门搜索")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(AisouTheme.text)
                            .padding(.top, 4)
                        VStack(spacing: 0) {
                            ForEach(Array(hotSearch.enumerated()), id: \.offset) { idx, word in
                                Button {
                                    doSearch(word)
                                } label: {
                                    HStack(spacing: 10) {
                                        Text("\(idx + 1)")
                                            .font(.system(size: 15, weight: .heavy))
                                            .foregroundColor(idx == 0 ? AisouTheme.accent : (idx == 1 ? AisouTheme.warm : (idx == 2 ? AisouTheme.gold : AisouTheme.muted)))
                                            .frame(width: 24, alignment: .leading)
                                        Text(word)
                                            .font(.system(size: 14))
                                            .foregroundColor(AisouTheme.text)
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(AisouTheme.faint)
                                    }
                                    .padding(.vertical, 11)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Divider().background(AisouTheme.line)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            } else {
                if loading && items.isEmpty {
                    LoadingView()
                } else if let err = error, items.isEmpty {
                    ErrorStateView(message: "搜索失败：\(err)") { doSearch(query) }
                } else if items.isEmpty && !loading {
                    EmptyStateView(icon: "magnifyingglass", title: "没有找到相关影片", sub: "换个关键词再试试")
                } else {
                    ScrollView {
                        LazyVGrid(columns: aisouThreeColumns, spacing: 12) {
                            ForEach(items) { m in
                                PosterCard(movie: m)
                                    .onTapGesture { onMovie(m.id) }
                                    .onAppear {
                                        if m.id == items.last?.id { loadMore() }
                                    }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                        if hasMore {
                            if loading {
                                ProgressView().tint(AisouTheme.accent).padding(.vertical, 14)
                            } else {
                                Button("加载更多") { loadMore() }
                                    .font(.system(size: 12))
                                    .foregroundColor(AisouTheme.text)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 9)
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AisouTheme.line, lineWidth: 1))
                                    .buttonStyle(.plain)
                                    .padding(.vertical, 14)
                            }
                        } else {
                            Text("— 已经到底了 —")
                                .font(.system(size: 11))
                                .foregroundColor(AisouTheme.faint)
                                .padding(.vertical, 16)
                        }
                    }
                }
            }
        }
        .background(AisouTheme.bg)
        .onAppear {
            history = store.local.searchHistory()
        }
    }

    private func doSearch(_ word: String) {
        let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
        if w.isEmpty { return }
        query = w
        searched = true
        store.local.addSearch(w)
        history = store.local.searchHistory()
        let token = UUID()
        loadToken = token
        loading = true
        error = nil
        items = []
        page = 1
        hasMore = false
        Task {
            do {
                let r = try await store.api.search(wd: w, page: 1, limit: 24)
                guard loadToken == token else { return }
                items = r.items
                page = r.page
                hasMore = r.hasMore
            } catch {
                guard loadToken == token else { return }
                self.error = (error as? ApiError)?.message ?? "搜索失败"
            }
            guard loadToken == token else { return }
            loading = false
        }
    }

    private func loadMore() {
        if loading || !hasMore { return }
        let token = loadToken
        let w = query.trimmingCharacters(in: .whitespacesAndNewlines)
        loading = true
        error = nil
        Task {
            do {
                let r = try await store.api.search(wd: w, page: page + 1, limit: 24)
                guard loadToken == token else { return }
                items.append(contentsOf: r.items)
                page = r.page
                hasMore = r.hasMore
            } catch {
                guard loadToken == token else { return }
                self.error = (error as? ApiError)?.message ?? "加载失败"
            }
            guard loadToken == token else { return }
            loading = false
        }
    }
}
