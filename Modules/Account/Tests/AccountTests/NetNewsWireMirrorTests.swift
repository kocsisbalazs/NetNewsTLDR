//
//  NetNewsWireMirrorTests.swift
//  AccountTests
//

#if os(macOS)

import Foundation
import Testing
import RSParser
@testable import Account

/// Tests that a mirroring account ends up with exactly the feeds and folders in the OPML it follows.
@MainActor struct NetNewsWireMirrorTests {

	private let accountManager = TestAccountManager()

	private static let feedA = #"<outline text="A" title="A" type="rss" xmlUrl="https://example.com/a.xml"/>"#
	private static let feedB = #"<outline text="B" title="B" type="rss" xmlUrl="https://example.com/b.xml"/>"#
	private static let urlA = "https://example.com/a.xml"
	private static let urlB = "https://example.com/b.xml"

	@Test func copiesFeedsAndFolders() throws {
		try withMirror { account in
			account.mirrorOPMLItems(try opmlItems(Self.feedA + folder("News", Self.feedB)))

			#expect(account.topLevelFeeds.feedIDs() == [Self.urlA])
			#expect(account.existingFolder(with: "News")?.topLevelFeeds.feedIDs() == [Self.urlB])
			#expect(account.existingFeed(withFeedID: Self.urlA)?.nameForDisplay == "A")
		}
	}

	@Test func removesWhatIsNoLongerInTheSource() throws {
		try withMirror { account in
			account.mirrorOPMLItems(try opmlItems(Self.feedA + folder("News", Self.feedB)))
			account.mirrorOPMLItems(try opmlItems(Self.feedA))

			#expect(account.flattenedFeeds().feedIDs() == [Self.urlA])
			#expect(account.folders?.isEmpty == true)
		}
	}

	@Test func movesAFeedIntoAFolder() throws {
		try withMirror { account in
			account.mirrorOPMLItems(try opmlItems(Self.feedA + Self.feedB))
			account.mirrorOPMLItems(try opmlItems(Self.feedA + folder("News", Self.feedB)))

			#expect(account.topLevelFeeds.feedIDs() == [Self.urlA])
			#expect(account.existingFolder(with: "News")?.topLevelFeeds.feedIDs() == [Self.urlB])
		}
	}

	@Test func movingAFeedKeepsTheSameFeedObject() throws {
		try withMirror { account in
			account.mirrorOPMLItems(try opmlItems(Self.feedB))
			let feed = try #require(account.topLevelFeeds.first)

			account.mirrorOPMLItems(try opmlItems(folder("News", Self.feedB)))
			#expect(account.existingFolder(with: "News")?.topLevelFeeds.first === feed)

			account.mirrorOPMLItems(try opmlItems(folder("Renamed", Self.feedB)))
			#expect(account.existingFolder(with: "Renamed")?.topLevelFeeds.first === feed)
		}
	}

	@Test func repeatingKeepsTheSameFeedObjects() throws {
		try withMirror { account in
			let subscriptions = Self.feedA + folder("News", Self.feedA + Self.feedB)
			account.mirrorOPMLItems(try opmlItems(subscriptions))
			let feed = try #require(account.topLevelFeeds.first)
			account.mirrorOPMLItems(try opmlItems(subscriptions))

			#expect(account.topLevelFeeds.first === feed)
			#expect(feed.settings.feed === feed, "Settings should still belong to the feed in the sidebar.")
		}
	}

	@Test func foldersWithTheSameTitleAreMerged() throws {
		try withMirror { account in
			account.mirrorOPMLItems(try opmlItems(folder("News", Self.feedA) + folder("News", Self.feedB)))

			#expect(account.folders?.count == 1)
			#expect(account.existingFolder(with: "News")?.topLevelFeeds.feedIDs() == [Self.urlA, Self.urlB])
		}
	}

	@Test func sourceWithoutFeedsLeavesTheAccountAlone() throws {
		try withMirror { account in
			account.mirrorOPMLItems(try opmlItems(Self.feedA))
			account.mirrorOPMLItems(try opmlItems(folder("News", "")))

			#expect(account.flattenedFeeds().feedIDs() == [Self.urlA])
			#expect(account.folders?.isEmpty == true)
		}
	}

	// MARK: - Helpers

	/// Run the test with a temporary On My Mac account.
	private func withMirror(_ test: (Account) throws -> Void) throws {
		let account = accountManager.createAccount(type: .onMyMac)
		defer {
			accountManager.deleteAccount(account)
		}
		try test(account)
	}

	private func folder(_ title: String, _ feeds: String) -> String {
		#"<outline text="\#(title)" title="\#(title)">\#(feeds)</outline>"#
	}

	private func opmlItems(_ outlines: String) throws -> [OPMLItem] {
		let opml = #"<?xml version="1.0" encoding="UTF-8"?><opml version="1.1"><body>\#(outlines)</body></opml>"#
		let parserData = ParserData(url: "https://example.com/subscriptions.opml", data: Data(opml.utf8))
		let document = try OPMLParser.parseOPML(with: parserData)
		return try #require(document.children)
	}
}

#endif
