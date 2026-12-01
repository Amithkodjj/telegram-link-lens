import Foundation
import UIKit
import AsyncDisplayKit
import Display
import ComponentFlow
import LottieComponent
import AppBundle
import TelegramPresentationData
import LinkLens

/// Link Lens: shown instead of opening a link that looks like something it is not, and from "Check Link" in a link's
/// menu. A lens sweeps across the address and stops on the letters that give it away.
public final class LinkLensScreen: ViewController {
    public enum Mode {
        /// Shown on its own when a suspicious link is tapped: the safe choice is the main button.
        case warning
        /// Asked for from the link's menu: a clear link can be opened or copied from here.
        case inspect
    }

    private var report: LinkLensReport
    private let mode: Mode
    private let presentationData: PresentationData
    private let colors: LinkLensColors
    private let open: () -> Void
    private let copy: (String) -> Void
    private let reportSite: (LinkLensReport) -> Void
    private var screenView: LinkLensScreenView?
    private var lastLayout: (size: CGSize, bottomInset: CGFloat, sideInset: CGFloat)?
    private var didAppear = false
    private var resolver: LinkLensUnshortener?
    /// Called once the sheet has gone, whichever way it was closed.
    public var onDismiss: (() -> Void)?

    /// - Parameters:
    ///   - copy: copies the given address.
    ///   - reportSite: called with the report on screen when Report is tapped, just before the sheet closes.
    public init(presentationData: PresentationData, report: LinkLensReport, mode: Mode, open: @escaping () -> Void, copy: @escaping (String) -> Void, reportSite: @escaping (LinkLensReport) -> Void) {
        self.presentationData = presentationData
        self.colors = LinkLensColors(presentationData: presentationData)
        self.report = report
        self.mode = mode
        self.open = open
        self.copy = copy
        self.reportSite = reportSite
        super.init(navigationBarPresentationData: nil)
        self.statusBar.statusBarStyle = .Ignore
        self.blocksBackgroundWhenInOverlay = true
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.resolver?.cancel()
    }

    override public func loadDisplayNode() {
        self.displayNode = ASDisplayNode()
        self.displayNodeDidLoad()
        self.install(LinkLensScreenView(report: self.report, mode: self.mode, colors: self.colors, via: nil))
    }

    private func install(_ view: LinkLensScreenView) {
        view.action = { [weak self] action in
            self?.handle(action)
        }
        self.displayNode.view.addSubview(view)
        self.screenView = view
        if let layout = self.lastLayout {
            view.frame = CGRect(origin: .zero, size: layout.size)
            view.update(size: layout.size, bottomInset: layout.bottomInset, sideInset: layout.sideInset)
        }
    }

    private func handle(_ action: LinkLensScreenView.Action) {
        switch action {
        case .close:
            self.dismissAnimated(completion: nil)
        case .open:
            self.dismissAnimated(completion: { [open = self.open] in open() })
        case .copy:
            self.copy(self.report.url)
            self.dismissAnimated(completion: nil)
        case .report:
            // Like Copy: the follow-up (a toast, Telegram's report flow) is shown first, under the sheet as it slides away.
            self.reportSite(self.report)
            self.dismissAnimated(completion: nil)
        case .reveal:
            self.revealDestination()
        }
    }

    /// Asks the shortener where it leads, then swaps the sheet for one about the real address.
    private func revealDestination() {
        guard self.resolver == nil else {
            return
        }
        self.screenView?.setRevealing()
        let resolver = LinkLensUnshortener()
        self.resolver = resolver
        let shortReport = self.report
        resolver.resolve(shortReport.url) { [weak self] destination in
            guard let self else {
                return
            }
            self.resolver = nil
            guard let destination, let next = analyzeLink(destination), next.host != shortReport.host else {
                self.screenView?.revealFailed()
                return
            }
            var via = shortReport.url
            if let range = via.range(of: "://") {
                via = String(via[range.upperBound...])
            }
            self.replace(with: next, via: via)
        }
    }

    private func replace(with next: LinkLensReport, via: String) {
        guard let old = self.screenView else {
            return
        }
        self.report = next
        let view = LinkLensScreenView(report: next, mode: self.mode, colors: self.colors, via: via)
        self.install(view)
        old.handOver()
        view.animateIn(replacing: true)
        UIView.animate(withDuration: 0.25, delay: 0.0, options: [.curveEaseIn], animations: {
            old.alpha = 0.0
        }, completion: { _ in
            old.removeFromSuperview()
        })
    }

    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        let bottom = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        let side = max(layout.safeInsets.left, layout.safeInsets.right)
        self.lastLayout = (layout.size, bottom, side)
        for case let view as LinkLensScreenView in self.displayNode.view.subviews {
            view.frame = CGRect(origin: .zero, size: layout.size)
            view.update(size: layout.size, bottomInset: bottom, sideInset: side)
        }
    }

    override public func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !self.didAppear {
            self.didAppear = true
            self.screenView?.animateIn(replacing: false)
        }
    }

    private func dismissAnimated(completion: (() -> Void)?) {
        self.resolver?.cancel()
        self.resolver = nil
        self.screenView?.animateOut { [weak self] in
            self?.presentingViewController?.dismiss(animated: false, completion: nil)
            self?.dismiss()
            self?.onDismiss?()
            completion?()
        }
    }
}

struct LinkLensColors {
    let isDark: Bool
    let card: UIColor
    let panel: UIColor
    let text: UIColor
    let secondary: UIColor
    let accent: UIColor
    let onAccent: UIColor
    let danger: UIColor
    let caution: UIColor
    let clear: UIColor
    let dim: UIColor

    init(presentationData: PresentationData) {
        let theme = presentationData.theme
        self.isDark = theme.overallDarkAppearance
        self.card = theme.actionSheet.opaqueItemBackgroundColor
        self.panel = theme.list.blocksBackgroundColor
        self.text = theme.list.itemPrimaryTextColor
        self.secondary = theme.list.itemSecondaryTextColor
        self.accent = theme.list.itemAccentColor
        self.onAccent = theme.list.itemCheckColors.foregroundColor
        self.danger = theme.list.itemDestructiveColor
        self.caution = self.isDark ? UIColor(red: 1.0, green: 0.624, blue: 0.039, alpha: 1.0) : UIColor(red: 1.0, green: 0.584, blue: 0.0, alpha: 1.0)
        self.clear = self.isDark ? UIColor(red: 0.188, green: 0.82, blue: 0.345, alpha: 1.0) : UIColor(red: 0.204, green: 0.78, blue: 0.349, alpha: 1.0)
        self.dim = UIColor(white: 0.0, alpha: self.isDark ? 0.55 : 0.4)
    }

    func tone(_ verdict: LinkLensReport.Verdict) -> UIColor {
        switch verdict {
        case .danger:
            return self.danger
        case .caution:
            return self.caution
        case .clear:
            return self.clear
        }
    }
}

/// The words shown for a report.
enum LinkLensText {
    static func title(_ verdict: LinkLensReport.Verdict) -> String {
        switch verdict {
        case .danger:
            return "This link looks fake"
        case .caution:
            return "Check this link first"
        case .clear:
            return "No warning signs"
        }
    }

    /// One sentence for the most serious finding.
    static func headline(_ report: LinkLensReport) -> String {
        let main = report.findings.max(by: { LinkLensReport.severity($0) < LinkLensReport.severity($1) })
        guard let main, LinkLensReport.severity(main) > .clear else {
            return "The address is what it looks like. Telegram checked it on your phone."
        }
        return self.sentence(main, report: report)
    }

    static func sentence(_ finding: LinkLensReport.Finding, report: LinkLensReport) -> String {
        switch finding {
        case let .impersonation(brand):
            return "It’s drawn to look like \(brand), but it’s a different site."
        case let .misspelling(brand, _):
            return "It’s one letter away from \(brand)."
        case let .brandInFront(brand, realDomain):
            return "It starts with \(brand), but the site is \(realDomain)."
        case let .brandInName(brand, realDomain):
            return "It uses a well-known name, but the site is \(realDomain), not \(brand)."
        case let .unofficialEnding(brand):
            return "It isn’t the official \(brand)."
        case let .mixedAlphabets(names):
            return "Its name mixes \(self.list(names)) letters, which can look identical."
        case let .foreignLetters(names):
            return "Its name uses \(self.list(names)) letters that can pass for Latin ones."
        case let .loginPart(realHost):
            return "Everything before “@” is ignored: it opens \(realHost)."
        case .shortener:
            return "It’s a short link: where it really goes is hidden."
        case .ipAddress:
            return "It opens a bare number address instead of a named site."
        case let .riskyEnding(ending):
            return "Addresses ending in \(ending) are often used for throwaway sites."
        case .hiddenCharacters:
            return "It contains invisible characters that change how it reads."
        case let .unusualScheme(scheme):
            return "It runs \(scheme): code instead of opening a page."
        case .notEncrypted:
            return "The connection isn’t encrypted (http)."
        case .textDiffers:
            return "The link’s text shows something other than where it goes."
        case .reportedBefore:
            return "You reported this site before."
        }
    }

    static func symbol(_ finding: LinkLensReport.Finding) -> String {
        switch finding {
        case .impersonation, .misspelling, .mixedAlphabets, .foreignLetters:
            return "textformat.abc"
        case .brandInFront, .brandInName, .unofficialEnding:
            return "building.columns"
        case .loginPart:
            return "at"
        case .shortener:
            return "link"
        case .ipAddress:
            return "number"
        case .riskyEnding:
            return "globe"
        case .hiddenCharacters:
            return "eye.slash"
        case .unusualScheme:
            return "chevron.left.forwardslash.chevron.right"
        case .notEncrypted:
            return "lock.open"
        case .textDiffers:
            return "text.quote"
        case .reportedBefore:
            return "flag.fill"
        }
    }

    private static func list(_ names: [String]) -> String {
        if names.count <= 1 {
            return names.first ?? ""
        }
        return names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "")
    }
}

final class LinkLensScreenView: UIView {
    enum Action {
        case close
        case open
        case copy
        case report
        case reveal
    }

    var action: ((Action) -> Void)?

    private let report: LinkLensReport
    private let mode: Mode
    private let colors: LinkLensColors
    private let tone: UIColor
    typealias Mode = LinkLensScreen.Mode

    private let via: String?
    private let dimView = UIView()
    private let card = UIView()
    private let badge = UIView()
    private let badgeGradient = CAGradientLayer()
    private let badgeAnimation = ComponentView<Empty>()
    private let viaLabel = UILabel()
    private let revealButton = UIButton(type: .custom)
    private let revealSpinner = UIActivityIndicatorView(style: .medium)
    private let titleLabel = UILabel()
    private let headlineLabel = UILabel()
    private let panel = UIView()
    private let domainRow: LinkLensDomainRow
    private let lens = LinkLensMagnifier()
    private let realCaption = UILabel()
    private let realLabel = UILabel()
    private var noteRows: [(chip: UILabel, text: UILabel)] = []
    private var findingRows: [(icon: UIImageView, text: UILabel)] = []
    private let urlLabel = UILabel()
    private let primaryButton = UIButton(type: .custom)
    private let secondaryButton = UIButton(type: .custom)
    private let reportButton = UIButton(type: .custom)

    private var size = CGSize()
    private var bottomInset: CGFloat = 0.0
    private var sideInset: CGFloat = 0.0
    private var lensLink: CADisplayLink?
    private var lensStart: CFTimeInterval = 0.0
    private var lensTargetX: CGFloat?
    private var revealed = Set<Int>()
    private var lastRevealHaptic: CFTimeInterval = 0.0

    init(report: LinkLensReport, mode: Mode, colors: LinkLensColors, via: String?) {
        self.report = report
        self.via = via
        self.mode = mode
        self.colors = colors
        self.tone = colors.tone(report.verdict)
        self.domainRow = LinkLensDomainRow(report: report, colors: colors)
        super.init(frame: .zero)

        self.dimView.backgroundColor = colors.dim
        self.dimView.alpha = 0.0
        self.dimView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.closePressed)))
        self.addSubview(self.dimView)

        self.card.backgroundColor = colors.card
        self.card.layer.cornerRadius = 38.0
        self.card.layer.cornerCurve = .continuous
        self.card.clipsToBounds = true
        self.addSubview(self.card)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(self.cardPanned(_:)))
        self.card.addGestureRecognizer(pan)

        // Telegram's own way to head a sheet: a filled circle with a white animation that plays once.
        self.badge.layer.cornerRadius = 40.0
        self.badge.clipsToBounds = true
        self.badgeGradient.colors = [self.tone.mixedWith(.white, alpha: 0.28).cgColor, self.tone.cgColor]
        self.badgeGradient.startPoint = CGPoint(x: 0.2, y: 0.0)
        self.badgeGradient.endPoint = CGPoint(x: 0.8, y: 1.0)
        self.badge.layer.addSublayer(self.badgeGradient)
        self.badge.isAccessibilityElement = false
        self.card.addSubview(self.badge)

        self.titleLabel.text = LinkLensText.title(report.verdict)
        self.titleLabel.font = UIFont.systemFont(ofSize: 22.0, weight: .bold)
        self.titleLabel.textColor = colors.text
        self.titleLabel.textAlignment = .center
        self.titleLabel.accessibilityTraits = .header
        self.card.addSubview(self.titleLabel)

        if via != nil && report.verdict == .clear {
            self.headlineLabel.text = "The short link opens a site with no warning signs."
        } else {
            self.headlineLabel.text = LinkLensText.headline(report)
        }
        self.headlineLabel.font = UIFont.systemFont(ofSize: 15.0)
        self.headlineLabel.textColor = colors.secondary
        self.headlineLabel.textAlignment = .center
        self.headlineLabel.numberOfLines = 0
        self.card.addSubview(self.headlineLabel)

        self.panel.backgroundColor = colors.panel
        self.panel.layer.cornerRadius = 20.0
        self.panel.layer.cornerCurve = .continuous
        self.panel.clipsToBounds = true
        self.card.addSubview(self.panel)
        if let via {
            self.viaLabel.text = "\(via) leads to"
            self.viaLabel.font = UIFont.systemFont(ofSize: 13.0)
            self.viaLabel.textColor = colors.secondary
            self.viaLabel.textAlignment = .center
            self.viaLabel.lineBreakMode = .byTruncatingMiddle
            self.panel.addSubview(self.viaLabel)
        }
        self.panel.addSubview(self.domainRow)
        if via == nil, report.findings.contains(.shortener) {
            self.revealButton.setTitle("Show where it goes", for: .normal)
            self.revealButton.setTitleColor(colors.accent, for: .normal)
            self.revealButton.setTitleColor(colors.secondary, for: .disabled)
            self.revealButton.titleLabel?.font = UIFont.systemFont(ofSize: 15.0, weight: .semibold)
            self.revealButton.backgroundColor = colors.accent.withAlphaComponent(0.12)
            self.revealButton.layer.cornerRadius = 17.0
            self.revealButton.layer.cornerCurve = .continuous
            self.revealButton.accessibilityHint = "Asks the short link service where it goes, without opening the page."
            self.revealButton.addTarget(self, action: #selector(self.revealPressed), for: .touchUpInside)
            self.panel.addSubview(self.revealButton)
            self.revealSpinner.color = colors.secondary
            self.revealSpinner.hidesWhenStopped = true
            self.panel.addSubview(self.revealSpinner)
        }
        self.lens.configure(replica: LinkLensDomainRow(report: report, colors: colors), colors: colors)
        self.lens.alpha = 0.0
        self.panel.addSubview(self.lens)
        self.panel.isAccessibilityElement = true
        self.panel.accessibilityLabel = self.domainAccessibilityLabel()

        if let imitates = report.imitates {
            self.realCaption.text = "Real address"
            self.realCaption.font = UIFont.systemFont(ofSize: 13.0)
            self.realCaption.textColor = colors.secondary
            self.panel.addSubview(self.realCaption)
            self.realLabel.text = imitates
            self.realLabel.font = UIFont.monospacedSystemFont(ofSize: 17.0, weight: .semibold)
            self.realLabel.textColor = colors.clear
            self.panel.addSubview(self.realLabel)
        }

        for glyph in report.glyphs {
            guard let note = glyph.note, !self.noteRows.contains(where: { $0.chip.text == glyph.character }) else {
                continue
            }
            let chip = UILabel()
            chip.text = glyph.character
            chip.font = UIFont.monospacedSystemFont(ofSize: 15.0, weight: .bold)
            chip.textColor = self.tone
            chip.textAlignment = .center
            chip.backgroundColor = self.tone.withAlphaComponent(0.14)
            chip.layer.cornerRadius = 7.0
            chip.clipsToBounds = true
            let text = UILabel()
            text.text = note
            text.font = UIFont.systemFont(ofSize: 14.0)
            text.textColor = colors.text
            text.numberOfLines = 0
            self.panel.addSubview(chip)
            self.panel.addSubview(text)
            self.noteRows.append((chip, text))
            if self.noteRows.count == 3 {
                break
            }
        }

        let main = report.findings.max(by: { LinkLensReport.severity($0) < LinkLensReport.severity($1) })
        for finding in report.findings where finding != main {
            let icon = UIImageView(image: UIImage(systemName: LinkLensText.symbol(finding), withConfiguration: UIImage.SymbolConfiguration(pointSize: 14.0, weight: .medium)))
            icon.tintColor = LinkLensReport.severity(finding) == .clear ? colors.secondary : colors.tone(LinkLensReport.severity(finding))
            icon.contentMode = .center
            let text = UILabel()
            text.text = LinkLensText.sentence(finding, report: report)
            text.font = UIFont.systemFont(ofSize: 14.0)
            text.textColor = colors.secondary
            text.numberOfLines = 0
            self.card.addSubview(icon)
            self.card.addSubview(text)
            self.findingRows.append((icon, text))
        }

        self.urlLabel.text = report.url
        self.urlLabel.font = UIFont.monospacedSystemFont(ofSize: 12.0, weight: .regular)
        self.urlLabel.textColor = colors.secondary
        self.urlLabel.numberOfLines = 2
        self.urlLabel.lineBreakMode = .byTruncatingMiddle
        self.urlLabel.textAlignment = .center
        self.urlLabel.accessibilityLabel = "Full link: \(report.url)"
        self.card.addSubview(self.urlLabel)

        let warns = report.verdict > .clear
        let primaryTitle = warns ? "Go Back" : "Open Link"
        let secondaryTitle = warns ? "Open Anyway" : "Copy Link"
        self.primaryButton.setTitle(primaryTitle, for: .normal)
        self.primaryButton.setTitleColor(colors.onAccent, for: .normal)
        self.primaryButton.titleLabel?.font = UIFont.systemFont(ofSize: 17.0, weight: .semibold)
        self.primaryButton.backgroundColor = colors.accent
        self.primaryButton.layer.cornerRadius = 26.0
        self.primaryButton.layer.cornerCurve = .continuous
        self.primaryButton.addTarget(self, action: #selector(self.primaryPressed), for: .touchUpInside)
        self.card.addSubview(self.primaryButton)

        let secondaryColor = report.verdict == .danger ? colors.danger : colors.accent
        self.secondaryButton.setTitle(secondaryTitle, for: .normal)
        self.secondaryButton.setTitleColor(secondaryColor, for: .normal)
        self.secondaryButton.titleLabel?.font = UIFont.systemFont(ofSize: 16.0, weight: .medium)
        self.secondaryButton.backgroundColor = colors.panel
        self.secondaryButton.layer.cornerRadius = 16.0
        self.secondaryButton.layer.cornerCurve = .continuous
        self.secondaryButton.addTarget(self, action: #selector(self.secondaryPressed), for: .touchUpInside)
        self.card.addSubview(self.secondaryButton)

        let flag = UIImage(bundleImageName: "Chat/Context Menu/Report")?.withRenderingMode(.alwaysTemplate)
        var reportConfiguration = UIButton.Configuration.plain()
        reportConfiguration.image = flag
        reportConfiguration.imagePadding = 6.0
        reportConfiguration.baseForegroundColor = colors.danger
        reportConfiguration.background.backgroundColor = colors.panel
        reportConfiguration.background.cornerRadius = 16.0
        var reportTitle = AttributedString("Report")
        reportTitle.font = UIFont.systemFont(ofSize: 16.0, weight: .medium)
        reportConfiguration.attributedTitle = reportTitle
        self.reportButton.configuration = reportConfiguration
        self.reportButton.configurationUpdateHandler = { button in
            // No dimming on press: the spring scale is the feedback.
            button.configuration?.baseForegroundColor = colors.danger
        }
        self.reportButton.accessibilityHint = "Reports the link to Telegram. Link Lens will always warn you about this site."
        self.reportButton.addTarget(self, action: #selector(self.reportPressed), for: .touchUpInside)
        self.card.addSubview(self.reportButton)

        for button in [self.primaryButton, self.secondaryButton, self.reportButton, self.revealButton] {
            button.addAction(UIAction { [weak button] _ in
                UIView.animate(withDuration: 0.12, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                    button?.transform = CGAffineTransform(scaleX: 0.96, y: 0.96)
                }
            }, for: [.touchDown, .touchDragEnter])
            button.addAction(UIAction { [weak button] _ in
                UIView.animate(withDuration: 0.5, delay: 0.0, usingSpringWithDamping: 0.5, initialSpringVelocity: 0.0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                    button?.transform = .identity
                }
            }, for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        }

        self.accessibilityViewIsModal = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.lensLink?.invalidate()
    }

    private func domainAccessibilityLabel() -> String {
        var label = "Address: \(self.report.host)."
        for (index, glyph) in self.report.glyphs.enumerated() {
            if let note = glyph.note {
                label += " Letter \(index + 1): \(note)."
            }
        }
        if let imitates = self.report.imitates {
            label += " Real address: \(imitates)."
        }
        return label
    }

    // MARK: Layout

    func update(size: CGSize, bottomInset: CGFloat, sideInset: CGFloat) {
        self.size = size
        self.bottomInset = bottomInset
        self.sideInset = sideInset
        self.setNeedsLayout()
        self.layoutIfNeeded()
    }

    private func place(_ view: UIView, _ frame: CGRect) {
        view.bounds = CGRect(origin: .zero, size: frame.size)
        view.center = CGPoint(x: frame.midX, y: frame.midY)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = self.size == .zero ? self.bounds.size : self.size
        self.dimView.frame = CGRect(origin: .zero, size: size)

        let margin: CGFloat = 8.0
        let cardWidth = min(size.width - margin * 2.0 - self.sideInset * 2.0, 460.0)
        let inner: CGFloat = 24.0
        let contentWidth = cardWidth - inner * 2.0
        var y: CGFloat = 28.0

        let badgeSize: CGFloat = 80.0
        self.place(self.badge, CGRect(x: (cardWidth - badgeSize) / 2.0, y: y, width: badgeSize, height: badgeSize))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.badgeGradient.frame = self.badge.bounds
        CATransaction.commit()
        let animationSize = self.badgeAnimation.update(
            transition: .immediate,
            component: AnyComponent(LottieComponent(
                content: LottieComponent.AppBundleContent(name: self.report.verdict == .danger ? "SessionReviewIcon" : "anim_antispam"),
                color: .white,
                startingPosition: .begin
            )),
            environment: {},
            containerSize: CGSize(width: 58.0, height: 58.0)
        )
        if let animationView = self.badgeAnimation.view {
            if animationView.superview == nil {
                self.badge.addSubview(animationView)
            }
            animationView.frame = CGRect(x: (badgeSize - animationSize.width) / 2.0, y: (badgeSize - animationSize.height) / 2.0, width: animationSize.width, height: animationSize.height)
        }
        y += badgeSize + 16.0

        let titleHeight = ceil(self.titleLabel.sizeThatFits(CGSize(width: contentWidth, height: .greatestFiniteMagnitude)).height)
        self.titleLabel.frame = CGRect(x: inner, y: y, width: contentWidth, height: titleHeight)
        y += titleHeight + 6.0
        let headlineHeight = ceil(self.headlineLabel.sizeThatFits(CGSize(width: contentWidth, height: .greatestFiniteMagnitude)).height)
        self.headlineLabel.frame = CGRect(x: inner, y: y, width: contentWidth, height: headlineHeight)
        y += headlineHeight + 18.0

        // The address panel.
        let panelInner: CGFloat = 16.0
        let rowWidth = contentWidth - panelInner * 2.0
        var panelY: CGFloat = 18.0
        if self.via != nil {
            self.viaLabel.frame = CGRect(x: panelInner, y: panelY - 4.0, width: rowWidth, height: 18.0)
            panelY += 18.0
        }
        let rowSize = self.domainRow.layout(maxWidth: rowWidth)
        self.domainRow.frame = CGRect(x: panelInner + floor((rowWidth - rowSize.width) / 2.0), y: panelY, width: rowSize.width, height: rowSize.height)
        self.lens.layoutReplica(maxWidth: rowWidth, rowFrame: self.domainRow.frame)
        panelY += rowSize.height + 14.0
        if self.revealButton.superview != nil {
            let title = self.revealButton.title(for: .normal) ?? ""
            let titleWidth = ceil((title as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 15.0, weight: .semibold)]).width)
            let width = min(rowWidth, titleWidth + 36.0)
            self.place(self.revealButton, CGRect(x: panelInner + floor((rowWidth - width) / 2.0), y: panelY - 2.0, width: width, height: 34.0))
            self.revealSpinner.center = CGPoint(x: panelInner + floor((rowWidth - width) / 2.0) - 16.0, y: panelY + 15.0)
            panelY += 34.0 + 14.0
        }
        if self.report.imitates != nil {
            let captionSize = self.realCaption.sizeThatFits(CGSize(width: rowWidth, height: 20.0))
            let realSize = self.realLabel.sizeThatFits(CGSize(width: rowWidth, height: 24.0))
            let total = captionSize.width + 8.0 + realSize.width
            let x = panelInner + max(0.0, floor((rowWidth - total) / 2.0))
            self.realCaption.frame = CGRect(x: x, y: panelY + floor((realSize.height - captionSize.height) / 2.0), width: captionSize.width, height: captionSize.height)
            self.realLabel.frame = CGRect(x: x + captionSize.width + 8.0, y: panelY, width: min(realSize.width, rowWidth - captionSize.width - 8.0), height: realSize.height)
            panelY += realSize.height + 14.0
        }
        if !self.noteRows.isEmpty {
            panelY += 2.0
            for row in self.noteRows {
                let chipSize = CGSize(width: max(26.0, row.chip.intrinsicContentSize.width + 12.0), height: 26.0)
                let textHeight = ceil(row.text.sizeThatFits(CGSize(width: rowWidth - chipSize.width - 10.0, height: .greatestFiniteMagnitude)).height)
                let rowHeight = max(chipSize.height, textHeight)
                row.chip.frame = CGRect(x: panelInner, y: panelY + floor((rowHeight - chipSize.height) / 2.0), width: chipSize.width, height: chipSize.height)
                row.text.frame = CGRect(x: panelInner + chipSize.width + 10.0, y: panelY + floor((rowHeight - textHeight) / 2.0), width: rowWidth - chipSize.width - 10.0, height: textHeight)
                panelY += rowHeight + 8.0
            }
            panelY += 6.0
        }
        panelY += 4.0
        self.panel.frame = CGRect(x: inner, y: y, width: contentWidth, height: panelY)
        y += panelY + 16.0

        for row in self.findingRows {
            let textHeight = ceil(row.text.sizeThatFits(CGSize(width: contentWidth - 30.0, height: .greatestFiniteMagnitude)).height)
            row.icon.frame = CGRect(x: inner, y: y, width: 20.0, height: max(20.0, min(textHeight, 20.0)))
            row.text.frame = CGRect(x: inner + 30.0, y: y, width: contentWidth - 30.0, height: textHeight)
            y += textHeight + 10.0
        }
        if !self.findingRows.isEmpty {
            y += 4.0
        }

        let urlHeight = ceil(self.urlLabel.sizeThatFits(CGSize(width: contentWidth, height: 40.0)).height)
        self.urlLabel.frame = CGRect(x: inner, y: y, width: contentWidth, height: min(urlHeight, 32.0))
        y += min(urlHeight, 32.0) + 20.0

        self.place(self.primaryButton, CGRect(x: inner, y: y, width: contentWidth, height: 52.0))
        y += 52.0 + 6.0
        let halfWidth = floor((contentWidth - 10.0) / 2.0)
        self.place(self.secondaryButton, CGRect(x: inner, y: y + 4.0, width: halfWidth, height: 46.0))
        self.place(self.reportButton, CGRect(x: inner + contentWidth - halfWidth, y: y + 4.0, width: halfWidth, height: 46.0))
        y += 50.0 + max(16.0, self.bottomInset - margin + 4.0)

        let cardFrame = CGRect(x: floor((size.width - cardWidth) / 2.0), y: size.height - margin - y, width: cardWidth, height: y)
        self.card.bounds = CGRect(origin: .zero, size: cardFrame.size)
        self.card.center = CGPoint(x: cardFrame.midX, y: cardFrame.midY)
    }

    // MARK: Motion

    func animateIn(replacing: Bool) {
        self.layoutIfNeeded()
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        let height = self.card.bounds.height
        if replacing {
            self.dimView.alpha = 1.0
        } else {
            UIView.animate(withDuration: 0.25) {
                self.dimView.alpha = 1.0
            }
        }
        (self.badgeAnimation.view as? LottieComponent.View)?.playOnce(delay: reduceMotion ? 0.0 : 0.22)
        if replacing && !reduceMotion {
            self.card.alpha = 0.0
            self.card.transform = CGAffineTransform(translationX: 0.0, y: 50.0).scaledBy(x: 0.96, y: 0.96)
            UIView.animate(withDuration: 0.6, delay: 0.05, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.0, options: [.allowUserInteraction]) {
                self.card.alpha = 1.0
                self.card.transform = .identity
            }
            self.badge.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
            UIView.animate(withDuration: 0.7, delay: 0.15, usingSpringWithDamping: 0.55, initialSpringVelocity: 0.0, options: []) {
                self.badge.transform = .identity
            }
        } else if reduceMotion {
            self.card.alpha = 0.0
            UIView.animate(withDuration: 0.25) {
                self.card.alpha = 1.0
            }
        } else {
            self.card.transform = CGAffineTransform(translationX: 0.0, y: height + 20.0)
            UIView.animate(withDuration: 0.55, delay: 0.0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0.0, options: [.allowUserInteraction]) {
                self.card.transform = .identity
            }
            self.badge.transform = CGAffineTransform(scaleX: 0.5, y: 0.5).rotated(by: -0.35)
            self.badge.alpha = 0.0
            UIView.animate(withDuration: 0.7, delay: 0.12, usingSpringWithDamping: 0.55, initialSpringVelocity: 0.0, options: []) {
                self.badge.transform = .identity
                self.badge.alpha = 1.0
            }
        }

        switch self.report.verdict {
        case .danger:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .caution:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .clear:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }

        // The address types itself in, then the lens reads it.
        self.domainRow.animateIn(reduceMotion: reduceMotion)
        if reduceMotion {
            self.revealAll(animated: false)
            if let x = self.domainRow.firstMarkedCenterX() {
                self.lens.center = CGPoint(x: self.domainRow.frame.minX + x, y: self.domainRow.frame.midY)
                self.lens.update(center: self.lens.center, rowFrame: self.domainRow.frame)
                UIView.animate(withDuration: 0.25, delay: 0.3) {
                    self.lens.alpha = 1.0
                }
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 + Double(self.report.glyphs.count) * 0.012) { [weak self] in
                self?.startLensSweep()
            }
        }
    }

    private func startLensSweep() {
        let row = self.domainRow.frame
        self.lens.update(center: CGPoint(x: row.minX - 10.0, y: row.midY), rowFrame: row)
        UIView.animate(withDuration: 0.2) {
            self.lens.alpha = 1.0
        }
        self.lensTargetX = self.domainRow.firstMarkedCenterX().map { row.minX + $0 }
        self.lensStart = CACurrentMediaTime()
        let link = CADisplayLink(target: LinkLensWeakTarget(self), selector: #selector(LinkLensWeakTarget.tick))
        link.add(to: .main, forMode: .common)
        self.lensLink = link
    }

    fileprivate func lensTick() {
        let row = self.domainRow.frame
        let elapsed = CACurrentMediaTime() - self.lensStart
        let sweep: Double = min(1.6, max(0.75, Double(row.width) / 260.0))
        let startX = row.minX - 10.0
        let endX = row.maxX + 10.0
        var x: CGFloat
        var finished = false
        if elapsed < sweep {
            let t = CGFloat(elapsed / sweep)
            let eased = t < 0.5 ? 2.0 * t * t : 1.0 - pow(-2.0 * t + 2.0, 2.0) / 2.0
            x = startX + (endX - startX) * eased
        } else if let target = self.lensTargetX {
            // Back to the first marked letter on a soft spring.
            let t = CGFloat(min(1.0, (elapsed - sweep) / 0.7))
            let spring = 1.0 - exp(-6.0 * t) * cos(9.0 * t)
            x = endX + (target - endX) * spring
            finished = t >= 1.0
            if finished {
                x = target
            }
        } else {
            x = endX
            finished = true
        }
        // A letter changes colour as the lens passes over it.
        for index in self.domainRow.markedIndices where !self.revealed.contains(index) {
            if let glyphX = self.domainRow.centerX(of: index), row.minX + glyphX <= x {
                self.revealed.insert(index)
                self.domainRow.reveal(index: index, animated: true)
                self.lens.replicaRow?.reveal(index: index, animated: true)
                let now = CACurrentMediaTime()
                if now - self.lastRevealHaptic > 0.07 {
                    self.lastRevealHaptic = now
                    UISelectionFeedbackGenerator().selectionChanged()
                }
            }
        }
        self.lens.update(center: CGPoint(x: x, y: row.midY), rowFrame: row)
        if finished {
            self.lensLink?.invalidate()
            self.lensLink = nil
            self.revealAll(animated: true)
            if self.lensTargetX != nil {
                self.lens.pulse()
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                // Hold on the giveaway letter for a moment, then lift away so the whole address reads cleanly.
                UIView.animate(withDuration: 0.45, delay: 1.3, options: [.curveEaseInOut, .allowUserInteraction], animations: {
                    self.lens.alpha = 0.0
                    self.lens.transform = CGAffineTransform(translationX: 0.0, y: -18.0).scaledBy(x: 0.7, y: 0.7)
                })
            } else {
                UIView.animate(withDuration: 0.3) {
                    self.lens.alpha = 0.0
                }
            }
        }
    }

    private func revealAll(animated: Bool) {
        for index in self.domainRow.markedIndices where !self.revealed.contains(index) {
            self.revealed.insert(index)
            self.domainRow.reveal(index: index, animated: animated)
            self.lens.replicaRow?.reveal(index: index, animated: animated)
        }
    }

    func animateOut(completion: @escaping () -> Void) {
        self.lensLink?.invalidate()
        self.lensLink = nil
        self.isUserInteractionEnabled = false
        UIView.animate(withDuration: 0.22) {
            self.dimView.alpha = 0.0
        }
        UIView.animate(withDuration: 0.26, delay: 0.0, options: [.curveEaseIn, .beginFromCurrentState], animations: {
            self.card.transform = CGAffineTransform(translationX: 0.0, y: self.card.bounds.height + 20.0)
        }, completion: { _ in
            completion()
        })
    }

    /// Another sheet takes over: its dim is already in place, so this one's goes at once.
    func handOver() {
        self.lensLink?.invalidate()
        self.lensLink = nil
        self.isUserInteractionEnabled = false
        self.dimView.alpha = 0.0
        UIView.animate(withDuration: 0.25, delay: 0.0, options: [.curveEaseIn], animations: {
            self.card.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
        })
    }

    func setRevealing() {
        self.revealButton.isEnabled = false
        self.revealButton.setTitle("Checking…", for: .disabled)
        self.revealSpinner.startAnimating()
        self.setNeedsLayout()
    }

    func revealFailed() {
        self.revealSpinner.stopAnimating()
        self.revealButton.setTitle("Couldn’t find out", for: .disabled)
        self.setNeedsLayout()
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
        shake.values = [0.0, -8.0, 7.0, -5.0, 3.0, 0.0]
        shake.duration = 0.4
        self.revealButton.layer.add(shake, forKey: "shake")
    }

    // MARK: Actions

    @objc private func reportPressed() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        self.action?(.report)
    }

    @objc private func revealPressed() {
        UISelectionFeedbackGenerator().selectionChanged()
        self.action?(.reveal)
    }

    @objc private func closePressed() {
        self.action?(.close)
    }

    @objc private func primaryPressed() {
        if self.report.verdict > .clear {
            self.action?(.close)
        } else {
            self.action?(.open)
        }
    }

    @objc private func secondaryPressed() {
        if self.report.verdict > .clear {
            self.action?(.open)
        } else {
            self.action?(.copy)
        }
    }

    @objc private func cardPanned(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: self)
        switch gesture.state {
        case .changed:
            let y = translation.y > 0.0 ? translation.y : translation.y * 0.15
            self.card.transform = CGAffineTransform(translationX: 0.0, y: y)
            self.dimView.alpha = 1.0 - min(1.0, max(0.0, y) / max(1.0, self.card.bounds.height))
        case .ended, .cancelled:
            if translation.y > 120.0 || gesture.velocity(in: self).y > 900.0 {
                self.action?(.close)
            } else {
                UIView.animate(withDuration: 0.5, delay: 0.0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.0, options: [.allowUserInteraction]) {
                    self.card.transform = .identity
                    self.dimView.alpha = 1.0
                }
            }
        default:
            break
        }
    }
}

private final class LinkLensWeakTarget: NSObject {
    weak var view: LinkLensScreenView?

    init(_ view: LinkLensScreenView) {
        self.view = view
    }

    @objc func tick() {
        self.view?.lensTick()
    }
}

/// The address, one label per character, so letters can be marked and animated one by one. The site's own name is
/// bold, what comes before it is dimmed.
final class LinkLensDomainRow: UIView {
    private let report: LinkLensReport
    private let colors: LinkLensColors
    private let tone: UIColor
    private var labels: [UILabel] = []
    private var marks: [Int: UIView] = [:]
    private var fontSize: CGFloat = 26.0
    let markedIndices: [Int]

    init(report: LinkLensReport, colors: LinkLensColors) {
        self.report = report
        self.colors = colors
        self.tone = colors.tone(report.verdict)
        let noted = report.glyphs.enumerated().compactMap { $0.element.note != nil ? $0.offset : nil }
        let pointsAtRealSite = report.findings.contains(where: {
            switch $0 {
            case .brandInFront, .loginPart:
                return true
            default:
                return false
            }
        })
        if noted.isEmpty, pointsAtRealSite, report.registrableDomain.count < report.host.count {
            // A famous name in front of another site: the site itself is what to look at.
            self.markedIndices = report.glyphs.enumerated().compactMap { $0.element.isRegistrable ? $0.offset : nil }
        } else {
            self.markedIndices = noted
        }
        super.init(frame: .zero)
        self.isUserInteractionEnabled = false
        for (index, glyph) in report.glyphs.enumerated() {
            let label = UILabel()
            label.text = glyph.character
            label.textColor = glyph.isRegistrable ? colors.text : colors.secondary
            label.textAlignment = .center
            if self.markedIndices.contains(index) {
                let mark = UIView()
                mark.backgroundColor = self.tone.withAlphaComponent(0.16)
                mark.layer.cornerRadius = 6.0
                mark.layer.cornerCurve = .continuous
                mark.alpha = 0.0
                self.addSubview(mark)
                self.marks[index] = mark
            }
            self.addSubview(label)
            self.labels.append(label)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func font(for index: Int) -> UIFont {
        let glyph = self.report.glyphs[index]
        return UIFont.monospacedSystemFont(ofSize: self.fontSize, weight: glyph.isRegistrable ? .semibold : .regular)
    }

    /// Lays the letters out at the largest size, from 26 down to 13 points, that fits on one line.
    func layout(maxWidth: CGFloat) -> CGSize {
        var size: CGFloat = 26.0
        var widths: [CGFloat] = []
        var height: CGFloat = 0.0
        while true {
            self.fontSize = size
            widths = self.labels.indices.map { index in
                let label = self.labels[index]
                label.font = self.font(for: index)
                return ceil(label.sizeThatFits(CGSize(width: 200.0, height: 100.0)).width)
            }
            height = ceil(UIFont.monospacedSystemFont(ofSize: size, weight: .semibold).lineHeight)
            if widths.reduce(0.0, +) <= maxWidth || size <= 13.0 {
                break
            }
            size -= 1.0
        }
        var x: CGFloat = 0.0
        for (index, label) in self.labels.enumerated() {
            let width = widths[index]
            label.frame = CGRect(x: x, y: 0.0, width: width, height: height)
            if let mark = self.marks[index] {
                mark.frame = CGRect(x: x - 2.0, y: 1.0, width: width + 4.0, height: height - 2.0)
            }
            x += width
        }
        return CGSize(width: min(x, maxWidth), height: height)
    }

    func centerX(of index: Int) -> CGFloat? {
        guard index < self.labels.count else {
            return nil
        }
        return self.labels[index].frame.midX
    }

    /// Where the lens parks: on the first marked letter, or the middle of a marked run such as the real site's name.
    func firstMarkedCenterX() -> CGFloat? {
        guard let first = self.markedIndices.first, let firstX = self.centerX(of: first) else {
            return nil
        }
        var last = first
        while self.markedIndices.contains(last + 1) {
            last += 1
        }
        guard last > first, let lastX = self.centerX(of: last) else {
            return firstX
        }
        return (firstX + lastX) / 2.0
    }

    func reveal(index: Int, animated: Bool) {
        guard index < self.labels.count, let mark = self.marks[index] else {
            return
        }
        let label = self.labels[index]
        let changes = {
            mark.alpha = 1.0
            label.textColor = self.tone
        }
        if animated {
            UIView.transition(with: label, duration: 0.2, options: .transitionCrossDissolve, animations: changes)
            mark.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
            UIView.animate(withDuration: 0.5, delay: 0.0, usingSpringWithDamping: 0.55, initialSpringVelocity: 0.0, options: []) {
                mark.transform = .identity
            }
        } else {
            changes()
        }
    }

    func animateIn(reduceMotion: Bool) {
        guard !reduceMotion else {
            return
        }
        for (index, label) in self.labels.enumerated() {
            label.alpha = 0.0
            label.transform = CGAffineTransform(translationX: 0.0, y: 6.0)
            UIView.animate(withDuration: 0.35, delay: 0.25 + Double(index) * 0.012, options: [.curveEaseOut]) {
                label.alpha = 1.0
                label.transform = .identity
            }
        }
    }
}

/// A round lens that shows the address under it 1.8 times larger.
final class LinkLensMagnifier: UIView {
    private let clip = UIView()
    private let ring = UIView()
    private let handle = UIView()
    private(set) var replicaRow: LinkLensDomainRow?
    private var replicaRowSize = CGSize()
    private let diameter: CGFloat = 60.0
    private let zoom: CGFloat = 1.6

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.bounds = CGRect(x: 0.0, y: 0.0, width: self.diameter, height: self.diameter)
        self.clip.frame = self.bounds
        self.clip.layer.cornerRadius = self.diameter / 2.0
        self.clip.clipsToBounds = true
        self.addSubview(self.clip)
        self.ring.frame = self.bounds
        self.ring.layer.cornerRadius = self.diameter / 2.0
        self.ring.layer.borderWidth = 2.5
        self.ring.isUserInteractionEnabled = false
        self.addSubview(self.ring)
        self.layer.shadowColor = UIColor.black.cgColor
        self.layer.shadowOpacity = 0.18
        self.layer.shadowRadius = 8.0
        self.layer.shadowOffset = CGSize(width: 0.0, height: 3.0)
        self.handle.bounds = CGRect(x: 0.0, y: 0.0, width: 6.0, height: 16.0)
        self.handle.layer.cornerRadius = 3.0
        self.handle.center = CGPoint(x: self.diameter * 0.5 + cos(.pi / 4.0) * (self.diameter * 0.5 + 6.0), y: self.diameter * 0.5 + sin(.pi / 4.0) * (self.diameter * 0.5 + 6.0))
        self.handle.transform = CGAffineTransform(rotationAngle: -.pi / 4.0)
        self.addSubview(self.handle)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(replica: LinkLensDomainRow, colors: LinkLensColors) {
        self.replicaRow = replica
        self.clip.backgroundColor = colors.panel
        self.clip.addSubview(replica)
        self.ring.layer.borderColor = colors.secondary.withAlphaComponent(0.55).cgColor
        self.handle.backgroundColor = colors.secondary.withAlphaComponent(0.55)
    }

    func layoutReplica(maxWidth: CGFloat, rowFrame: CGRect) {
        guard let replica = self.replicaRow else {
            return
        }
        self.replicaRowSize = replica.layout(maxWidth: maxWidth)
        replica.bounds = CGRect(origin: .zero, size: self.replicaRowSize)
        self.update(center: self.center, rowFrame: rowFrame)
    }

    /// Moves the lens; the copy inside is scaled about the lens's centre so the letter under it stays under it.
    func update(center: CGPoint, rowFrame: CGRect) {
        self.center = center
        guard let replica = self.replicaRow else {
            return
        }
        // Where the row's origin sits relative to the lens's centre, scaled.
        let offsetX = (rowFrame.minX - center.x) * self.zoom
        let offsetY = (rowFrame.minY - center.y) * self.zoom
        replica.transform = CGAffineTransform(scaleX: self.zoom, y: self.zoom)
        replica.center = CGPoint(
            x: self.diameter / 2.0 + offsetX + self.replicaRowSize.width * self.zoom / 2.0,
            y: self.diameter / 2.0 + offsetY + self.replicaRowSize.height * self.zoom / 2.0
        )
    }

    func pulse() {
        UIView.animate(withDuration: 0.16, delay: 0.0, options: [.curveEaseOut]) {
            self.transform = CGAffineTransform(scaleX: 1.12, y: 1.12)
        } completion: { _ in
            UIView.animate(withDuration: 0.5, delay: 0.0, usingSpringWithDamping: 0.45, initialSpringVelocity: 0.0, options: []) {
                self.transform = .identity
            }
        }
    }
}
