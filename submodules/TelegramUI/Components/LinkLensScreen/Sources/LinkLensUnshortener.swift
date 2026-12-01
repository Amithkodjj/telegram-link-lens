import Foundation
import LinkLens

/// Finds where a short link leads without opening it: asks the shortener for its redirect (a HEAD request, redirects
/// not followed, no cookies) and stops at the first address that is not another shortener. Only runs when the person
/// taps "Show where it goes".
final class LinkLensUnshortener: NSObject, URLSessionTaskDelegate {
    private var session: URLSession?
    private var completion: ((String?) -> Void)?
    private let maxHops = 5

    func resolve(_ url: String, completion: @escaping (String?) -> Void) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.timeoutIntervalForRequest = 8.0
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
        self.completion = completion

        let start = url.contains("://") ? url : "https://" + url
        guard let startUrl = URL(string: start) else {
            self.finish(nil)
            return
        }
        self.step(startUrl, hop: 0, method: "HEAD")
    }

    func cancel() {
        self.completion = nil
        self.session?.invalidateAndCancel()
        self.session = nil
    }

    private func step(_ url: URL, hop: Int, method: String) {
        guard let session = self.session else {
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        session.dataTask(with: request) { [weak self] _, response, _ in
            guard let self else {
                return
            }
            guard let response = response as? HTTPURLResponse else {
                self.finish(hop > 0 ? url.absoluteString : nil)
                return
            }
            if (300 ..< 400).contains(response.statusCode), let location = response.value(forHTTPHeaderField: "Location"), let next = URL(string: location, relativeTo: url)?.absoluteURL {
                let isShortener = analyzeLink(next.absoluteString, reportedSites: [])?.findings.contains(.shortener) ?? false
                if isShortener && hop + 1 < self.maxHops {
                    self.step(next, hop: hop + 1, method: "HEAD")
                } else {
                    self.finish(next.absoluteString)
                }
            } else if method == "HEAD" && (response.statusCode == 405 || response.statusCode == 403) {
                // Some shorteners only answer GET.
                self.step(url, hop: hop, method: "GET")
            } else {
                self.finish(hop > 0 ? url.absoluteString : nil)
            }
        }.resume()
    }

    private func finish(_ result: String?) {
        let completion = self.completion
        self.completion = nil
        self.session?.finishTasksAndInvalidate()
        self.session = nil
        completion?(result)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        // Never follow: the redirect's address is all that is wanted.
        completionHandler(nil)
    }
}
