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
        return HomeData(
            featured: parseMovies(r["featured"] as? [[String: Any]]),
            sections: parseSections(r["sections"] as? [[String: Any]]),
            categories: parseCategories(r["categories"] as? [[String: Any]])
        )
    }

    func list(category: String, page: Int, sort: String, wd: String = "") async throws -> PageResult {
        let r = try await request("list", params: ["category": category, "page": String(page), "limit": "24", "sort": sort, "wd": wd])
        return PageResult(items: parseMovies(r["items"] as? [[String: Any]]),
                          page: intValue(r["page"]) ?? page,
                          hasMore: boolValue(r["hasMore"]))
    }

    func search(wd: String, page: Int = 1) async throws -> PageResult {
        let r = try await request("search", params: ["wd": wd, "page": String(page), "limit": "24"])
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
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw ApiError(error.localizedDescription.isEmpty ? "无法连接服务器，请检查网络" : error.localizedDescription)
        }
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

    private func parseSections(_ arr: [[String: Any]]?) -> [HomeSection] {
        guard let arr = arr else { return [] }
        return arr.map { o in
            HomeSection(id: str(o["id"]), title: str(o["title"]), subtitle: str(o["subtitle"]),
                        category: str(o["category"]), style: str(o["style"], fallback: "poster"),
                        items: parseMovies(o["items"] as? [[String: Any]]))
        }
    }

    private func parseCategories(_ arr: [[String: Any]]?) -> [Category] {
        var out: [Category] = [Category(key: "all", name: "全部")]
        (arr ?? []).forEach { o in
            let key = str(o["key"])
            if !key.isEmpty { out.append(Category(key: key, name: str(o["name"], fallback: key))) }
        }
        return out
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
            updatedAt: str(o["updatedAt"])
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
            related: parseMovies(o["related"] as? [[String: Any]])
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
