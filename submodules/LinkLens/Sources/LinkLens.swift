import Foundation
import UrlWhitelist

/// Link Lens looks at the address a link really opens and tells, in plain words, whether it is trying to look like
/// something it is not: a lookalike of a well-known site, letters from another alphabet, a misspelling, a famous name
/// in front of an unknown site, a hidden login part, a shortener that hides the destination.
///
/// Everything happens on the device, from the address alone. Nothing is sent anywhere.
public struct LinkLensReport: Equatable {
    public enum Verdict: Int, Comparable {
        /// Nothing suspicious was found.
        case clear = 0
        /// Worth a look before opening.
        case caution = 1
        /// Very likely made to deceive.
        case danger = 2

        public static func < (lhs: Verdict, rhs: Verdict) -> Bool {
            return lhs.rawValue < rhs.rawValue
        }
    }

    public enum Finding: Equatable {
        /// The address is drawn with letters that make it read as a well-known site (telegrаm.org with a Cyrillic а,
        /// teIegram.org with a capital I, telegrarn.org with "rn").
        case impersonation(brand: String)
        /// One letter away from a well-known site (telegarm.org, telegam.org).
        case misspelling(brand: String, likely: Bool)
        /// A well-known address is put in front of another site (telegram.org.verify-login.ru).
        case brandInFront(brand: String, realDomain: String)
        /// A well-known name is part of an unknown site's name (telegram-premium.app, wallet-telegram.com).
        case brandInName(brand: String, realDomain: String)
        /// The well-known name with a different ending (telegram.cc instead of telegram.org).
        case unofficialEnding(brand: String)
        /// Letters from more than one alphabet in one name.
        case mixedAlphabets(names: [String])
        /// Letters that are not plain Latin ones, without a famous site to compare with.
        case foreignLetters(names: [String])
        /// Text before an "@" in the address, which browsers treat as a user name: the site is what comes after it.
        case loginPart(realHost: String)
        /// A link shortener: the real destination is not visible.
        case shortener
        /// A bare IP address instead of a name.
        case ipAddress
        /// An ending often used by throwaway sites.
        case riskyEnding(String)
        /// Invisible or direction-changing characters.
        case hiddenCharacters
        /// Not a web address at all (javascript:, data:).
        case unusualScheme(String)
        /// Plain http: the connection is not encrypted.
        case notEncrypted
        /// The link's text shows something else than the address it opens.
        case textDiffers
        /// The person reported this site from Link Lens before.
        case reportedBefore
    }

    /// One character of the shown host, and why it is marked, if it is.
    public struct Glyph: Equatable {
        public let character: String
        public let note: String?
        public let isRegistrable: Bool
    }

    public let url: String
    /// The host the link really opens, in readable (Unicode) form.
    public let host: String
    /// The part of the host that names the site, "evil.com" for "telegram.org.evil.com".
    public let registrableDomain: String
    public let glyphs: [Glyph]
    /// The official address the link imitates, if any.
    public let imitates: String?
    public let findings: [Finding]

    public var verdict: Verdict {
        return self.findings.map(LinkLensReport.severity).max() ?? .clear
    }

    public static func severity(_ finding: Finding) -> Verdict {
        switch finding {
        case .impersonation, .brandInFront, .mixedAlphabets, .loginPart, .hiddenCharacters, .unusualScheme, .reportedBefore:
            return .danger
        case let .misspelling(_, likely):
            return likely ? .danger : .caution
        case .brandInName, .unofficialEnding, .foreignLetters, .shortener, .ipAddress, .riskyEnding:
            return .caution
        case .notEncrypted, .textDiffers:
            return .clear
        }
    }
}

/// A site people are likely to be lured to fakes of, with the addresses it really uses.
struct LinkLensBrand {
    let name: String
    /// Registrable domains the brand really uses. The first one is shown as "the real address".
    let domains: [String]
    /// The name as it appears in addresses ("telegram"), compared through `skeleton`.
    let label: String
    /// Whether the same name with another ending is worth a warning. True for brands whose fakes are common and that
    /// do not use country endings.
    let strictEnding: Bool
}

let linkLensBrands: [LinkLensBrand] = [
    LinkLensBrand(name: "Telegram", domains: ["telegram.org", "t.me", "telegram.me", "telegra.ph", "telesco.pe", "tg.dev"], label: "telegram", strictEnding: true),
    LinkLensBrand(name: "Fragment", domains: ["fragment.com"], label: "fragment", strictEnding: true),
    LinkLensBrand(name: "TON", domains: ["ton.org"], label: "tonorg", strictEnding: false),
    LinkLensBrand(name: "Tonkeeper", domains: ["tonkeeper.com"], label: "tonkeeper", strictEnding: true),
    LinkLensBrand(name: "Wallet", domains: ["wallet.tg"], label: "wallettg", strictEnding: false),
    LinkLensBrand(name: "Binance", domains: ["binance.com"], label: "binance", strictEnding: true),
    LinkLensBrand(name: "Bybit", domains: ["bybit.com"], label: "bybit", strictEnding: true),
    LinkLensBrand(name: "OKX", domains: ["okx.com"], label: "okx", strictEnding: false),
    LinkLensBrand(name: "Coinbase", domains: ["coinbase.com"], label: "coinbase", strictEnding: true),
    LinkLensBrand(name: "MetaMask", domains: ["metamask.io"], label: "metamask", strictEnding: true),
    LinkLensBrand(name: "Trust Wallet", domains: ["trustwallet.com"], label: "trustwallet", strictEnding: true),
    LinkLensBrand(name: "PayPal", domains: ["paypal.com"], label: "paypal", strictEnding: false),
    LinkLensBrand(name: "Google", domains: ["google.com", "googleapis.com", "googleusercontent.com", "gstatic.com", "googlevideo.com", "google.dev"], label: "google", strictEnding: false),
    LinkLensBrand(name: "Apple", domains: ["apple.com", "icloud.com", "apple.news", "apple.co", "mzstatic.com", "icloud-content.com", "appleid.apple.com"], label: "apple", strictEnding: false),
    LinkLensBrand(name: "iCloud", domains: ["icloud.com"], label: "icloud", strictEnding: false),
    LinkLensBrand(name: "Microsoft", domains: ["microsoft.com", "live.com", "microsoftonline.com", "office.com", "microsoft365.com"], label: "microsoft", strictEnding: false),
    LinkLensBrand(name: "Instagram", domains: ["instagram.com"], label: "instagram", strictEnding: true),
    LinkLensBrand(name: "Facebook", domains: ["facebook.com", "fb.com", "fbcdn.net", "facebook.net"], label: "facebook", strictEnding: false),
    LinkLensBrand(name: "WhatsApp", domains: ["whatsapp.com"], label: "whatsapp", strictEnding: true),
    LinkLensBrand(name: "Amazon", domains: ["amazon.com", "amazonaws.com", "media-amazon.com"], label: "amazon", strictEnding: false),
    LinkLensBrand(name: "Netflix", domains: ["netflix.com", "nflxext.com", "nflxvideo.net"], label: "netflix", strictEnding: false),
    LinkLensBrand(name: "Steam", domains: ["steamcommunity.com", "steampowered.com", "steamstatic.com"], label: "steamcommunity", strictEnding: true),
    LinkLensBrand(name: "Steam", domains: ["steampowered.com", "steamcommunity.com", "steamstatic.com"], label: "steampowered", strictEnding: true),
    LinkLensBrand(name: "Discord", domains: ["discord.com", "discord.gg"], label: "discord", strictEnding: false),
    LinkLensBrand(name: "GitHub", domains: ["github.com", "githubusercontent.com", "github.io"], label: "github", strictEnding: false),
    LinkLensBrand(name: "YouTube", domains: ["youtube.com", "youtu.be"], label: "youtube", strictEnding: false),
    LinkLensBrand(name: "TikTok", domains: ["tiktok.com"], label: "tiktok", strictEnding: false),
    LinkLensBrand(name: "Revolut", domains: ["revolut.com"], label: "revolut", strictEnding: false),
    LinkLensBrand(name: "Gosuslugi", domains: ["gosuslugi.ru"], label: "gosuslugi", strictEnding: true),
    LinkLensBrand(name: "Kaspi", domains: ["kaspi.kz"], label: "kaspi", strictEnding: true),
]

private let shorteners: Set<String> = [
    "bit.ly", "bitly.com", "tinyurl.com", "t.co", "goo.gl", "ow.ly", "is.gd", "v.gd", "cutt.ly", "rb.gy", "shorturl.at",
    "tiny.cc", "buff.ly", "clck.ru", "goo.su", "u.to", "rebrand.ly", "s.id", "t.ly", "lnkd.in", "qr.ae", "surl.li",
    "shorturl.asia", "tiny.one", "bit.do", "urlz.fr", "l.ead.me", "linktr.ee",
]

private let riskyEndings: Set<String> = [
    "zip", "mov", "xyz", "top", "click", "country", "gq", "tk", "ml", "cf", "ga", "work", "rest", "cam", "icu", "sbs",
    "cfd", "buzz", "monster", "lol", "quest", "bond", "cyou", "beauty", "hair",
]

/// Second-level names under which a country ending takes three labels to name a site ("bbc.co.uk").
private let secondLevelNames: Set<String> = ["co", "com", "org", "net", "gov", "edu", "ac", "or", "ne", "go", "msk", "spb"]

/// Characters that are drawn like a Latin letter, by the letter they are drawn like.
private let confusables: [UInt32: String] = [
    // Cyrillic
    0x0430: "a", 0x0435: "e", 0x0451: "e", 0x043E: "o", 0x0440: "p", 0x0441: "c", 0x0443: "y", 0x0445: "x",
    0x0456: "i", 0x0457: "i", 0x0458: "j", 0x0455: "s", 0x0501: "d", 0x04BB: "h", 0x04CF: "l", 0x043A: "k",
    0x043C: "m", 0x0442: "t", 0x051B: "q", 0x051D: "w", 0x044C: "b", 0x0432: "b", 0x043D: "h", 0x0433: "r",
    // Greek
    0x03BF: "o", 0x03B1: "a", 0x03BD: "v", 0x03B9: "i", 0x03BA: "k", 0x03C1: "p", 0x03C4: "t", 0x03C5: "u",
    0x03C7: "x", 0x03B5: "e", 0x03B7: "n", 0x03C9: "w",
    // Armenian
    0x0585: "o", 0x0570: "h", 0x0578: "n", 0x057C: "n", 0x0561: "w", 0x0566: "q",
    // Latin lookalikes
    0x0131: "i", 0x0261: "g", 0x0269: "i", 0x0237: "j", 0x0280: "r", 0x1D0F: "o", 0x01C0: "l", 0x2170: "i",
    0x217C: "l", 0xFF4F: "o", 0x0142: "l",
    // Digits and symbols drawn like letters
    0x0030: "o", 0x0031: "l", 0x007C: "l",
]

/// Rewrites a name the way it reads: other alphabets' lookalikes become Latin letters, accents go, and letter pairs
/// that read as one letter ("rn" as "m", "vv" as "w") are merged. Two names with the same skeleton look the same.
func linkLensSkeleton(_ name: String) -> String {
    let stripped = name.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars.filter { scalar in
        !(0x0300 ... 0x036F).contains(scalar.value)
    }
    var result = ""
    for scalar in stripped {
        if let replacement = confusables[scalar.value] {
            result += replacement
        } else if scalar.value == 0x2D || scalar.value == 0x2E {
            continue
        } else {
            result.unicodeScalars.append(scalar)
        }
    }
    return result.replacingOccurrences(of: "rn", with: "m").replacingOccurrences(of: "vv", with: "w")
}

/// The name of the alphabet a letter belongs to, for those that matter in addresses.
func linkLensScriptName(_ scalar: Unicode.Scalar) -> String? {
    switch scalar.value {
    case 0x30 ... 0x39, 0x2D, 0x2E, 0x5F:
        return nil
    case 0x41 ... 0x5A, 0x61 ... 0x7A, 0xC0 ... 0x24F, 0x1E00 ... 0x1EFF:
        return "Latin"
    case 0x400 ... 0x52F:
        return "Cyrillic"
    case 0x370 ... 0x3FF:
        return "Greek"
    case 0x530 ... 0x58F:
        return "Armenian"
    case 0x590 ... 0x5FF:
        return "Hebrew"
    case 0x600 ... 0x6FF:
        return "Arabic"
    case 0x4E00 ... 0x9FFF, 0x3040 ... 0x30FF:
        return "CJK"
    default:
        return scalar.isASCII ? nil : "Other"
    }
}

/// Edit distance with transpositions (Damerau–Levenshtein, optimal string alignment).
func linkLensEditDistance(_ a: String, _ b: String) -> Int {
    let a = Array(a), b = Array(b)
    if a.isEmpty { return b.count }
    if b.isEmpty { return a.count }
    var d = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
    for i in 0 ... a.count { d[i][0] = i }
    for j in 0 ... b.count { d[0][j] = j }
    for i in 1 ... a.count {
        for j in 1 ... b.count {
            let cost = a[i - 1] == b[j - 1] ? 0 : 1
            d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
            if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                d[i][j] = min(d[i][j], d[i - 2][j - 2] + 1)
            }
        }
    }
    return d[a.count][b.count]
}

private let similarLetters: Set<String> = ["mn", "il", "ij", "lj", "oc", "oe", "ce", "uv", "vw", "gq", "bd", "pq", "hn", "nr", "ao", "ae"]

/// Whether `name` is `real` with one typing slip: a letter missing, doubled or added, two neighbours swapped, or one
/// letter replaced by one drawn much like it. A different letter that looks nothing alike (finance, binance) is a
/// different word, not a slip.
func linkLensIsTypo(_ name: String, of real: String) -> Bool {
    guard name != real, linkLensEditDistance(name, real) == 1 else {
        return false
    }
    let a = Array(name), b = Array(real)
    if a.count != b.count {
        return true
    }
    let differing = (0 ..< a.count).filter { a[$0] != b[$0] }
    if differing.count == 2 {
        return true
    }
    guard differing.count == 1 else {
        return false
    }
    let pair = [String(a[differing[0]]), String(b[differing[0]])].sorted().joined()
    return similarLetters.contains(pair)
}

/// The part of a host that names the site.
func linkLensRegistrableDomain(_ host: String) -> String {
    let labels = host.split(separator: ".").map(String.init)
    guard labels.count > 2 else {
        return host
    }
    let last = labels[labels.count - 1]
    let second = labels[labels.count - 2]
    if last.count == 2, secondLevelNames.contains(second) {
        return labels.suffix(3).joined(separator: ".")
    }
    return labels.suffix(2).joined(separator: ".")
}

private let hiddenScalars: Set<UInt32> = [0x200B, 0x200C, 0x200D, 0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2066, 0x2067, 0x2068, 0x2069, 0x00AD, 0xFEFF, 0x2060]

/// Reads the host out of an address by hand: Foundation's parsers reject or rewrite many of the addresses this is for.
private func linkLensSplit(_ url: String) -> (scheme: String?, authority: String)? {
    var rest = Substring(url.trimmingCharacters(in: .whitespacesAndNewlines))
    var scheme: String?
    if let range = rest.range(of: "://") {
        scheme = rest[..<range.lowerBound].lowercased()
        rest = rest[range.upperBound...]
    } else if let colon = rest.firstIndex(of: ":"), rest[..<colon].allSatisfy({ $0.isLetter }), !rest[rest.index(after: colon)...].hasPrefix("//"), rest[..<colon].count > 1, !(rest[rest.index(after: colon)...].first?.isNumber ?? false) {
        return (rest[..<colon].lowercased(), "")
    }
    let end = rest.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" || $0 == "\\" }) ?? rest.endIndex
    return (scheme, String(rest[..<end]))
}

private func linkLensHostFromAuthority(_ authority: String) -> String {
    var host = Substring(authority)
    if let at = host.lastIndex(of: "@") {
        host = host[host.index(after: at)...]
    }
    if host.hasPrefix("[") {
        return String(host)
    }
    if let colon = host.lastIndex(of: ":"), host[host.index(after: colon)...].allSatisfy({ $0.isNumber }) {
        host = host[..<colon]
    }
    var result = String(host).lowercased()
    while result.hasSuffix(".") {
        result.removeLast()
    }
    return result
}

/// Whether the site is one of the official addresses Link Lens compares against (telegram.org, t.me, google.com…).
public func linkLensIsOfficialSite(_ registrableDomain: String) -> Bool {
    let domain = registrableDomain.lowercased()
    return linkLensBrands.contains(where: { $0.domains.contains(domain) })
}

/// Sites the person reported from Link Lens, kept on the device: a reported site always gets the full warning.
public enum LinkLensMemory {
    private static let key = "LinkLens.reportedSites"

    public static var reportedSites: Set<String> {
        return Set(UserDefaults.standard.stringArray(forKey: self.key) ?? [])
    }

    public static func markReported(_ registrableDomain: String) {
        var sites = self.reportedSites
        sites.insert(registrableDomain.lowercased())
        UserDefaults.standard.set(Array(sites).sorted(), forKey: self.key)
    }
}

/// Looks at a link. Returns nil for links that are not web addresses Link Lens has anything to say about
/// (mailto:, tel:, tg: and Telegram's own internal links).
public func analyzeLink(_ url: String, textDiffers: Bool = false, reportedSites: Set<String>? = nil) -> LinkLensReport? {
    guard let report = linkLensAnalyze(url, textDiffers: textDiffers) else {
        return nil
    }
    let reported = reportedSites ?? LinkLensMemory.reportedSites
    guard !reported.isEmpty, reported.contains(report.registrableDomain.lowercased()) else {
        return report
    }
    return LinkLensReport(url: report.url, host: report.host, registrableDomain: report.registrableDomain, glyphs: report.glyphs, imitates: report.imitates, findings: report.findings + [.reportedBefore])
}

private func linkLensAnalyze(_ url: String, textDiffers: Bool) -> LinkLensReport? {
    guard let (scheme, authority) = linkLensSplit(url) else {
        return nil
    }
    var findings: [LinkLensReport.Finding] = []

    if url.unicodeScalars.contains(where: { hiddenScalars.contains($0.value) }) {
        findings.append(.hiddenCharacters)
    }

    if let scheme {
        switch scheme {
        case "http", "https":
            break
        case "javascript", "data", "vbscript", "file":
            return LinkLensReport(url: url, host: scheme + ":", registrableDomain: scheme + ":", glyphs: [], imitates: nil, findings: [.unusualScheme(scheme)])
        default:
            return nil
        }
    }
    if authority.isEmpty {
        return nil
    }

    let cleanedAuthority = String(String.UnicodeScalarView(authority.unicodeScalars.filter { !hiddenScalars.contains($0.value) }))
    var host = linkLensHostFromAuthority(cleanedAuthority)

    // A login part in front of the host, including the lookalike-slash form Telegram's own check knows.
    if let loginUrl = externalUrlWithLoginPart(url), let realHost = loginUrl.host?.lowercased() {
        host = realHost
        findings.append(.loginPart(realHost: realHost))
    } else if cleanedAuthority.contains("@") {
        findings.append(.loginPart(realHost: host))
    }

    // Readable form of punycoded labels.
    let displayHost = host.split(separator: ".", omittingEmptySubsequences: false).map { label -> String in
        let label = String(label)
        if label.hasPrefix("xn--"), let decoded = linkLensPunycodeDecode(String(label.dropFirst(4))) {
            return decoded
        }
        return label
    }.joined(separator: ".")

    if displayHost.isEmpty {
        return nil
    }

    let isIPv4 = displayHost.split(separator: ".").count == 4 && displayHost.split(separator: ".").allSatisfy { Int($0).map { (0 ... 255).contains($0) } ?? false }
    if isIPv4 || displayHost.hasPrefix("[") {
        findings.append(.ipAddress)
        if scheme == "http" {
            findings.append(.notEncrypted)
        }
        if textDiffers {
            findings.append(.textDiffers)
        }
        return LinkLensReport(url: url, host: displayHost, registrableDomain: displayHost, glyphs: displayHost.map { LinkLensReport.Glyph(character: String($0), note: nil, isRegistrable: true) }, imitates: nil, findings: findings)
    }

    let registrable = linkLensRegistrableDomain(displayHost)
    let registrableLabels = registrable.split(separator: ".").map(String.init)
    let siteLabel = registrableLabels.first ?? registrable
    let ending = registrableLabels.dropFirst().joined(separator: ".")

    // Telegram's own and other official addresses are fine as they are.
    let officialBrand = linkLensBrands.first(where: { $0.domains.contains(registrable) })

    var imitates: String?
    var notes: [Int: String] = [:]
    let registrableStart = displayHost.count - registrable.count

    // Letters from other alphabets.
    var scripts: [String] = []
    for scalar in displayHost.unicodeScalars {
        if let name = linkLensScriptName(scalar), !scripts.contains(name) {
            scripts.append(name)
        }
    }
    let nonLatin = scripts.filter { $0 != "Latin" }

    if officialBrand == nil {
        // Compare the site's name, and the whole registrable domain without dots, with each brand.
        let siteSkeleton = linkLensSkeleton(siteLabel)
        let wholeSkeleton = linkLensSkeleton(registrable)
        // The brand's own name with a country ending (google.de) is the brand, unless the brand never uses those.
        var isBrandName = false
        for brand in linkLensBrands {
            let brandSkeleton = linkLensSkeleton(brand.label)
            let brandDomainSkeletons = brand.domains.map { linkLensSkeleton($0) }
            if brandDomainSkeletons.contains(wholeSkeleton) || (siteSkeleton == brandSkeleton && siteLabel != brand.label) {
                findings.append(.impersonation(brand: brand.domains[0]))
                imitates = brand.domains[0]
                break
            }
            if siteLabel == brand.label {
                isBrandName = true
                if brand.strictEnding, !ending.isEmpty {
                    findings.append(.unofficialEnding(brand: brand.domains[0]))
                    imitates = brand.domains[0]
                }
                break
            }
            if brandSkeleton.count >= 6, linkLensIsTypo(siteSkeleton, of: brandSkeleton) {
                findings.append(.misspelling(brand: brand.domains[0], likely: brand.strictEnding))
                imitates = brand.domains[0]
                break
            }
        }

        if imitates == nil, !isBrandName {
            // A brand's address in front of another site, or its name inside another site's name.
            let subdomainPart = "." + String(displayHost.prefix(max(0, registrableStart)))
            for brand in linkLensBrands {
                if let matched = brand.domains.first(where: { subdomainPart.contains("." + $0 + ".") || subdomainPart.contains("." + $0.replacingOccurrences(of: ".", with: "-") + ".") }) {
                    findings.append(.brandInFront(brand: matched, realDomain: registrable))
                    imitates = matched
                    break
                }
            }
        }
        if imitates == nil, !isBrandName {
            let tokens = displayHost.split(whereSeparator: { $0 == "." || $0 == "-" || $0 == "_" }).map { linkLensSkeleton(String($0)) }
            for brand in linkLensBrands where brand.label.count >= 4 {
                if tokens.contains(linkLensSkeleton(brand.label)) || (siteLabel.count > brand.label.count + 2 && linkLensSkeleton(siteLabel).contains(linkLensSkeleton(brand.label)) && brand.label.count >= 6) {
                    findings.append(.brandInName(brand: brand.domains[0], realDomain: registrable))
                    imitates = brand.domains[0]
                    break
                }
            }
        }
    }

    if nonLatin.count > 0 {
        if scripts.contains("Latin") && nonLatin.count >= 1 {
            findings.append(.mixedAlphabets(names: scripts))
        } else if imitates == nil {
            findings.append(.foreignLetters(names: nonLatin))
        }
    }

    // Mark the letters that make the lookalike.
    let hostScalars = Array(displayHost)
    for (index, character) in hostScalars.enumerated() {
        guard let scalar = character.unicodeScalars.first else {
            continue
        }
        if let script = linkLensScriptName(scalar), script != "Latin" {
            if let looksLike = confusables[scalar.value] {
                notes[index] = "\(script) \(character), not Latin \(looksLike)"
            } else {
                notes[index] = "\(script) letter"
            }
        } else if character.unicodeScalars.count > 1 || (!scalar.isASCII && linkLensScriptName(scalar) == "Latin") {
            let base = String(String.UnicodeScalarView(String(character).decomposedStringWithCanonicalMapping.unicodeScalars.filter { !(0x0300 ... 0x036F).contains($0.value) }))
            if base != String(character) {
                notes[index] = "\(character) with an accent, not \(base)"
            } else if let looksLike = confusables[scalar.value] {
                notes[index] = "\(character), not \(looksLike)"
            }
        }
    }
    let spellsLikeBrand = findings.contains(where: {
        switch $0 {
        case .misspelling, .impersonation:
            return true
        default:
            return false
        }
    })
    if let imitates, spellsLikeBrand, notes.isEmpty, siteLabel != String(imitates.split(separator: ".").first ?? "") {
        // A misspelling or a digit/letter swap: mark where it differs from the real name.
        let realLabel = String(imitates.split(separator: ".").first ?? "")
        if let range = siteLabelDifference(siteLabel, realLabel) {
            for offset in range {
                let index = registrableStart + offset
                if index < hostScalars.count {
                    let character = hostScalars[index]
                    if character == "0" {
                        notes[index] = "The number 0, not the letter o"
                    } else if character == "1" {
                        notes[index] = "The number 1, not the letter l"
                    } else {
                        notes[index] = "Not in \(imitates)"
                    }
                }
            }
        }
    }

    if shorteners.contains(registrable) || shorteners.contains(displayHost) {
        findings.append(.shortener)
    }
    if let tld = registrableLabels.last, riskyEndings.contains(tld) {
        findings.append(.riskyEnding("." + tld))
    }
    if scheme == "http" {
        findings.append(.notEncrypted)
    }
    if textDiffers {
        findings.append(.textDiffers)
    }

    let glyphs = hostScalars.enumerated().map { index, character in
        LinkLensReport.Glyph(character: String(character), note: notes[index], isRegistrable: index >= registrableStart)
    }
    return LinkLensReport(url: url, host: displayHost, registrableDomain: registrable, glyphs: glyphs, imitates: imitates, findings: findings)
}

/// The positions in `label` that differ from `real`, after their common start and end.
private func siteLabelDifference(_ label: String, _ real: String) -> Range<Int>? {
    let a = Array(label), b = Array(real)
    var start = 0
    while start < a.count, start < b.count, a[start] == b[start] {
        start += 1
    }
    var endA = a.count, endB = b.count
    while endA > start, endB > start, a[endA - 1] == b[endB - 1] {
        endA -= 1
        endB -= 1
    }
    if endA > start {
        return start ..< endA
    }
    // A missing letter: mark the letter after the gap.
    if start < a.count {
        return start ..< start + 1
    }
    return a.isEmpty ? nil : (a.count - 1) ..< a.count
}

/// RFC 3492 punycode decoding of one label without its "xn--".
func linkLensPunycodeDecode(_ input: String) -> String? {
    let base = 36, tmin = 1, tmax = 26, skew = 38, damp = 700
    var n = 128, i = 0, bias = 72
    var output: [Unicode.Scalar] = []
    var rest = Substring(input)
    if let delimiter = input.lastIndex(of: "-") {
        for character in input[..<delimiter] {
            guard let scalar = character.unicodeScalars.first, scalar.isASCII else {
                return nil
            }
            output.append(scalar)
        }
        rest = input[input.index(after: delimiter)...]
    }
    func digit(_ c: Character) -> Int? {
        guard let v = c.asciiValue else { return nil }
        switch v {
        case 48 ... 57: return Int(v) - 22
        case 65 ... 90: return Int(v) - 65
        case 97 ... 122: return Int(v) - 97
        default: return nil
        }
    }
    func adapt(_ delta: Int, _ numPoints: Int, _ first: Bool) -> Int {
        var delta = first ? delta / damp : delta / 2
        delta += delta / numPoints
        var k = 0
        while delta > ((base - tmin) * tmax) / 2 {
            delta /= base - tmin
            k += base
        }
        return k + (base - tmin + 1) * delta / (delta + skew)
    }
    var iterator = rest.makeIterator()
    var pending = iterator.next()
    while pending != nil {
        let oldi = i
        var w = 1
        var k = base
        while true {
            guard let c = pending, let d = digit(c) else {
                return nil
            }
            pending = iterator.next()
            i += d * w
            let t = k <= bias ? tmin : (k >= bias + tmax ? tmax : k - bias)
            if d < t {
                break
            }
            w *= base - t
            k += base
            if i > 0x10FFFF * 4 {
                return nil
            }
        }
        bias = adapt(i - oldi, output.count + 1, oldi == 0)
        n += i / (output.count + 1)
        i %= output.count + 1
        guard let scalar = Unicode.Scalar(n) else {
            return nil
        }
        output.insert(scalar, at: i)
        i += 1
    }
    var result = ""
    result.unicodeScalars.append(contentsOf: output)
    return result
}
