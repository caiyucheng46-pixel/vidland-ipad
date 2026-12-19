import Foundation
import UIKit

/// 从展示视频关联查看用户选定的正脸帧 / 全身帧。
/// 身份帧不再单独出现在影像库，统一收在对应视频的详情里。
final class FramePairViewer: UIViewController {

    private let videoId: String
    private let imageView = UIImageView()
    private let seg = UISegmentedControl(items: ["正脸帧", "全身帧"])
    private let statusLabel = UILabel()
    private var faceID: String?
    private var bodyID: String?

    init(videoId: String) {
        self.videoId = videoId
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(hex: 0x081626)
        title = "身份帧"

        let sel = IdentityFrameStore.shared.selectedFrames(for: videoId)
        faceID = sel.face
        bodyID = sel.body

        seg.selectedSegmentIndex = 0
        seg.tintColor = UIColor(hex: 0xC9A763)
        seg.addTarget(self, action: #selector(switchFrame), for: .valueChanged)
        seg.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(seg)

        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .black
        imageView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(imageView)

        statusLabel.textColor = UIColor(hex: 0xE8DCC0)
        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            seg.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            seg.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            seg.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 14),

            imageView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: seg.bottomAnchor, constant: 14),
            imageView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -110),

            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            statusLabel.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -74)
        ])

        let pick = UIButton(type: .system)
        pick.setTitle("重新选取身份帧", for: .normal)
        pick.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        pick.tintColor = UIColor(hex: 0xC9A763)
        pick.frame = CGRect(x: 20, y: 24, width: UIScreen.main.bounds.width - 40, height: 46)
        pick.addTarget(self, action: #selector(rePick), for: .touchUpInside)
        pick.accessibilityLabel = "重新从视频选取身份帧"
        view.addSubview(pick)

        showCurrent()
    }

    private func currentID() -> String? {
        seg.selectedSegmentIndex == 0 ? faceID : bodyID
    }

    private func showCurrent() {
        guard let id = currentID(), let data = IdentityFrameStore.shared.frameData(id) else {
            imageView.image = nil
            statusLabel.text = "尚未选定该帧。可点「重新选取身份帧」从视频中截取。"
            return
        }
        imageView.image = UIImage(data: data)
        statusLabel.text = seg.selectedSegmentIndex == 0
            ? "正脸帧 · VDL-FACE-FRAME · 加密存储"
            : "全身帧 · VDL-BODY-FRAME · 加密存储"
    }

    @objc private func switchFrame() { showCurrent() }

    @objc private func rePick() {
        let picker = IdentityFramePicker(videoId: videoId)
        picker.onDone = { [weak self] face, body in
            guard let self = self else { return }
            self.faceID = face; self.bodyID = body
            self.showCurrent()
        }
        let nav = UINavigationController(rootViewController: picker)
        nav.modalPresentationStyle = .fullScreen
        present(nav, animated: true)
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
