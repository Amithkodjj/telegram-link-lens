import Foundation
import XCTest
@testable import LinkLens

final class LinkLensTests: XCTestCase {
    private func verdict(_ url: String, textDiffers: Bool = false) -> LinkLensReport.Verdict? {
        return analyzeLink(url, textDiffers: textDiffers)?.verdict
    }

    // Addresses made to look like a well-known site.
    func testLookalikesAreDangerous() {
        let cases: [(String, String)] = [
            ("https://telegr\u{0430}m.org/login", "telegram.org"),      // Cyrillic а
            ("https://xn--telegrm-7fg.org", "telegram.org"),            // the same, punycoded
            ("https://telegrarn.org", "telegram.org"),                  // rn reads as m
            ("https://te1egram.org", "telegram.org"),                   // digit one for l
            ("https://telegarm.org", "telegram.org"),                   // swapped letters
            ("https://telegam.org", "telegram.org"),                    // a missing letter
            ("https://tellegram.org", "telegram.org"),                  // a doubled letter
            ("https://fragrnent.com", "fragment.com"),
            ("https://b\u{0456}nance.com", "binance.com"),              // Cyrillic і
            ("https://telegram.org.verify-login.ru/auth", "telegram.org"),
            ("https://t.me.premium-gift.top", "t.me"),
        ]
        for (url, brand) in cases {
            let report = analyzeLink(url)
            XCTAssertEqual(report?.verdict, .danger, url)
            XCTAssertEqual(report?.imitates, brand, url)
        }
    }

    func testFamousNameInsideAnotherSiteIsCaution() {
        let report = analyzeLink("https://telegram-premium.app/claim")
        XCTAssertEqual(report?.verdict, .caution)
        XCTAssertEqual(report?.registrableDomain, "telegram-premium.app")
        XCTAssertEqual(report?.imitates, "telegram.org")
        XCTAssertEqual(verdict("https://wallet-telegram.com"), .caution)
        XCTAssertEqual(verdict("https://telegram.cc"), .caution)
    }

    func testHiddenTricksAreDangerous() {
        XCTAssertEqual(verdict("https://telegram.org@evil.com/x"), .danger)
        XCTAssertEqual(analyzeLink("https://telegram.org\u{2215}login\u{2215}@evil.com")?.findings.first, .loginPart(realHost: "evil.com"))
        XCTAssertEqual(verdict("https://example.com/\u{202E}gpj.exe"), .danger)
        XCTAssertEqual(verdict("javascript:alert(1)"), .danger)
    }

    func testOtherWarnings() {
        XCTAssertEqual(analyzeLink("https://bit.ly/3abc")?.findings, [.shortener])
        XCTAssertEqual(verdict("http://192.168.0.1/admin"), .caution)
        XCTAssertEqual(analyzeLink("https://free-gifts.xyz")?.findings, [.riskyEnding(".xyz")])
    }

    // Everyday links stay quiet: no sheet in front of them.
    func testEverydayLinksAreClear() {
        let urls = [
            "https://telegram.org/blog",
            "https://web.telegram.org/k/",
            "https://t.me/durov",
            "https://telegra.ph/Some-Article-01-01",
            "https://google.com/search?q=apple",
            "https://www.google.de/maps",
            "https://lh3.googleusercontent.com/a/b",
            "https://www.youtube.com/watch?v=x",
            "https://github.com/TelegramMessenger/Telegram-iOS",
            "https://en.wikipedia.org/wiki/Phishing",
            "https://www.bbc.co.uk/news",
            "https://www.telegraph.co.uk/news/",
            "https://apply.com",
            "https://finance.yahoo.com",
            "https://www.apple.com/iphone/",
            "https://example.com",
            "https://revolut.com",
            "https://store.steampowered.com/app/1",
            "example.com/page",
        ]
        for url in urls {
            XCTAssertEqual(verdict(url), .clear, url)
        }
    }

    func testNonWebLinksAreIgnored() {
        XCTAssertNil(analyzeLink("mailto:someone@example.com"))
        XCTAssertNil(analyzeLink("tel:+1234567"))
        XCTAssertNil(analyzeLink("tg://resolve?domain=durov"))
    }

    func testPlainHttpAndDifferentTextAloneDoNotWarn() {
        XCTAssertEqual(verdict("http://example.com"), .clear)
        XCTAssertEqual(verdict("https://example.com", textDiffers: true), .clear)
        XCTAssertEqual(analyzeLink("https://example.com", textDiffers: true)?.findings, [.textDiffers])
    }

    func testLookalikeLettersAreMarked() {
        let report = analyzeLink("https://telegr\u{0430}m.org")
        let marked = report?.glyphs.filter { $0.note != nil }
        XCTAssertEqual(marked?.count, 1)
        XCTAssertEqual(marked?.first?.character, "\u{0430}")
        XCTAssertEqual(marked?.first?.note, "Cyrillic \u{0430}, not Latin a")

        let digit = analyzeLink("https://te1egram.org")?.glyphs.filter { $0.note != nil }
        XCTAssertEqual(digit?.first?.character, "1")
    }

    func testOnlyMisspellingsMarkLetters() {
        // A famous address in front of another site: no letter is "wrong", the site is.
        let report = analyzeLink("https://telegram.org.verify-login.ru/auth")
        XCTAssertEqual(report?.glyphs.filter { $0.note != nil }.count, 0)
        XCTAssertEqual(report?.registrableDomain, "verify-login.ru")
    }

    func testReportedSitesAlwaysWarn() {
        let report = analyzeLink("https://www.example.com/page", reportedSites: ["example.com"])
        XCTAssertEqual(report?.verdict, .danger)
        XCTAssertEqual(report?.findings.last, .reportedBefore)
        XCTAssertEqual(analyzeLink("https://example.org", reportedSites: ["example.com"])?.verdict, .clear)
    }

    func testPunycode() {
        XCTAssertEqual(linkLensPunycodeDecode("mnchen-3ya"), "münchen")
        XCTAssertEqual(analyzeLink("https://xn--mnchen-3ya.de")?.host, "münchen.de")
    }

    func testSkeleton() {
        XCTAssertEqual(linkLensSkeleton("telegr\u{0430}m"), "telegram")
        XCTAssertEqual(linkLensSkeleton("telegrarn"), "telegram")
        XCTAssertEqual(linkLensSkeleton("tél\u{00E9}gram"), "telegram")
        XCTAssertTrue(linkLensIsTypo("telegarm", of: "telegram"))
        XCTAssertFalse(linkLensIsTypo("finance", of: "binance"))
    }
}
