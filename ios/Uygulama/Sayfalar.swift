import SwiftUI
import UIKit

/// Beş sekmeyi yan yana tutar. Görünmeyen sayfa gerçekten gizlenir: dokunma almaz, ekran okuyucuya çıkmaz, çizilmez
struct Sayfalar: UIViewControllerRepresentable {
    let g: Gezinti
    let yap: (Sekme) -> AnyView

    func makeUIViewController(context: Context) -> SayfaDenetci {
        let d = SayfaDenetci(yap: yap)
        g.sayfalar = d
        return d
    }
    func updateUIViewController(_ d: SayfaDenetci, context: Context) {}
}

final class SayfaDenetci: UIViewController {
    private let yap: (Sekme) -> AnyView
    private var sayfalar: [Int: UIHostingController<AnyView>] = [:]
    private var acik = 0
    private var hareket = 0

    init(yap: @escaping (Sekme) -> AnyView) {
        self.yap = yap
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.clipsToBounds = true
        sayfa(0).isHidden = false
        // İlk kaydırmada takılmasın diye öteki sayfalar açılıştan sonra teker teker hazırlanır
        Task { [weak self] in
            for i in 1..<Sekme.allCases.count {
                try? await Task.sleep(for: .milliseconds(350))
                _ = self?.sayfa(i)
            }
        }
    }

    private func sayfa(_ i: Int) -> UIView {
        if let h = sayfalar[i] { return h.view }
        let h = UIHostingController(rootView: yap(Sekme.allCases[i]))
        sayfalar[i] = h
        addChild(h)
        h.view.backgroundColor = .clear
        h.view.frame = view.bounds
        h.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        h.view.isHidden = true
        view.addSubview(h.view)
        h.didMove(toParent: self)
        return h.view
    }

    /// Sayfa parmağı bire bir izler; uçlarda direnir. Geçilecek yöne göre -1...1 döndürür
    func cek(_ x: CGFloat) -> CGFloat {
        hareket += 1
        let en = max(1, view.bounds.width), yon = x < 0 ? 1 : -1, hedef = acik + yon
        let var_ = Sekme.allCases.indices.contains(hedef), kay = var_ ? x : x * 0.2
        for (i, h) in sayfalar where i != acik && !(var_ && i == hedef) { h.view.isHidden = true }
        yerlestir(sayfa(acik), kay)
        if var_ { yerlestir(sayfa(hedef), kay + CGFloat(yon) * en) }
        return -kay / en
    }

    private func yerlestir(_ v: UIView, _ x: CGFloat) {
        v.layer.removeAllAnimations()
        v.isHidden = false
        v.transform = CGAffineTransform(translationX: x, y: 0)
    }

    /// Bulunduğu yerden hedef sayfaya yaylanarak gider. Uzak sekmeye aradakilerden geçmeden tek adımda kayar
    func git(_ hedef: Int, hiz: CGFloat = 0) {
        let en = max(1, view.bounds.width), eski = acik, giden = sayfa(eski), gelen = sayfa(hedef)
        hareket += 1
        let no = hareket
        if hedef != eski {
            let yon: CGFloat = hedef > eski ? 1 : -1
            // Çekilerek gelmediyse kenardan başlar
            if gelen.isHidden {
                // Çubukta hızlı sürüklerken önceki kayma bitmemiş olabilir; ekranda göründüğü yerden sürer
                let yer = giden.layer.presentation()?.affineTransform().tx ?? giden.transform.tx
                yerlestir(giden, yer)
                yerlestir(gelen, yer + yon * en)
            }
            for (i, h) in sayfalar where i != eski && i != hedef { h.view.isHidden = true }
        }
        acik = hedef
        let kalan = abs(gelen.transform.tx), son: CGFloat = hedef == eski ? 0 : (hedef > eski ? -en : en)
        UIView.animate(withDuration: 0.42, delay: 0, usingSpringWithDamping: 0.88, initialSpringVelocity: kalan > 1 ? min(12, abs(hiz) / kalan) : 0,
                       options: [.allowUserInteraction, .beginFromCurrentState]) {
            gelen.transform = .identity
            if hedef != eski { giden.transform = CGAffineTransform(translationX: son, y: 0) } else {
                // Vazgeçilen komşu geldiği kenara döner
                for (i, h) in self.sayfalar where i != eski && !h.view.isHidden {
                    h.view.transform = CGAffineTransform(translationX: i > eski ? en : -en, y: 0)
                }
            }
        } completion: { _ in
            guard no == self.hareket else { return }
            for (i, h) in self.sayfalar where i != self.acik { h.view.isHidden = true }
        }
    }
}
