import Foundation
import Testing

@testable import QuestOffscreenKit

@Suite("Reading a server's address")
struct ServerOriginTests {
    @Test(
        "Addresses are reduced to their origin",
        arguments: [
            ("https://questoffscreen.com", "https://questoffscreen.com"),
            ("https://questoffscreen.com/", "https://questoffscreen.com"),
            ("  HTTPS://QuestOffscreen.COM  ", "https://questoffscreen.com"),
            ("questoffscreen.com", "https://questoffscreen.com"),
            ("staging.questoffscreen.com", "https://staging.questoffscreen.com"),
            ("https://questoffscreen.com:443", "https://questoffscreen.com"),
            ("http://localhost:80/", "http://localhost"),
            ("http://localhost:3000", "http://localhost:3000"),
            ("http://192.168.1.20:3000", "http://192.168.1.20:3000"),
            ("http://[::1]:3000", "http://[::1]:3000"),
        ])
    func normalises(typed: String, origin: String) throws {
        #expect(try ServerOrigin(parsing: typed).url.absoluteString == origin)
    }

    @Test("Production, typed, is Production")
    func production() throws {
        #expect(try ServerOrigin(parsing: "https://play.questoffscreen.com/") == .production)
        #expect(try ServerOrigin(parsing: "https://questoffscreen.com") != .production)
        #expect(try ServerOrigin(parsing: "http://localhost:3000") == .thisMac)
    }

    @Test(
        "Anything but an origin is refused",
        arguments: [
            ("", ServerAddressRefusal.notAnAddress),
            ("   ", .notAnAddress),
            ("https://", .notAnAddress),
            ("not an address", .notAnAddress),
            ("https://evil%2equestoffscreen.com", .notAnAddress),
            ("https://.questoffscreen.com", .notAnAddress),
            ("https://questoffscreen..com", .notAnAddress),
            ("https://-x.questoffscreen.com", .notAnAddress),
            ("https://questoffscreen.com:99999", .notAnAddress),
            ("ftp://questoffscreen.com", .notAWebAddress),
            ("javascript://questoffscreen.com", .notAWebAddress),
            ("https://user@questoffscreen.com", .hasUserInfo),
            ("https://user:secret@questoffscreen.com", .hasUserInfo),
            ("https://questoffscreen.com@evil.example", .hasUserInfo),
            ("https://questoffscreen.com/api/v1", .notJustTheServer),
            ("https://questoffscreen.com?x=1", .notJustTheServer),
            ("https://questoffscreen.com/#top", .notJustTheServer),
        ])
    func refuses(typed: String, refusal: ServerAddressRefusal) {
        #expect(throws: refusal) { try ServerOrigin(parsing: typed) }
    }

    @Test(
        "It's named by its host, and its port if it has one",
        arguments: [
            ("https://questoffscreen.com", "questoffscreen.com"),
            ("https://staging.questoffscreen.com/", "staging.questoffscreen.com"),
            ("http://localhost:3000", "localhost:3000"),
        ])
    func displayName(typed: String, name: String) throws {
        #expect(try ServerOrigin(parsing: typed).displayName == name)
    }

    @Test("Production's privacy policy and support page are on its website, play.questoffscreen.com")
    func productionPolicies() {
        #expect(ServerOrigin.production.url.absoluteString == "https://play.questoffscreen.com")
        #expect(ServerOrigin.production.displayName == "play.questoffscreen.com")
        #expect(
            ServerOrigin.production.support.absoluteString
                == "https://play.questoffscreen.com/policies/support.html")
        #expect(
            ServerOrigin.production.privacyPolicy.absoluteString
                == "https://play.questoffscreen.com/policies/privacy.html")
    }

    @Test("Another server's privacy policy and support page are on its own website")
    func otherPolicies() throws {
        let staging = try ServerOrigin(parsing: "https://staging.questoffscreen.com")
        #expect(
            staging.support.absoluteString
                == "https://staging.questoffscreen.com/policies/support.html")
        #expect(
            try ServerOrigin(parsing: "http://localhost:3000").privacyPolicy.absoluteString
                == "http://localhost:3000/policies/privacy.html")
    }
}

@Suite("Which servers a build may use")
struct ServerAddressPolicyTests {
    @Test(
        "Release builds allow Quest Offscreen's own servers over HTTPS",
        arguments: [
            "https://questoffscreen.com",
            "questoffscreen.com",
            "https://play.questoffscreen.com",
            "https://staging.questoffscreen.com",
            "https://a.b.questoffscreen.com",
            "https://QUESTOFFSCREEN.COM:443/",
        ])
    func releaseAllows(typed: String) throws {
        let server = try ServerAddressPolicy.questOffscreenDomain.check(typed)
        #expect(server.url.scheme == "https")
    }

    @Test(
        "Release builds refuse anything else",
        arguments: [
            ("http://questoffscreen.com", ServerAddressRefusal.notSecure),
            ("http://staging.questoffscreen.com", .notSecure),
            ("https://questoffscreen.com:8443", .hasPort),
            ("https://staging.questoffscreen.com:3000", .hasPort),
            ("https://questoffscreen.com.evil.example", .notQuestOffscreenServer),
            ("https://evilquestoffscreen.com", .notQuestOffscreenServer),
            ("https://questoffscreen.co", .notQuestOffscreenServer),
            ("https://questoffscreen.com.", .notAnAddress),
            ("https://example.com", .notQuestOffscreenServer),
            ("https://localhost", .notQuestOffscreenServer),
            ("http://localhost:3000", .notSecure),
            ("https://203.0.113.7", .notQuestOffscreenServer),
            ("https://[2001:db8::1]", .notQuestOffscreenServer),
            ("https://user@questoffscreen.com", .hasUserInfo),
            ("https://questoffscreen.com?next=evil.example", .notJustTheServer),
            ("https://questoffscreen.com#evil.example", .notJustTheServer),
        ])
    func releaseRefuses(typed: String, refusal: ServerAddressRefusal) {
        #expect(throws: refusal) { try ServerAddressPolicy.questOffscreenDomain.check(typed) }
    }

    @Test(
        "Debug builds allow any http or https server",
        arguments: [
            "http://localhost:3000",
            "http://192.168.1.20:3000",
            "https://example.com",
            "http://questoffscreen.com",
            "https://questoffscreen.com:8443",
            "http://[::1]:3000",
        ])
    func debugAllows(typed: String) throws {
        _ = try ServerAddressPolicy.anyAddress.check(typed)
    }

    @Test(
        "Debug builds still refuse what isn't a server's address",
        arguments: [
            ("ftp://example.com", ServerAddressRefusal.notAWebAddress),
            ("http://user:pw@localhost:3000", .hasUserInfo),
            ("http://localhost:3000/api", .notJustTheServer),
            ("", .notAnAddress),
        ])
    func debugRefuses(typed: String, refusal: ServerAddressRefusal) {
        #expect(throws: refusal) { try ServerAddressPolicy.anyAddress.check(typed) }
    }

    @Test("Both builds allow Production")
    func production() throws {
        try ServerAddressPolicy.questOffscreenDomain.admit(.production)
        try ServerAddressPolicy.anyAddress.admit(.production)
        #expect(throws: ServerAddressRefusal.notSecure) {
            try ServerAddressPolicy.questOffscreenDomain.admit(.thisMac)
        }
    }
}
