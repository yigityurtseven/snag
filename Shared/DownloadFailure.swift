import Foundation

/// Turns the technical message a failed download leaves behind (from yt-dlp,
/// gallery-dl or URLSession) into something a person can act on.
///
/// Items store the raw message, so it can still be shown as details and
/// older failures get the friendly text too.
nonisolated struct DownloadFailure: Sendable {
    enum Kind: Sendable {
        case engineMissing
        case offline
        case loginRequired
        case rateLimited
        case blocked
        case unavailable
        case noMedia
        case unsupported
        case outOfSpace
        case unknown
    }

    let kind: Kind
    /// The original message, for "Details".
    let detail: String

    init(_ detail: String) {
        self.detail = detail
        self.kind = Self.classify(detail.lowercased())
    }

    /// Whether logging in to the post's site could fix it.
    var suggestsLogin: Bool {
        kind == .loginRequired || kind == .blocked
    }

    /// A word or two for the library grid.
    var shortLabel: String {
        switch kind {
        case .loginRequired: "Login needed"
        case .offline: "Offline"
        case .rateLimited: "Try later"
        case .unavailable: "Unavailable"
        case .noMedia: "Nothing found"
        default: "Failed"
        }
    }

    func title(site: Site) -> String {
        switch kind {
        case .engineMissing: "Download engine not set up"
        case .offline: "You're offline"
        case .loginRequired: "Log in to download this post"
        case .rateLimited: "\(site.displayName) is slowing Snag down"
        case .blocked: "\(site.displayName) blocked this download"
        case .unavailable: "This post isn't available"
        case .noMedia: "No photos or videos found"
        case .unsupported: "This link isn't supported"
        case .outOfSpace: "Not enough storage"
        case .unknown: "Couldn't download this post"
        }
    }

    /// `loggedIn` is nil where it isn't known (e.g. in a notification).
    func message(site: Site, loggedIn: Bool? = nil) -> String {
        let name = site.displayName
        switch kind {
        case .engineMissing:
            return "Snag's download engine isn't installed yet. Install it from the banner in your library, then try again."
        case .offline:
            return "Check your internet connection and try again."
        case .loginRequired:
            if loggedIn == true {
                return "\(name) only shows this post to logged-in users, and your login may have expired. Log in again, then try again."
            }
            return "\(name) only shows this post to logged-in users, for example because it's age-restricted. Log in to \(name) in Snag, then try again."
        case .rateLimited:
            return "\(name) is temporarily blocking downloads after too many in a row. Wait a few minutes, then try again."
        case .blocked:
            if loggedIn == false {
                return "\(name) refused to send the file. Logging in to \(name) in Snag often fixes this."
            }
            return "\(name) refused to send the file. Try again in a moment; if it keeps happening, log in to \(name) again."
        case .unavailable:
            return "It may have been deleted, made private, or not be available in your region."
        case .noMedia:
            return "Snag couldn't find a photo or video in this post. Make sure the link points to a post, not a profile."
        case .unsupported:
            return "Snag downloads single posts from Instagram, TikTok and X. Make sure the link opens a post, not a profile or a search."
        case .outOfSpace:
            return "Your device is out of space. Free some up, then try again."
        case .unknown:
            return "Something went wrong while downloading. Try again in a bit."
        }
    }

    // MARK: Classifying

    /// Checked in order: the bridge joins every extractor's error into one
    /// message, so the most telling cause has to win (e.g. a login wall over
    /// the embed player's generic "private, deleted or can't be embedded").
    private static func classify(_ text: String) -> Kind {
        func has(_ needles: String...) -> Bool { needles.contains { text.contains($0) } }

        if has("download engine not installed", "python failed to start", "is not installed (") {
            return .engineMissing
        }
        if has("network error -1009", "network error -1020", "network error -1001", "network error -1004",
               "network error -1005", "network error -1003", "network error -1018",
               "temporary failure in name resolution", "nodename nor servname", "network is unreachable",
               "timed out", "connection reset", "connection refused", "no route to host") {
            return .offline
        }
        if has("requiring login", "login required", "log in", "logged in", "logged-in", "login to", "sign in",
               "authenticat", "--cookies", "age-restricted", "age restricted", "confirm your age",
               "inappropriate for some users", "nsfw") {
            return .loginRequired
        }
        if has("http error 429", "http 429", "too many requests", "rate limit", "rate-limit",
               "unable to download webpage: http error 403", "unable to download json metadata: http error 403") {
            return .rateLimited
        }
        if has("server returned http 403", "server returned http 401", "http error 403", "http error 401") {
            return .blocked
        }
        if has("http error 404", "server returned http 404", "server returned http 410", "not available",
               "unavailable", "deleted", "removed", "does not exist", "no longer", "private", "status code 10") {
            return .unavailable
        }
        if has("no space", "out of space", "file error 640") {
            return .outOfSpace
        }
        if has("unsupported url", "no suitable extractor") {
            return .unsupported
        }
        if has("no media found", "no video formats", "requested format is not available") {
            return .noMedia
        }
        return .unknown
    }
}

nonisolated extension DownloadFailure {
    /// A stable, English description of a system error to store as the raw
    /// message: localized descriptions follow the device language, so they
    /// can't be classified, but the domain and code can.
    static func describe(_ error: any Error) -> String {
        let error = error as NSError
        switch error.domain {
        case NSURLErrorDomain: return "Network error \(error.code): \(error.localizedDescription)"
        case NSCocoaErrorDomain: return "File error \(error.code): \(error.localizedDescription)"
        default: return error.localizedDescription
        }
    }
}
