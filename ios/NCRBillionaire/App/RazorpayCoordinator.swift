import Foundation
import Combine
import RazorpayCheckout

struct VerifiedPayment {
    let orderId: String
    let paymentId: String
    let signature: String
}

private enum CheckoutError: LocalizedError {
    case failed(String)
    case incompleteResponse
    var errorDescription: String? {
        switch self {
        case .failed(let reason): reason
        case .incompleteResponse: "Razorpay did not return all payment verification fields. Contact support before retrying."
        }
    }
}

@MainActor
final class RazorpayCoordinator: ObservableObject, PaymentCompletionWithDataDelegate {
    private var checkout: RazorpaySwift!
    private var onResult: ((Result<VerifiedPayment, Error>) -> Void)?

    func start(order: OrderDetails, tier: String, member: Member,
               completion: @escaping (Result<VerifiedPayment, Error>) -> Void) {
        onResult = completion
        checkout = RazorpaySwift.initWithKey(key: order.keyId, andDelegateWithData: self)
        let options: [String: Any] = [
            "key": order.keyId,
            "amount": order.amount,
            "currency": order.currency,
            "name": "NCR BILLIONAIRE",
            "description": "\(tier) membership",
            "order_id": order.orderId,
            "prefill": ["name": member.name, "email": member.email],
            "theme": ["color": "#D0AE69"]
        ]
        do { try checkout.open(withPayload: options) }
        catch { onResult?(.failure(error)); onResult = nil }
    }

    nonisolated func onPaymentSuccess(_ paymentId: String, andData response: [AnyHashable: Any]?) {
        let orderId = response?["razorpay_order_id"] as? String
        let signature = response?["razorpay_signature"] as? String
        Task { @MainActor in
            guard let orderId, let signature else {
                onResult?(.failure(CheckoutError.incompleteResponse)); onResult = nil; return
            }
            onResult?(.success(VerifiedPayment(orderId: orderId, paymentId: paymentId, signature: signature)))
            onResult = nil
        }
    }

    nonisolated func onPaymentError(_ code: Int32, description text: String, andData _: [AnyHashable: Any]?) {
        Task { @MainActor in
            onResult?(.failure(CheckoutError.failed(text.isEmpty ? "Payment was cancelled or could not be completed (\(code))." : text)))
            onResult = nil
        }
    }
}
