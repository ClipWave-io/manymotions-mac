import AppKit
import Foundation

enum AccountTier: String, Decodable, Sendable {
    case none, pro, max

    var isPaid: Bool { self != .none }
    var rank: Int { self == .none ? 0 : self == .pro ? 1 : 2 }

    var planLabel: String {
        switch self {
        case .none: return L10n.key("Free")
        case .pro: return L10n.key("Pro plan")
        case .max: return L10n.key("Max plan")
        }
    }

    var upgradeLabel: String {
        switch self {
        case .none: return ""
        case .pro: return "Pro"
        case .max: return "Max"
        }
    }
}

struct AccountUser: Decodable, Sendable {
    let email: String?
    let name: String?
    let image: String?
    let tier: AccountTier
    let currentPeriodEnd: Double?
    let cancelAtPeriodEnd: Bool?
    let spentCreditsThisPeriod: Int?
    let purchasedCredits: Int?

    var displayName: String? {
        guard let trimmed = name?.trimmingCharacters(in: .whitespaces),
              !trimmed.isEmpty else { return nil }
        return trimmed
    }

    var firstName: String? {
        displayName?.split(separator: " ").first.map(String.init)
    }
}

struct AccountPlan: Decodable, Sendable {
    let tier: AccountTier
    let monthlyPriceUsd: Int
    let monthlyBudgetCredits: Int?
}

struct AvailablePlan: Decodable, Sendable, Identifiable {
    let tier: AccountTier
    let monthlyPriceUsd: Int
    let discountedMonthlyPriceUsd: Int?
    let monthlyBudgetCredits: Int?

    var id: String { tier.rawValue }
    var effectiveMonthlyPriceUsd: Int {
        hasDiscount ? discountedMonthlyPriceUsd! : monthlyPriceUsd
    }
    var hasDiscount: Bool {
        guard let discounted = discountedMonthlyPriceUsd else { return false }
        return discounted < monthlyPriceUsd
    }
}

struct AccountResponse: Decodable, Sendable {
    let user: AccountUser
    let plan: AccountPlan?
}

enum TopOffLimits {
    static let minDollars = 5
    static let maxDollars = 1000
}

private struct UrlResponse: Decodable, Sendable {
    let url: String
}

private struct OkResponse: Decodable, Sendable {
    let ok: Bool
}

enum AuthState: Equatable, Sendable {
    case loading
    case authenticated
    case unauthenticated
}

@Observable
@MainActor
final class AccountService {
    static let shared = AccountService()

    private static let allowedBillingHosts: Set<String> = [
        "manymotions.com",
        "www.manymotions.com",
        "dev.manymotions.com",
        "checkout.stripe.com",
        "billing.stripe.com",
        "whop.com",
    ]
    nonisolated private static let tokenAccount = "manymotions-api-token"
    private static let accountPollInterval: Duration = .seconds(60)

    private(set) var isLoading: Bool = true
    private(set) var isMisconfigured: Bool = false
    private(set) var account: AccountResponse?
    private(set) var availablePlans: [AvailablePlan] = []
    private(set) var lastError: String?
    /// True while the browser hand-off is waiting for the `manymotions://auth` callback or a pasted code.
    private(set) var isSigningIn: Bool = false
    private(set) var isBuyingCredits: Bool = false
    private(set) var authState: AuthState = .loading

    var isSignedIn: Bool {
        !isMisconfigured && authState == .authenticated
    }
    var aiAllowed: Bool { isSignedIn && !isMisconfigured }
    var tier: AccountTier { account?.user.tier ?? .none }
    var isPaid: Bool { tier.isPaid }

    var spentCredits: Int { account?.user.spentCreditsThisPeriod ?? 0 }
    var budgetCredits: Int? {
        guard let user = account?.user else { return nil }
        let tierBudget = account?.plan?.monthlyBudgetCredits ?? 0
        return tierBudget + (user.purchasedCredits ?? 0)
    }

    var remainingCredits: Int { max(0, (budgetCredits ?? 0) - spentCredits) }
    var hasCredits: Bool { remainingCredits > 0 }

    @ObservationIgnored private var pendingSignInState: String?
    @ObservationIgnored private var accountPollTask: Task<Void, Never>?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var didConfigure = false
    @ObservationIgnored private var buyCreditsTask: Task<Void, Never>?

    private init() {}

    func configure() {
        guard !didConfigure else { return }
        didConfigure = true

        guard ManyMotionsAPI.baseURL != nil else {
            isMisconfigured = true
            isLoading = false
            authState = .unauthenticated
            Log.account.warning("account backend misconfigured", telemetry: "Account backend misconfigured")
            return
        }
        Log.account.notice("account configured", telemetry: "Account configured")
        #if DEBUG
        // Scripted runs (evals) sign in with a key from the environment and never touch the Keychain.
        if let token = ProcessInfo.processInfo.environment["MANYMOTIONS_DEBUG_TOKEN"], !token.isEmpty {
            beginSession(token: token)
            return
        }
        #endif
        Task { @MainActor [weak self] in
            let token = await Self.loadStoredToken()
            guard let self else { return }
            if let token {
                self.beginSession(token: token)
            } else {
                self.authState = .unauthenticated
                self.isLoading = false
            }
        }
    }

    // MARK: - Sign-in (browser hand-off, contract §1)

    func signIn() {
        guard !isMisconfigured, let origin = ManyMotionsAPI.webOrigin else { return }
        let state = Self.makeState()
        var components = URLComponents(
            url: origin.appendingPathComponent("mac/connect"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [URLQueryItem(name: "state", value: state)]
        guard let url = components?.url else { return }
        pendingSignInState = state
        isSigningIn = true
        lastError = nil
        Log.account.notice("sign in requested", telemetry: "Sign in requested")
        NSWorkspace.shared.open(url)
    }

    func cancelSignIn() {
        pendingSignInState = nil
        isSigningIn = false
    }

    /// Handles `manymotions://auth?token=…&state=…`. Returns false for URLs that are not auth callbacks.
    @discardableResult
    func handleAuthCallback(_ url: URL) -> Bool {
        guard url.scheme == "manymotions", url.host == "auth" else { return false }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let token = items.first { $0.name == "token" }?.value?.trimmingCharacters(in: .whitespacesAndNewlines)
        let state = items.first { $0.name == "state" }?.value
        guard let expected = pendingSignInState, state == expected else {
            lastError = L10n.string("Sign-in link expired. Start sign-in again.")
            Log.account.warning("auth callback rejected reason=state_mismatch", telemetry: "Auth callback rejected")
            return true
        }
        guard let token, !token.isEmpty else {
            lastError = L10n.string("Sign-in failed. Start sign-in again.")
            return true
        }
        completeSignIn(token: token)
        return true
    }

    /// Fallback when the browser could not open the app: the user pastes the code shown on the connect page.
    func signIn(withCode code: String) {
        let token = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return }
        completeSignIn(token: token)
    }

    private func completeSignIn(token: String) {
        pendingSignInState = nil
        isSigningIn = false
        lastError = nil
        Task.detached(priority: .utility) {
            KeychainStore.save(token, account: Self.tokenAccount)
        }
        beginSession(token: token)
        Log.account.notice("sign in completed", telemetry: "Sign in completed")
    }

    private func beginSession(token: String) {
        ManyMotionsAPI.setToken(token)
        authState = .authenticated
        isLoading = account == nil
        startAccountPolling()
        ModelCatalog.shared.refresh()
    }

    /// Called by the API client when the server rejects the stored token.
    func handleRejectedToken() {
        guard authState == .authenticated else { return }
        Log.account.notice("token rejected; signing out", telemetry: "Token rejected")
        endSession()
    }

    func signOut() async {
        guard !isMisconfigured, authState == .authenticated else { return }
        Log.account.notice("sign out requested", telemetry: "Sign out requested")
        do {
            let _: OkResponse = try await ManyMotionsAPI.post("auth/signout")
        } catch {
            Log.account.warning("sign out revoke failed error=\(error.localizedDescription)")
        }
        endSession()
    }

    private func endSession() {
        ManyMotionsAPI.setToken(nil)
        Task.detached(priority: .utility) {
            KeychainStore.delete(account: Self.tokenAccount)
        }
        clearAccount()
        authState = .unauthenticated
        isLoading = false
        ModelCatalog.shared.refresh()
    }

    // MARK: - Account polling

    private func startAccountPolling() {
        accountPollTask?.cancel()
        accountPollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                await self?.loadAccount()
                try? await Task.sleep(for: Self.accountPollInterval)
            }
        }
    }

    /// Refetches the balance now, e.g. after a generation was charged or settled.
    func refreshAccount() {
        guard authState == .authenticated, refreshTask == nil else { return }
        refreshTask = Task { @MainActor [weak self] in
            await self?.loadAccount()
            self?.refreshTask = nil
        }
    }

    private func loadAccount() async {
        guard ManyMotionsAPI.currentToken != nil else { return }
        do {
            let response: AccountResponse = try await ManyMotionsAPI.get("account")
            guard authState == .authenticated else { return }
            account = response
            lastError = nil
            isLoading = false
            Analytics.identifyUser(id: nil, properties: ["tier": response.user.tier.rawValue])
            if availablePlans.isEmpty {
                await loadPlans()
            }
        } catch {
            guard authState == .authenticated, !Task.isCancelled else { return }
            isLoading = false
            lastError = error.localizedDescription
            Log.account.warning(
                "account fetch failed error=\(error.localizedDescription)",
                telemetry: "Account fetch failed",
                data: ["error": error.localizedDescription]
            )
        }
    }

    private func loadPlans() async {
        do {
            let plans: [AvailablePlan] = try await ManyMotionsAPI.get("billing/plans")
            guard authState == .authenticated else { return }
            availablePlans = plans
        } catch {
            Log.account.warning("plans fetch failed error=\(error.localizedDescription)")
        }
    }

    private func clearAccount() {
        Telemetry.setUser(id: nil)
        Analytics.resetUser()
        accountPollTask?.cancel()
        accountPollTask = nil
        refreshTask?.cancel()
        refreshTask = nil
        buyCreditsTask?.cancel()
        buyCreditsTask = nil
        account = nil
        availablePlans = []
        isBuyingCredits = false
    }

    // MARK: - Billing

    func subscribe(tier: AccountTier) async {
        lastError = nil
        guard tier.isPaid, isSignedIn else { return }
        do {
            let result: UrlResponse = try await ManyMotionsAPI.post(
                "billing/checkout",
                body: ["tier": tier.rawValue]
            )
            openInBrowser(result.url)
        } catch {
            lastError = error.localizedDescription
        }
    }

    func buyCredits(dollars: Int) {
        guard isSignedIn else { return }
        guard (TopOffLimits.minDollars...TopOffLimits.maxDollars).contains(dollars) else {
            lastError = "Amount must be $\(TopOffLimits.minDollars)–$\(TopOffLimits.maxDollars)."
            return
        }
        if isBuyingCredits { return }
        lastError = nil
        isBuyingCredits = true
        buyCreditsTask = Task { @MainActor [weak self] in
            defer {
                self?.isBuyingCredits = false
                self?.buyCreditsTask = nil
            }
            do {
                let result: UrlResponse = try await ManyMotionsAPI.post(
                    "billing/topoff",
                    body: ["dollars": dollars]
                )
                self?.openInBrowser(result.url)
            } catch {
                self?.lastError = error.localizedDescription
            }
        }
    }

    func sendFeedback(
        message: String,
        email: String?,
        mayContact: Bool,
        screenshotPngBase64: String?,
        appVersion: String,
        osVersion: String
    ) async throws {
        let _: OkResponse = try await ManyMotionsAPI.post(
            "feedback",
            body: FeedbackRequest(
                message: message,
                mayContact: mayContact,
                appVersion: appVersion,
                osVersion: osVersion,
                email: email,
                screenshotPngBase64: screenshotPngBase64
            )
        )
    }

    func manageSubscription() async {
        lastError = nil
        guard isSignedIn else { return }
        do {
            let result: UrlResponse = try await ManyMotionsAPI.post("billing/portal")
            openInBrowser(result.url)
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func openInBrowser(_ urlString: String) {
        guard let url = URL(string: urlString),
              url.scheme == "https",
              let host = url.host,
              Self.allowedBillingHosts.contains(host)
        else {
            lastError = "Refused to open untrusted URL."
            return
        }
        NSWorkspace.shared.open(url, configuration: .init(), completionHandler: nil)
    }

    // MARK: - Helpers

    @concurrent
    nonisolated private static func loadStoredToken() async -> String? {
        KeychainStore.load(account: tokenAccount)
    }

    private static func makeState() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        for index in bytes.indices { bytes[index] = UInt8.random(in: .min ... .max) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

private struct FeedbackRequest: Encodable, Sendable {
    let message: String
    let mayContact: Bool
    let appVersion: String
    let osVersion: String
    let email: String?
    let screenshotPngBase64: String?
}

// MARK: - Display helpers

extension AccountService {
    var displayPrimaryText: String {
        if !isSignedIn { return L10n.string("Signed out") }
        let user = account?.user
        return user?.displayName ?? user?.email ?? L10n.string("Signed in")
    }

    var displaySecondaryText: String? {
        guard isSignedIn else { return nil }
        let user = account?.user
        return user?.displayName != nil ? user?.email : nil
    }

    var displayInitial: String {
        guard isSignedIn else { return "" }
        let user = account?.user
        let source = user?.displayName ?? user?.email ?? ""
        return source.first.map { String($0).uppercased() } ?? ""
    }

    func availablePlan(for tier: AccountTier) -> AvailablePlan? {
        availablePlans.first { $0.tier == tier }
    }
}
