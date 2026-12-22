import Foundation

struct TypeOption: Codable, Hashable, Identifiable {
    var id: Int
    var name: String
}

struct Category: Identifiable, Hashable {
    let key: String
    let name: String
    var rootId: Int = 0
    var subtypes: [TypeOption] = []
    var id: String { key }
}

struct Movie: Identifiable, Codable, Equatable, Hashable {
    var id: String = ""
    var title: String = ""
    var category: String = ""
    var categoryName: String = ""
    var typeName: String = ""
    var poster: String = ""
    var backdrop: String = ""
    var score: Double? = nil
    var year: Int? = nil
    var area: String? = nil
    var language: String? = nil
    var remarks: String = ""
    var badge: String = ""
    var genres: [String] = []
    var synopsis: String = ""
    var hits: Int = 0
    var updatedAt: String = ""
    var typeId: Int? = nil
    var rank: Int? = nil
}

struct Episode: Identifiable, Codable, Equatable, Hashable {
    var index: Int = 0
    var name: String = ""
    var url: String = ""
    var pageURL: String = ""
    var isDirect: Bool = false
    var id: Int { index }
}

struct Source: Codable, Equatable, Hashable {
    var name: String = ""
    var label: String = ""
    var directCount: Int = 0
    var episodes: [Episode] = []
}

struct MovieDetail: Codable, Equatable {
    var id: String = ""
    var title: String = ""
    var category: String = ""
    var categoryName: String = ""
    var typeName: String = ""
    var poster: String = ""
    var backdrop: String = ""
    var score: Double? = nil
    var year: Int? = nil
    var area: String? = nil
    var language: String? = nil
    var remarks: String = ""
    var total: Int? = nil
    var hits: Int = 0
    var director: String? = nil
    var actors: [String] = []
    var genres: [String] = []
    var blurb: String = ""
    var content: String = ""
    var updatedAt: String = ""
    var detailPageURL: String = ""
    var playPageURL: String = ""
    var locked: Bool = true
    var lockReason: String? = nil
    var hasDirectPlayback: Bool = false
    var sources: [Source] = []
    var episodes: [Episode] = []
    var related: [Movie] = []
    var typeId: Int = 0

    func toMovie() -> Movie {
        Movie(id: id, title: title, category: category, categoryName: categoryName, typeName: typeName,
              poster: poster, backdrop: backdrop, score: score, year: year, area: area, language: language,
              remarks: remarks, badge: remarks, genres: genres, synopsis: blurb, hits: hits, updatedAt: updatedAt,
              typeId: typeId)
    }

    func playableSources() -> [Source] {
        let direct = sources.compactMap { s -> Source? in
            let eps = s.episodes.filter { $0.isDirect }
            if eps.isEmpty { return nil }
            var copy = s
            copy.episodes = eps
            copy.directCount = eps.count
            return copy
        }
        if !direct.isEmpty { return direct }
        let eps = episodes.filter { $0.isDirect }
        if !eps.isEmpty {
            return [Source(name: "线路", label: "原生线路", directCount: eps.count, episodes: eps)]
        }
        return []
    }
}

struct Member: Codable, Equatable {
    var id: String = ""
    var account: String = ""
    var nickname: String = ""
    var isMember: Bool = false
    var level: Int = 0
    var expiresAt: String? = nil
    var isPermanent: Bool = false
    var daysLeft: Int? = nil
    var createdAt: String = ""
    var lastLoginAt: String? = nil

    var displayName: String {
        let nick = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return nick.isEmpty ? account : nick
    }
}

struct HomeSection: Identifiable, Equatable {
    var id: String = ""
    var title: String = ""
    var subtitle: String = ""
    var category: String = ""
    var style: String = "poster"
    var items: [Movie] = []
}

struct HomeData: Equatable {
    var featured: [Movie] = []
    var sections: [HomeSection] = []
    var categories: [Category] = []
    var hotSearch: [String] = []
}

struct PageResult {
    var items: [Movie] = []
    var page: Int = 1
    var hasMore: Bool = false
}

struct FilterOption: Identifiable, Hashable {
    var key: String
    var name: String
    var id: String { key }
}

struct FiltersData {
    var types: [TypeOption] = []
    var areas: [FilterOption] = []
    var sorts: [FilterOption] = []
}

struct RankSection: Identifiable, Equatable {
    var key: String = ""
    var name: String = ""
    var title: String = ""
    var items: [Movie] = []
    var id: String { key }
}

struct NewsItem: Identifiable, Equatable {
    var id: String = ""
    var title: String = ""
    var blurb: String = ""
    var poster: String = ""
    var source: String = ""
    var author: String = ""
    var time: Double = 0
    var timeText: String = ""
    var hits: Int = 0
    var tags: [String] = []
}

struct ArticleRef: Equatable {
    var id: String = ""
    var title: String = ""
}

struct NewsArticle: Equatable {
    var id: String = ""
    var title: String = ""
    var blurb: String = ""
    var poster: String = ""
    var source: String = ""
    var author: String = ""
    var timeText: String = ""
    var tags: [String] = []
    var paragraphs: [String] = []
    var relatedMovies: [Movie] = []
    var prev: ArticleRef? = nil
    var next: ArticleRef? = nil
}

struct NewsPage {
    var items: [NewsItem] = []
    var page: Int = 1
    var hasMore: Bool = false
    var total: Int = 0
}

struct Topic: Identifiable, Equatable {
    var id: String = ""
    var name: String = ""
    var subtitle: String = ""
    var blurb: String = ""
    var remarks: String = ""
    var poster: String = ""
    var timeText: String = ""
    var hits: Int = 0
    var count: Int = 0
    var paragraphs: [String] = []
    var movies: [Movie] = []
}

struct GbookMessage: Identifiable, Equatable {
    var id: String = ""
    var name: String = ""
    var content: String = ""
    var timeText: String = ""
    var reply: String = ""
    var replyTimeText: String = ""
}

struct GbookPage {
    var items: [GbookMessage] = []
    var page: Int = 1
    var hasMore: Bool = false
    var total: Int = 0
    var notice: String = ""
}

struct HistoryItem: Codable, Identifiable, Equatable {
    var movieId: String
    var title: String
    var poster: String
    var episodeName: String
    var episodeIndex: Int
    var sourceIndex: Int
    var updated: Double
    var id: String { movieId }
}

struct PlayerRoute: Identifiable {
    let id = UUID()
    let movie: MovieDetail
    let sourceIndex: Int
    let episodeIndex: Int
}

struct ApiError: LocalizedError {
    let message: String
    let status: Int
    init(_ message: String, _ status: Int = 0) {
        self.message = message
        self.status = status
    }
    var errorDescription: String? { message }
}

enum AisouConstants {
    static let site = "https://movie.ainiseo.com"
    static let apiBase = "https://movie.ainiseo.com/app-api.php"
    static let appVersion = "4.0.8"
    static let appBuild = 48
    static let wechat = "aisoboke"
}

struct AppUpdateInfo: Decodable {
    let versionName: String?
    let versionCode: Int?
    let androidUrl: String?
    let iosUrl: String?
    let notes: String?
    let updatedAt: String?
    let pageUrl: String?
}

enum AppUpdate {
    static let latestURL = "https://movie.ainiseo.com/app/latest.json"
    static let downloadPage = "https://movie.ainiseo.com/app/"

    static func fetch() async -> AppUpdateInfo? {
        let ts = Int(Date().timeIntervalSince1970 * 1000)
        guard let url = URL(string: "\(latestURL)?t=\(ts)") else { return nil }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = 8
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            return try JSONDecoder().decode(AppUpdateInfo.self, from: data)
        } catch {
            return nil
        }
    }

    static func evaluate(_ info: AppUpdateInfo?) -> Bool {
        guard let info = info else { return false }
        let defaults = UserDefaults.standard
        let savedVersion = defaults.string(forKey: "aisou_update_app_version") ?? ""
        let savedSignature = defaults.string(forKey: "aisou_update_signature") ?? ""
        let signature = signatureOf(info)
        let versionNewer = isVersionNewer(info)
        if savedVersion != AisouConstants.appVersion || savedSignature.isEmpty {
            defaults.set(AisouConstants.appVersion, forKey: "aisou_update_app_version")
            defaults.set(signature, forKey: "aisou_update_signature")
            return versionNewer
        }
        return versionNewer || savedSignature != signature
    }

    static func hasUpdate(_ info: AppUpdateInfo?) -> Bool {
        guard let info = info else { return false }
        return isVersionNewer(info)
    }

    private static func isVersionNewer(_ info: AppUpdateInfo) -> Bool {
        if let code = info.versionCode, code > AisouConstants.appBuild { return true }
        if let name = info.versionName, compareVersion(name, AisouConstants.appVersion) > 0 { return true }
        return false
    }

    private static func signatureOf(_ info: AppUpdateInfo) -> String {
        return [
            info.versionName ?? "",
            String(info.versionCode ?? 0),
            info.updatedAt ?? "",
            info.notes ?? "",
            info.androidUrl ?? "",
            info.iosUrl ?? "",
            info.pageUrl ?? ""
        ].joined(separator: "|")
    }

    static func openURL(_ info: AppUpdateInfo?) -> URL? {
        let direct = (info?.iosUrl ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if direct.lowercased().hasPrefix("http"), let u = URL(string: direct) { return u }
        let page = (info?.pageUrl ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return URL(string: page.isEmpty ? downloadPage : page)
    }

    private static func compareVersion(_ a: String, _ b: String) -> Int {
        let pa = a.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "v", with: "", options: .caseInsensitive).split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "v", with: "", options: .caseInsensitive).split(separator: ".").map { Int($0) ?? 0 }
        let count = max(pa.count, pb.count)
        for i in 0..<count {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }
}
