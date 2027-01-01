import Foundation
import Combine

struct Member: Codable, Identifiable {
    let id: String
    let email: String
    var name: String
    var city: String
    var bio: String
    var directoryOptIn: Bool
    var role: String
}

struct Membership: Codable {
    let id: String
    let tier: String
    let status: String
    let createdAt: String?
}

struct DirectoryMember: Codable, Identifiable {
    let name: String
    let city: String
    let bio: String
    var id: String { "\(name)-\(city)" }
}

struct OrderDetails: Decodable {
    let keyId: String
    let orderId: String
    let amount: Int
    let currency: String
}

struct MeResponse: Decodable {
    let user: Member
    let membership: Membership?
}

struct AuthResponse: Decodable { let user: Member }
struct DirectoryResponse: Decodable { let members: [DirectoryMember] }
struct ReviewResponse: Decodable { let status: String }
struct AdminMembership: Decodable, Identifiable {
    let id: String
    let tier: String
    let amountPaise: Int
    let status: String
    let fullName: String
    let email: String
    let city: String
}
struct AdminListResponse: Decodable { let memberships: [AdminMembership] }

enum APIError: LocalizedError {
    case configuration
    case message(String)
    var errorDescription: String? {
        switch self {
        case .configuration: "Set NCR_API_BASE_URL in Config/Local.xcconfig to the HTTPS URL for the membership API."
        case .message(let text): text
        }
    }
}

final class APIClient {
    static let shared = APIClient()
    private let session = URLSession.shared
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()
    private var baseURL: URL? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "NCRAPIBaseURL") as? String,
              let url = URL(string: value), url.scheme == "https", url.host != nil,
              !url.host!.hasSuffix(".invalid") else { return nil }
        return url
    }

    private func request<Response: Decodable, Body: Encodable>(
        _ path: String, method: String, body: Body?
    ) async throws -> Response {
        guard let baseURL else { throw APIError.configuration }
        let url = baseURL.appending(path: "api/v1\(path)")
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.message("The server response was invalid.") }
        guard (200..<300).contains(http.statusCode) else {
            let payload = try? decoder.decode(ServerError.self, from: data)
            throw APIError.message(payload?.error ?? "Request failed (\(http.statusCode)). Please try again.")
        }
        if Response.self == EmptyResponse.self { return EmptyResponse() as! Response }
        return try decoder.decode(Response.self, from: data)
    }

    private func request<Response: Decodable>(_ path: String) async throws -> Response {
        try await request(path, method: "GET", body: Optional<EmptyBody>.none)
    }

    func register(name: String, email: String, password: String, city: String) async throws -> Member {
        let value: AuthResponse = try await request("/auth/register", method: "POST", body: RegisterBody(name: name, email: email, password: password, city: city))
        return value.user
    }
    func login(email: String, password: String) async throws -> Member {
        let value: AuthResponse = try await request("/auth/login", method: "POST", body: LoginBody(email: email, password: password))
        return value.user
    }
    func logout() async throws { let _: EmptyResponse = try await request("/auth/logout", method: "POST", body: EmptyBody()) }
    func me() async throws -> MeResponse { try await request("/me") }
    func updateProfile(city: String, bio: String, directoryOptIn: Bool) async throws -> Member {
        let value: AuthResponse = try await request("/me", method: "PATCH", body: ProfileBody(city: city, bio: bio, directoryOptIn: directoryOptIn))
        return value.user
    }
    func directory() async throws -> [DirectoryMember] {
        let value: DirectoryResponse = try await request("/directory")
        return value.members
    }
    func createOrder(tier: String) async throws -> OrderDetails {
        try await request("/memberships/order", method: "POST", body: TierBody(tier: tier))
    }
    func verifyPayment(orderId: String, paymentId: String, signature: String) async throws {
        let _: ReviewResponse = try await request("/payments/verify", method: "POST", body: PaymentBody(razorpayOrderId: orderId, razorpayPaymentId: paymentId, razorpaySignature: signature))
    }
    func adminMemberships() async throws -> [AdminMembership] {
        let value: AdminListResponse = try await request("/admin/memberships")
        return value.memberships
    }
    func review(id: String, status: String) async throws {
        let _: ReviewResponse = try await request("/admin/memberships/\(id)/review", method: "POST", body: ReviewBody(status: status))
    }
}

private struct ServerError: Decodable { let error: String }
private struct EmptyResponse: Decodable {}
private struct EmptyBody: Encodable {}
private struct RegisterBody: Encodable { let name, email, password, city: String }
private struct LoginBody: Encodable { let email, password: String }
private struct ProfileBody: Encodable { let city, bio: String; let directoryOptIn: Bool }
private struct TierBody: Encodable { let tier: String }
private struct PaymentBody: Encodable {
    let razorpayOrderId, razorpayPaymentId, razorpaySignature: String
    enum CodingKeys: String, CodingKey {
        case razorpayOrderId = "razorpay_order_id"
        case razorpayPaymentId = "razorpay_payment_id"
        case razorpaySignature = "razorpay_signature"
    }
}
private struct ReviewBody: Encodable { let status: String }

@MainActor
final class MembershipModel: ObservableObject {
    @Published var member: Member?
    @Published var membership: Membership?
    @Published var directory: [DirectoryMember] = []
    @Published var adminMemberships: [AdminMembership] = []
    @Published var notice: String?
    @Published var error: String?
    @Published var isBusy = false
    private let api = APIClient.shared

    func refreshSession() async {
        do { let result = try await api.me(); member = result.user; membership = result.membership }
        catch { if member != nil { self.error = error.localizedDescription } }
    }
    func register(name: String, email: String, password: String, city: String) async {
        await perform { self.member = try await self.api.register(name: name, email: email, password: password, city: city); self.notice = "Account created. Membership verification requires administrator review." }
    }
    func login(email: String, password: String) async {
        await perform { self.member = try await self.api.login(email: email, password: password); await self.refreshSession(); self.notice = "Welcome back." }
    }
    func logout() async {
        await perform { try await self.api.logout(); self.member = nil; self.membership = nil; self.notice = "Signed out." }
    }
    func loadDirectory() async { await perform { self.directory = try await self.api.directory() } }
    func saveProfile(city: String, bio: String, directoryOptIn: Bool) async {
        await perform { self.member = try await self.api.updateProfile(city: city, bio: bio, directoryOptIn: directoryOptIn); self.notice = "Profile saved." }
    }
    func beginCheckout(tier: String, checkout: RazorpayCoordinator) async {
        guard member != nil else { error = "Sign in to continue with membership."; return }
        await perform {
            let order = try await self.api.createOrder(tier: tier)
            checkout.start(order: order, tier: tier, member: self.member!) { [weak self] result in
                Task { @MainActor in
                    switch result {
                    case .success(let payment):
                        do { try await self?.api.verifyPayment(orderId: payment.orderId, paymentId: payment.paymentId, signature: payment.signature); await self?.refreshSession(); self?.notice = "Payment verified. Membership review is still pending." }
                        catch { self?.error = error.localizedDescription }
                    case .failure(let error): self?.error = error.localizedDescription
                    }
                }
            }
        }
    }
    func loadAdmin() async { await perform { self.adminMemberships = try await self.api.adminMemberships() } }
    func review(_ item: AdminMembership, status: String) async {
        await perform { try await self.api.review(id: item.id, status: status); await self.loadAdmin() }
    }
    private func perform(_ operation: () async throws -> Void) async {
        isBusy = true; error = nil
        defer { isBusy = false }
        do { try await operation() } catch { self.error = error.localizedDescription }
    }
}
