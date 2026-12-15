import Foundation

/// get_account, manage_account, and get_usage: the user's ManyMotions account through AccountService and the ManyMotions API.
extension ToolExecutor {
    func getAccount(_ args: [String: Any]) throws -> ToolResult {
        try validateUnknownKeys(args, allowed: [], path: "get_account")
        let service = AccountService.shared
        var payload: [String: Any] = [
            "status": service.isMisconfigured ? "unavailable"
                : service.authState == .loading ? "loading"
                : service.isSignedIn ? "signedIn" : "signedOut",
            "signInInProgress": service.isSigningIn,
            "plans": service.availablePlans.map { plan -> [String: Any] in
                var row: [String: Any] = ["id": plan.tier.rawValue, "monthlyPriceUsd": plan.effectiveMonthlyPriceUsd]
                if let credits = plan.monthlyBudgetCredits { row["monthlyCredits"] = credits }
                return row
            },
            "topUpUsd": ["min": TopOffLimits.minDollars, "max": TopOffLimits.maxDollars],
        ]
        if service.isSignedIn, let user = service.account?.user {
            payload["email"] = user.email ?? NSNull()
            if service.isPaid { payload["plan"] = service.tier.rawValue }
            payload["cancelsAtPeriodEnd"] = user.cancelAtPeriodEnd ?? false
            if let end = user.currentPeriodEnd {
                payload["periodEnd"] = ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: end / 1000))
            }
            payload["credits"] = ["remaining": service.remainingCredits, "spentThisPeriod": service.spentCredits]
            payload["canManageBilling"] = true
            payload["canTopUp"] = service.isPaid
            payload["upgradePlanIds"] = service.availablePlans.map(\.tier).filter { $0.rank > service.tier.rank }.map(\.rawValue)
        }
        return .ok(Self.jsonString(payload) ?? "{}")
    }

    func manageAccount(_ args: [String: Any]) throws -> ToolResult {
        try validateUnknownKeys(args, allowed: ["action", "planId", "dollars"], path: "manage_account")
        let service = AccountService.shared
        func status(_ value: String, _ extra: [String: Any] = [:]) -> ToolResult {
            .ok(Self.jsonString(["status": value].merging(extra) { a, _ in a }) ?? "{}")
        }
        let action = args.string("action")
        guard ["sign_in", "upgrade", "top_up"].contains(action ?? "") else {
            throw ToolError("action must be sign_in, upgrade, or top_up.")
        }
        if action == "top_up" {
            guard let dollars = exactJSONInt(args["dollars"]),
                  (TopOffLimits.minDollars...TopOffLimits.maxDollars).contains(dollars) else {
                throw ToolError("top_up needs whole dollars from \(TopOffLimits.minDollars) to \(TopOffLimits.maxDollars).")
            }
        }
        guard !service.isMisconfigured else { return status("unavailable") }
        guard service.authState != .loading else { return status("loading") }
        switch action {
        case "sign_in":
            if service.isSignedIn { return status("alreadySignedIn") }
            if service.isSigningIn { return status("inProgress") }
            service.signIn()
            return status("opened", ["note": "The browser sign-in page is open; recheck get_account after the user finishes."])
        case "upgrade":
            guard service.isSignedIn else { throw ToolError("Sign in first: manage_account action='sign_in'.") }
            guard let planId = args.string("planId"), let tier = AccountTier(rawValue: planId), tier.isPaid else {
                throw ToolError("upgrade needs a planId from get_account's upgradePlanIds.")
            }
            if tier == service.tier { return status("alreadyOnPlan") }
            guard tier.rank > service.tier.rank else {
                throw ToolError("Downgrades and cancellation aren't available here; point the user to Settings › Account.")
            }
            Task { await service.subscribe(tier: tier) }
            return status("opened", ["note": "The checkout page opens in the browser; nothing changes until the user completes it."])
        case "top_up":
            guard service.isSignedIn else { throw ToolError("Sign in first: manage_account action='sign_in'.") }
            guard service.isPaid else { throw ToolError("Credit top-ups need a paid plan; offer an upgrade first.") }
            guard let dollars = exactJSONInt(args["dollars"]),
                  (TopOffLimits.minDollars...TopOffLimits.maxDollars).contains(dollars) else {
                throw ToolError("top_up needs whole dollars from \(TopOffLimits.minDollars) to \(TopOffLimits.maxDollars).")
            }
            if service.isBuyingCredits { return status("inProgress") }
            service.buyCredits(dollars: dollars)
            return status("opened", ["dollars": dollars, "note": "The credit checkout opens in the browser; recheck get_account after the user pays."])
        default:
            throw ToolError("action must be sign_in, upgrade, or top_up.")
        }
    }

    func getUsage(_ args: [String: Any]) async throws -> ToolResult {
        try validateUnknownKeys(args, allowed: ["range", "groupBy"], path: "get_usage")
        guard AccountService.shared.isSignedIn else { throw ToolError("Sign in to read usage: manage_account action='sign_in'.") }
        let groupBy = args.string("groupBy") ?? "type"
        guard ["type", "model", "project"].contains(groupBy) else { throw ToolError("groupBy must be type, model, or project.") }
        let range = args.string("range") ?? "last_30_days"
        let days: Double
        switch range {
        case "last_7_days": days = 7
        case "last_14_days": days = 14
        case "last_30_days": days = 30
        case "current_cycle", "previous_cycle":
            throw ToolError("Billing-cycle ranges aren't available yet; use last_7_days, last_14_days, or last_30_days.")
        default:
            throw ToolError("range must be current_cycle, previous_cycle, last_7_days, last_14_days, or last_30_days.")
        }
        let since = Date().addingTimeInterval(-days * 86_400)
        let projects = ProjectRegistry.shared.entries.map { ($0.id.uuidString, $0.name) }
        var entries: [(project: String, name: String, entry: BackendProjectActivityEntry)] = []
        var skipped: [String] = []
        for (id, name) in projects {
            try Task.checkCancellation()
            do {
                for entry in try await GenerationBackend.projectActivity(projectId: id) where entry.createdDate >= since {
                    entries.append((id, name, entry))
                }
            } catch {
                skipped.append(name)
            }
        }
        var breakdown: [String: Int] = [:]
        for item in entries {
            let key = switch groupBy {
            case "model": item.entry.model
            case "project": item.name
            default: item.entry.kind == .refund ? "refund" : "generation"
            }
            breakdown[key, default: 0] += item.entry.creditImpact
        }
        let recent = entries.sorted { $0.entry.createdAt > $1.entry.createdAt }.prefix(25).map { item -> [String: Any] in
            [
                "kind": item.entry.kind.rawValue, "model": item.entry.model, "credits": item.entry.creditImpact,
                "createdAt": ISO8601DateFormatter().string(from: item.entry.createdDate),
                "projectId": item.project, "projectName": item.name,
            ]
        }
        var payload: [String: Any] = [
            "range": range,
            "totalCredits": entries.filter { $0.entry.kind != .refund }.reduce(0) { $0 + $1.entry.credits },
            "refundedCredits": entries.filter { $0.entry.kind == .refund }.reduce(0) { $0 + $1.entry.credits },
            "generationCount": entries.filter { $0.entry.kind == .generation }.count,
            "breakdown": breakdown.sorted { $0.value > $1.value }.map { [groupBy: $0.key, "credits": $0.value] },
            "recent": Array(recent),
            "note": "Generation credits across this Mac's projects; agent chat credits aren't itemized by the server yet.",
        ]
        if !skipped.isEmpty { payload["skippedProjects"] = skipped }
        return .ok(Self.jsonString(payload) ?? "{}")
    }
}
