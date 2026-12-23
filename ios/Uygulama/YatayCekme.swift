import SwiftUI
import UIKit

/// Yatay çekmeyi yakalar. Dikey kaydırmaya ve butonlara karışmasın diye UIKit tanıyıcısı kullanılır
struct YatayCekme: UIViewRepresentable {
    /// Hareket başlarken: yön (+ sağ) ve parmağın ilk yeri
    var baslar: @MainActor (CGFloat, CGPoint) -> Bool
    var degis: @MainActor (CGFloat) -> Void
    /// Son yer ve hız; hareket sistemce kesildiyse nil
    var bitti: @MainActor ((x: CGFloat, hiz: CGFloat)?) -> Void

    func makeCoordinator() -> Yonetici { Yonetici(self) }
    func makeUIView(context: Context) -> Gorunum { Gorunum(context.coordinator) }
    func updateUIView(_ v: Gorunum, context: Context) { context.coordinator.is_ = self }

    final class Gorunum: UIView {
        private let y: Yonetici
        init(_ y: Yonetici) {
            self.y = y
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }
        required init?(coder: NSCoder) { fatalError() }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            y.tanima.view?.removeGestureRecognizer(y.tanima)
            window?.addGestureRecognizer(y.tanima)
        }
    }

    @MainActor final class Yonetici: NSObject, UIGestureRecognizerDelegate {
        var is_: YatayCekme
        let tanima = UIPanGestureRecognizer()

        init(_ i: YatayCekme) {
            is_ = i
            super.init()
            tanima.maximumNumberOfTouches = 1
            tanima.delegate = self
            tanima.addTarget(self, action: #selector(cek))
        }

        func gestureRecognizerShouldBegin(_ t: UIGestureRecognizer) -> Bool {
            let h = tanima.velocity(in: tanima.view), yer = tanima.location(in: tanima.view), k = tanima.translation(in: tanima.view)
            guard abs(h.x) > abs(h.y) * 1.3, (tanima.view as? UIWindow)?.rootViewController?.presentedViewController == nil else { return false }
            return is_.baslar(h.x, CGPoint(x: yer.x - k.x, y: yer.y - k.y))
        }

        /// Segment ve artı/eksi gibi denetimlerde başlayan hareket onlara kalır
        func gestureRecognizer(_ t: UIGestureRecognizer, shouldReceive d: UITouch) -> Bool {
            var v = d.view
            while let x = v {
                if x is UISegmentedControl || x is UISlider || x is UIStepper || x is UISwitch { return false }
                v = x.superview
            }
            return true
        }

        @objc private func cek() {
            let x = tanima.translation(in: tanima.view).x
            switch tanima.state {
            case .changed: is_.degis(x)
            case .ended: is_.bitti((x, tanima.velocity(in: tanima.view).x))
            case .cancelled, .failed: is_.bitti(nil)
            default: break
            }
        }
    }
}

/// Yeni iOS'ta ekranın her yerinden sağa çekmek geri götürür; kart çalışırken bu kartı sağa atmakla çakışır.
/// Yalnızca o kapatılır, sol kenardan geri dönmek çalışmaya devam eder
struct IcerikGeriKapat: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Denetci { Denetci() }
    func updateUIViewController(_ v: Denetci, context: Context) {}

    final class Denetci: UIViewController {
        private func ayarla(_ acik: Bool) {
            if #available(iOS 26.0, *) { navigationController?.interactiveContentPopGestureRecognizer?.isEnabled = acik }
        }
        override func viewDidAppear(_ a: Bool) { super.viewDidAppear(a); ayarla(false) }
        override func viewWillDisappear(_ a: Bool) { ayarla(true); super.viewWillDisappear(a) }
    }
}
