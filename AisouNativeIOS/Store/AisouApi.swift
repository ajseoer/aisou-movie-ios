import Foundation

final class AisouApi {
    private let defaults = UserDefaults.standard

    var token: String {
        get { defaults.string(forKey: "aisou_token") ?? "" }
        set { defaults.set(newValue, forKey: "aisou_token") }
    }

    func saveMember(_ m: Member) {
        if let data = try? JSONEncoder().encode(m) {
            defaults.set(data, forKey: "aisou_member")
        }
    }

    func loadMember() -> Member? {
        guard let data = defaults.data(forKey: "aisou_member") else { return nil }
        return try? JSONDecoder().decode(Member.self, from: data)
    }

    func clearAuth() {
        defaults.removeObject(forKey: "aisou_token")
        defaults.removeObject(forKey: "aisou_member")
    }

    func home() async throws -> HomeData {
        let r = try await request("home")
        var hot: [String] = []
        for v in (r["hotSearch"] as? [Any] ?? []) {
            let s = str(v).trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { hot.append(s) }
        }
        return HomeData(
            featured: parseMovies(r["featured"] as? [[String: Any]]),
            sections: parseSections(r["sections"] as? [[String: Any]]),
            categories: parseCategories(r["categories"] as? [[String: Any]]),
            hotSearch: hot
        )
    }

    func filters(category: String) async throws -> FiltersData {
        let r = try await request("filters", params: ["category": category])
        let types = parseTypeOptions(r["types"] as? [[String: Any]])
        let areas = (r["areas"] as? [[String: Any]] ?? []).compactMap { o -> FilterOption? in
            let key = str(o["key"])
            let name = str(o["name"], fallback: key)
            return FilterOption(key: key, name: name)
        }
        let sorts = (r["sorts"] as? [[String: Any]] ?? []).compactMap { o -> FilterOption? in
            let key = str(o["key"])
            let name = str(o["name"], fallback: key)
            return FilterOption(key: key, name: name)
        }
        return FiltersData(types: types, areas: areas, sorts: sorts)
    }

    func list(category: String, typeId: Int = 0, area: String = "", sort: String = "time", page: Int = 1, limit: Int = 24) async throws -> PageResult {
        var params: [String: String] = [
            "category": category,
            "page": String(page),
            "limit": String(limit),
            "sort": sort
        ]
        if typeId > 0 { params["type"] = String(typeId) }
        if !area.isEmpty { params["area"] = area }
        let r = try await request("list", params: params)
        return PageResult(items: parseMovies(r["items"] as? [[String: Any]]),
                          page: intValue(r["page"]) ?? page,
                          hasMore: boolValue(r["hasMore"]))
    }

    func search(wd: String, page: Int = 1, limit: Int = 24) async throws -> PageResult {
        let r = try await request("search", params: ["wd": wd, "page": String(page), "limit": String(limit)])
        return PageResult(items: parseMovies(r["items"] as? [[String: Any]]),
                          page: intValue(r["page"]) ?? page,
                          hasMore: boolValue(r["hasMore"]))
    }

    func detail(id: String) async throws -> (MovieDetail, Member?) {
        let r = try await request("detail", params: ["id": id])
        guard let m = r["movie"] as? [String: Any] else { throw ApiError("影片不存在") }
        let detail = parseDetail(m)
        var member: Member? = nil
        if let md = r["member"] as? [String: Any] {
            let parsed = parseMember(md)
            member = parsed
            saveMember(parsed)
        }
        return (detail, member)
    }

    func rank() async throws -> [RankSection] {
        let r = try await request("rank")
        return (r["sections"] as? [[String: Any]] ?? []).map { o in
            RankSection(key: str(o["key"]), name: str(o["name"]), title: str(o["title"]),
                        items: parseMovies(o["items"] as? [[String: Any]]))
        }
    }

    func news(page: Int = 1, limit: Int = 20) async throws -> NewsPage {
        let r = try await request("news", params: ["page": String(page), "limit": String(limit)])
        let items = (r["items"] as? [[String: Any]] ?? []).map { parseNewsItem($0) }
        return NewsPage(items: items, page: intValue(r["page"]) ?? page,
                        hasMore: boolValue(r["hasMore"]), total: intValue(r["total"]) ?? 0)
    }

    func newsDetail(id: String) async throws -> NewsArticle {
        let r = try await request("news_detail", params: ["id": id])
        guard let o = r["article"] as? [String: Any] else { throw ApiError("资讯不存在") }
        return parseNewsArticle(o)
    }

    func topics() async throws -> [Topic] {
        let r = try await request("topics")
        return (r["items"] as? [[String: Any]] ?? []).map { parseTopic($0) }
    }

    func topic(id: String) async throws -> Topic {
        let r = try await request("topic", params: ["id": id])
        guard let o = r["topic"] as? [String: Any] else { throw ApiError("专题不存在") }
        return parseTopic(o)
    }

    func gbook(page: Int = 1, limit: Int = 20) async throws -> GbookPage {
        let r = try await request("gbook", params: ["page": String(page), "limit": String(limit)])
        let items = (r["items"] as? [[String: Any]] ?? []).map { o -> GbookMessage in
            GbookMessage(id: str(o["id"]),
                         name: str(o["name"]).isEmpty ? "影迷" : str(o["name"]),
                         content: str(o["content"]),
                         timeText: str(o["timeText"]),
                         reply: str(o["reply"]),
                         replyTimeText: str(o["replyTimeText"]))
        }
        return GbookPage(items: items, page: intValue(r["page"]) ?? page,
                         hasMore: boolValue(r["hasMore"]), total: intValue(r["total"]) ?? 0,
                         notice: str(r["notice"]))
    }

    func gbookAdd(name: String, content: String) async throws -> String {
        let r = try await request("gbook_add", body: [
            "name": name.trimmingCharacters(in: .whitespacesAndNewlines),
            "content": content.trimmingCharacters(in: .whitespacesAndNewlines)
        ])
        return str(r["message"], fallback: "留言已提交")
    }

    func login(account: String, password: String) async throws -> Member {
        let r = try await request("login", body: ["account": account.trimmingCharacters(in: .whitespacesAndNewlines), "password": password])
        guard let t = r["token"] as? String, !t.isEmpty else { throw ApiError("登录失败：服务器未返回登录凭证") }
        let member = parseMember(r["member"] as? [String: Any] ?? [:])
        token = t
        saveMember(member)
        return member
    }

    func register(account: String, password: String, passwordConfirm: String, nickname: String) async throws -> Member {
        let r = try await request("register", body: [
            "account": account.trimmingCharacters(in: .whitespacesAndNewlines),
            "password": password,
            "password_confirm": passwordConfirm,
            "nickname": nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        ])
        guard let t = r["token"] as? String, !t.isEmpty else { throw ApiError("注册失败：服务器未返回登录凭证") }
        let member = parseMember(r["member"] as? [String: Any] ?? [:])
        token = t
        saveMember(member)
        return member
    }

    func me() async throws -> Member {
        let r = try await request("me")
        let m = parseMember(r["member"] as? [String: Any] ?? [:])
        saveMember(m)
        return m
    }

    func logout() async {
        if !token.isEmpty {
            _ = try? await request("logout")
        }
        clearAuth()
    }

    private func request(_ action: String, params: [String: String] = [:], body: [String: Any]? = nil) async throws -> [String: Any] {
        var comps = URLComponents(string: AisouConstants.apiBase)!
        var items = [URLQueryItem(name: "action", value: action)]
        params.forEach { items.append(URLQueryItem(name: $0.key, value: $0.value)) }
        comps.queryItems = items
        guard let url = comps.url else { throw ApiError("请求地址错误") }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 35
        if !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body = body {
            req.httpMethod = "POST"
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        let attempts = body == nil ? 3 : 1
        let (data, response) = try await fetchWithRetry(req, attempts: attempts)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if status >= 400 {
            let msg = (obj?["msg"] as? String)?.nonEmpty ?? (obj?["message"] as? String)?.nonEmpty ?? (obj?["error"] as? String)?.nonEmpty ?? "请求失败（HTTP \(status)）"
            throw ApiError(msg, status)
        }
        guard let obj = obj else { throw ApiError("服务器返回为空（HTTP \(status)）", status) }
        if let ok = obj["ok"] as? Bool, !ok {
            throw ApiError((obj["msg"] as? String)?.nonEmpty ?? "请求失败", status)
        }
        return obj
    }

    private func fetchWithRetry(_ request: URLRequest, attempts: Int) async throws -> (Data, URLResponse) {
        var lastError: Error?
        for attempt in 0..<max(1, attempts) {
            var current = request
            if attempt > 0 {
                current.setValue("close", forHTTPHeaderField: "Connection")
            }
            do {
                return try await URLSession.shared.data(for: current)
            } catch {
                lastError = error
                if attempt < attempts - 1 {
                    let delay = UInt64(450_000_000) * UInt64(attempt + 1)
                    try? await Task.sleep(nanoseconds: delay)
                }
            }
        }
        throw ApiError(friendlyNetworkMessage(lastError))
    }

    private func friendlyNetworkMessage(_ error: Error?) -> String {
        guard let error = error else { return "无法连接服务器，请检查网络" }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain {
            switch ns.code {
            case NSURLErrorTimedOut:
                return "连接超时，请检查网络后重试"
            case NSURLErrorNotConnectedToInternet, NSURLErrorCannotFindHost,
                 NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed:
                return "网络不可用，请检查网络连接"
            case NSURLErrorNetworkConnectionLost:
                return "网络连接中断，请点击重试"
            default:
                break
            }
        }
        let msg = error.localizedDescription.lowercased()
        if msg.contains("connection") && (msg.contains("closed") || msg.contains("lost") || msg.contains("reset")) {
            return "网络连接中断，请点击重试"
        }
        if msg.contains("timeout") || msg.contains("timed out") {
            return "连接超时，请检查网络后重试"
        }
        return "无法连接服务器，请检查网络"
    }

    private func parseSections(_ arr: [[String: Any]]?) -> [HomeSection] {
        guard let arr = arr else { return [] }
        return arr.map { o in
            HomeSection(id: str(o["id"]), title: str(o["title"]), subtitle: str(o["subtitle"]),
                        category: str(o["category"]), style: str(o["style"], fallback: "poster"),
                        items: parseMovies(o["items"] as? [[String: Any]]))
        }
    }

    private func parseTypeOptions(_ arr: [[String: Any]]?) -> [TypeOption] {
        (arr ?? []).compactMap { o in
            let name = str(o["name"]).trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty { return nil }
            return TypeOption(id: intValue(o["id"]) ?? 0, name: name)
        }
    }

    private func parseCategories(_ arr: [[String: Any]]?) -> [Category] {
        (arr ?? []).compactMap { o in
            let key = str(o["key"])
            if key.isEmpty { return nil }
            return Category(key: key, name: str(o["name"], fallback: key),
                            rootId: intValue(o["rootId"]) ?? 0,
                            subtypes: parseTypeOptions(o["subtypes"] as? [[String: Any]]))
        }
    }

    private func parseMovies(_ arr: [[String: Any]]?) -> [Movie] {
        (arr ?? []).map { parseMovie($0) }
    }

    private func parseMovie(_ o: [String: Any]) -> Movie {
        Movie(
            id: str(o["id"]),
            title: str(o["title"]),
            category: str(o["category"]),
            categoryName: str(o["categoryName"]),
            typeName: str(o["typeName"]),
            poster: str(o["poster"]),
            backdrop: str(o["backdrop"]).nonEmpty ?? str(o["poster"]),
            score: doubleValue(o["score"]),
            year: intValue(o["year"]),
            area: (o["area"] as? String)?.nonEmpty,
            language: (o["language"] as? String)?.nonEmpty,
            remarks: str(o["remarks"]),
            badge: str(o["badge"]).nonEmpty ?? str(o["remarks"]),
            genres: stringList(o["genres"]),
            synopsis: str(o["synopsis"]),
            hits: intValue(o["hits"]) ?? 0,
            updatedAt: str(o["updatedAt"]),
            typeId: intValue(o["typeId"]),
            rank: intValue(o["rank"])
        )
    }

    private func parseEpisodes(_ arr: [[String: Any]]?) -> [Episode] {
        (arr ?? []).enumerated().map { idx, e in
            Episode(index: intValue(e["index"]) ?? (idx + 1),
                    name: str(e["name"], fallback: "第\(idx + 1)集"),
                    url: str(e["url"]),
                    pageURL: str(e["pageURL"]),
                    isDirect: boolValue(e["isDirect"]))
        }
    }

    private func parseDetail(_ o: [String: Any]) -> MovieDetail {
        let sources: [Source] = (o["sources"] as? [[String: Any]] ?? []).map { so in
            Source(name: str(so["name"]), label: str(so["label"]),
                   directCount: intValue(so["directCount"]) ?? 0,
                   episodes: parseEpisodes(so["episodes"] as? [[String: Any]]))
        }
        return MovieDetail(
            id: str(o["id"]),
            title: str(o["title"]),
            category: str(o["category"]),
            categoryName: str(o["categoryName"]),
            typeName: str(o["typeName"]),
            poster: str(o["poster"]),
            backdrop: str(o["backdrop"]).nonEmpty ?? str(o["poster"]),
            score: doubleValue(o["score"]),
            year: intValue(o["year"]),
            area: (o["area"] as? String)?.nonEmpty,
            language: (o["language"] as? String)?.nonEmpty,
            remarks: str(o["remarks"]),
            total: intValue(o["total"]),
            hits: intValue(o["hits"]) ?? 0,
            director: (o["director"] as? String)?.nonEmpty,
            actors: stringList(o["actors"]),
            genres: stringList(o["genres"]),
            blurb: str(o["blurb"]),
            content: str(o["content"]),
            updatedAt: str(o["updatedAt"]),
            detailPageURL: str(o["detailPageURL"]),
            playPageURL: str(o["playPageURL"]),
            locked: boolValue(o["locked"], fallback: true),
            lockReason: (o["lockReason"] as? String)?.nonEmpty,
            hasDirectPlayback: boolValue(o["hasDirectPlayback"]),
            sources: sources,
            episodes: parseEpisodes(o["episodes"] as? [[String: Any]]),
            related: parseMovies(o["related"] as? [[String: Any]]),
            typeId: intValue(o["typeId"]) ?? 0
        )
    }

    private func parseMember(_ o: [String: Any]) -> Member {
        Member(
            id: str(o["id"]),
            account: str(o["account"]),
            nickname: str(o["nickname"]).nonEmpty ?? str(o["account"]),
            isMember: boolValue(o["isMember"]),
            level: intValue(o["level"]) ?? 0,
            expiresAt: (o["expiresAt"] as? String)?.nonEmpty,
            isPermanent: boolValue(o["isPermanent"]),
            daysLeft: intValue(o["daysLeft"]),
            createdAt: str(o["createdAt"]),
            lastLoginAt: (o["lastLoginAt"] as? String)?.nonEmpty
        )
    }

    private func parseNewsItem(_ o: [String: Any]) -> NewsItem {
        NewsItem(
            id: str(o["id"]),
            title: str(o["title"]),
            blurb: str(o["blurb"]),
            poster: str(o["poster"]),
            source: str(o["source"]),
            author: str(o["author"]),
            time: doubleValue(o["time"]) ?? 0,
            timeText: str(o["timeText"]),
            hits: intValue(o["hits"]) ?? 0,
            tags: stringList(o["tags"])
        )
    }

    private func parseArticleRef(_ o: [String: Any]?) -> ArticleRef? {
        guard let o = o else { return nil }
        let id = str(o["id"])
        if id.isEmpty { return nil }
        return ArticleRef(id: id, title: str(o["title"]))
    }

    private func parseNewsArticle(_ o: [String: Any]) -> NewsArticle {
        NewsArticle(
            id: str(o["id"]),
            title: str(o["title"]),
            blurb: str(o["blurb"]),
            poster: str(o["poster"]),
            source: str(o["source"]),
            author: str(o["author"]),
            timeText: str(o["timeText"]),
            tags: stringList(o["tags"]),
            paragraphs: stringList(o["paragraphs"]),
            relatedMovies: parseMovies(o["relatedMovies"] as? [[String: Any]]),
            prev: parseArticleRef(o["prev"] as? [String: Any]),
            next: parseArticleRef(o["next"] as? [String: Any])
        )
    }

    private func parseTopic(_ o: [String: Any]) -> Topic {
        Topic(
            id: str(o["id"]),
            name: str(o["name"]),
            subtitle: str(o["subtitle"]),
            blurb: str(o["blurb"]),
            remarks: str(o["remarks"]),
            poster: str(o["poster"]),
            timeText: str(o["timeText"]),
            hits: intValue(o["hits"]) ?? 0,
            count: intValue(o["count"]) ?? 0,
            paragraphs: stringList(o["paragraphs"]),
            movies: parseMovies(o["movies"] as? [[String: Any]])
        )
    }

    private func str(_ v: Any?, fallback: String = "") -> String {
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return fallback
    }

    private func intValue(_ v: Any?) -> Int? {
        if v == nil || v is NSNull { return nil }
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String { return Int(s) }
        return nil
    }

    private func doubleValue(_ v: Any?) -> Double? {
        if v == nil || v is NSNull { return nil }
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return Double(s) }
        return nil
    }

    private func boolValue(_ v: Any?, fallback: Bool = false) -> Bool {
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.boolValue }
        if let s = v as? String { return s == "1" || s.lowercased() == "true" }
        return fallback
    }

    private func stringList(_ v: Any?) -> [String] {
        (v as? [Any] ?? []).compactMap { item in
            let s = str(item).trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? nil : s
        }
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
