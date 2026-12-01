import SwiftUI
import UIKit

/// Coarse fold state of the device, from the system hinge API.
enum HingePosture: Equatable {
    /// No hinge, or the system has not reported one.
    case unavailable
    case closed
    case partiallyOpen
    case fullyOpen
}

/// Invisible view that reports hinge changes through `UIHingeInteraction` (iOS 27.1+).
struct HingeReader: UIViewRepresentable {
    @Binding var posture: HingePosture

    func makeCoordinator() -> Coordinator { Coordinator(posture: $posture) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        if #available(iOS 27.1, *) {
            let coordinator = context.coordinator
            view.addInteraction(UIHingeInteraction { _, update in
                coordinator.report(update.hinge.map { HingePosture($0.status) } ?? .unavailable)
            })
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.posture = $posture
    }

    @MainActor
    final class Coordinator {
        var posture: Binding<HingePosture>
        init(posture: Binding<HingePosture>) { self.posture = posture }

        func report(_ value: HingePosture) {
            if posture.wrappedValue != value { posture.wrappedValue = value }
        }
    }
}

@available(iOS 27.1, *)
private extension HingePosture {
    init(_ status: UIHinge.Status) {
        switch status {
        case .closed: self = .closed
        case .partiallyOpen: self = .partiallyOpen
        case .fullyOpen: self = .fullyOpen
        default: self = .unavailable
        }
    }
}
