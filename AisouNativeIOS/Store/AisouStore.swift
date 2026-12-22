import Foundation
import Combine

final class AisouLocalStore {
    private let defaults = UserDefaults.standard

    func favorites() -> [Movie] {
        guard let data = defaults.data(forKey: "aisou_favorites") else { return [] }
        return (try? JSONDecoder().decode([Movie].self, from: data)) ?? []
    }

    func isFavorite(_ id: String) -> Bool {
        favorites().contains { $0.id == id }
    }

    @discardableResult
    func toggleFavorite(_ movie: Movie) -> Bool {
        var list = favorites()
        if let idx = list.firstIndex(where: { $0.id == movie.id }) {
            list.remove(at: idx)
            saveFavorites(list)
            return false
        } else {
            list.insert(movie, at: 0)
            saveFavorites(Array(list.prefix(60)))
            return true
        }
    }

    private func saveFavorites(_ list: [Movie]) {
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: "aisou_favorites")
            defaults.synchronize()
        }
    }

    func history() -> [HistoryItem] {
        guard let data = defaults.data(forKey: "aisou_history") else { return [] }
        return (try? JSONDecoder().decode([HistoryItem].self, from: data)) ?? []
    }

    func addHistory(_ detail: MovieDetail, sourceIndex: Int, episodeIndex: Int) {
        let sources = detail.playableSources()
        let ep: Episode? = {
            if sources.indices.contains(sourceIndex),
               sources[sourceIndex].episodes.indices.contains(episodeIndex) {
                return sources[sourceIndex].episodes[episodeIndex]
            }
            return detail.episodes.indices.contains(episodeIndex) ? detail.episodes[episodeIndex] : nil
        }()
        let old = history()
        let existing = old.first { $0.movieId == detail.id }
        let sameEpisode = existing != nil && existing?.sourceIndex == sourceIndex && existing?.episodeIndex == episodeIndex
        var list = old.filter { $0.movieId != detail.id }
        list.insert(HistoryItem(movieId: detail.id, title: detail.title, poster: detail.poster,
                                episodeName: ep?.name ?? "", episodeIndex: episodeIndex,
                                sourceIndex: sourceIndex, updated: Date().timeIntervalSince1970,
                                position: sameEpisode ? existing?.position : nil,
                                duration: sameEpisode ? existing?.duration : nil), at: 0)
        saveHistory(Array(list.prefix(60)))
    }

    func updateHistoryProgress(movieId: String, sourceIndex: Int, episodeIndex: Int, position: Double, duration: Double) {
        var list = history()
        guard let idx = list.firstIndex(where: { $0.movieId == movieId && $0.sourceIndex == sourceIndex && $0.episodeIndex == episodeIndex }) else { return }
        var item = list[idx]
        var pos = position.isFinite ? max(0, position) : 0
        let dur = duration.isFinite ? max(0, duration) : 0
        if dur > 0 && pos >= dur - 3 { pos = 0 }
        item.position = pos
        item.duration = dur
        item.updated = Date().timeIntervalSince1970
        list[idx] = item
        saveHistory(list)
    }

    private func saveHistory(_ list: [HistoryItem]) {
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: "aisou_history")
            // 同步落盘，避免播放后立即退出/杀进程时记录丢失
            defaults.synchronize()
        }
    }

    func clearHistory() {
        defaults.removeObject(forKey: "aisou_history")
        defaults.synchronize()
    }

    func searchHistory() -> [String] {
        (defaults.stringArray(forKey: "aisou_search_history") ?? []).filter { !$0.isEmpty }
    }

    func addSearch(_ word: String) {
        let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
        if w.isEmpty { return }
        var list = searchHistory().filter { $0 != w }
        list.insert(w, at: 0)
        defaults.set(Array(list.prefix(12)), forKey: "aisou_search_history")
        defaults.synchronize()
    }

    func clearSearchHistory() {
        defaults.removeObject(forKey: "aisou_search_history")
        defaults.synchronize()
    }
}

@MainActor
final class AisouStore: ObservableObject {
    let api = AisouApi()
    let local = AisouLocalStore()

    @Published var home: HomeData? = nil
    @Published var homeLoading = false
    @Published var homeError: String? = nil
    @Published var member: Member? = nil
    @Published var loggedIn: Bool = false
    @Published var favorites: [Movie] = []
    @Published var history: [HistoryItem] = []
    @Published var toast: String? = nil

    init() {
        member = api.loadMember()
        loggedIn = !api.token.isEmpty
        favorites = local.favorites()
        history = local.history()
    }

    func showToast(_ text: String) {
        toast = text
        let current = text
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if self.toast == current { self.toast = nil }
        }
    }

    func bootstrap() async {
        await loadHome()
        if loggedIn {
            do {
                member = try await api.me()
            } catch let e as ApiError {
                if e.status == 401 {
                    api.clearAuth()
                    member = nil
                    loggedIn = false
                }
            } catch {}
        }
    }

    func loadHome() async {
        homeLoading = true
        homeError = nil
        do {
            home = try await api.home()
        } catch {
            homeError = (error as? ApiError)?.message ?? error.localizedDescription
        }
        homeLoading = false
    }

    func refreshAppSettings() async {
        await loadHome()
        if loggedIn {
            do {
                member = try await api.me()
            } catch let e as ApiError {
                if e.status == 401 {
                    api.clearAuth()
                    member = nil
                    loggedIn = false
                }
            } catch {}
        }
        if let err = homeError {
            showToast("刷新失败：\(err)")
        } else {
            showToast("APP设置已刷新")
        }
    }

    func login(account: String, password: String) async throws -> Member {
        let m = try await api.login(account: account, password: password)
        member = m
        loggedIn = true
        return m
    }

    func register(account: String, password: String, passwordConfirm: String, nickname: String) async throws -> Member {
        let m = try await api.register(account: account, password: password, passwordConfirm: passwordConfirm, nickname: nickname)
        member = m
        loggedIn = true
        return m
    }

    func logout() async {
        await api.logout()
        member = nil
        loggedIn = false
    }

    func refreshMember() async {
        do {
            member = try await api.me()
            showToast("会员信息已更新")
        } catch {
            showToast((error as? ApiError)?.message ?? "刷新失败")
        }
    }

    @discardableResult
    func toggleFavorite(_ movie: Movie) -> Bool {
        let added = local.toggleFavorite(movie)
        favorites = local.favorites()
        return added
    }

    func addHistory(_ detail: MovieDetail, sourceIndex: Int, episodeIndex: Int) {
        local.addHistory(detail, sourceIndex: sourceIndex, episodeIndex: episodeIndex)
        history = local.history()
    }

    func updateHistoryProgress(movieId: String, sourceIndex: Int, episodeIndex: Int, position: Double, duration: Double) {
        local.updateHistoryProgress(movieId: movieId, sourceIndex: sourceIndex, episodeIndex: episodeIndex, position: position, duration: duration)
    }

    func reloadLocal() {
        favorites = local.favorites()
        history = local.history()
    }

    func clearHistory() {
        local.clearHistory()
        history = []
    }
}
