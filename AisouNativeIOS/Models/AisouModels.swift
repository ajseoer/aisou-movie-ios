import Foundation

struct Category: Identifiable, Hashable {
    let key: String
    let name: String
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

    func toMovie() -> Movie {
        Movie(id: id, title: title, category: category, categoryName: categoryName, typeName: typeName,
              poster: poster, backdrop: backdrop, score: score, year: year, area: area, language: language,
              remarks: remarks, badge: remarks, genres: genres, synopsis: blurb, hits: hits, updatedAt: updatedAt)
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
}

struct PageResult {
    var items: [Movie] = []
    var page: Int = 1
    var hasMore: Bool = false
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
    static let appVersion = "3.0.0"
}
