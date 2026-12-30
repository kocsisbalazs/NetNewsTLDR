//
//  NetNewsWireMirror.swift
//  Account
//
//  Follows the iCloud subscriptions of the official NetNewsWire app on the same Mac.
//  See Technotes/FollowingNetNewsWireSubscriptions.md.
//

#if os(macOS)

import Foundation
import RSCore
import RSParser

// MARK: - Following

extension AccountManager {

	private static let netNewsWireMirrorAccountIDKey = "netNewsWireMirrorAccountID"

	/// True if an account follows the official app’s iCloud subscriptions. Deleting that account stops it.
	public var isFollowingNetNewsWire: Bool {
		netNewsWireMirrorAccount != nil
	}

	private var netNewsWireMirrorAccount: Account? {
		guard let accountID = UserDefaults.standard.string(forKey: Self.netNewsWireMirrorAccountIDKey) else {
			return nil
		}
		return existingAccount(accountID: accountID)
	}

	/// Add an account that follows the official app’s iCloud subscriptions, and refresh it.
	///
	/// Throws, without adding an account, if the subscriptions can’t be read.
	public func followNetNewsWire() async throws {
		let items = try await NetNewsWireSubscriptions.read()
		guard !isFollowingNetNewsWire else {
			return
		}

		let account = createAccount(type: .onMyMac)
		account.name = NSLocalizedString("NetNewsWire iCloud", comment: "Name of the account that follows NetNewsWire’s iCloud subscriptions")
		UserDefaults.standard.set(account.accountID, forKey: Self.netNewsWireMirrorAccountIDKey)
		account.mirrorOPMLItems(items)
		try await account.refreshAll()
	}

	/// Bring the following account, if there is one, up to date with the official app’s subscriptions.
	func updateNetNewsWireMirror() async {
		guard let account = netNewsWireMirrorAccount, account.isActive else {
			return
		}
		do {
			account.mirrorOPMLItems(try await NetNewsWireSubscriptions.read())
		} catch {
			account.postSyncError(error, operation: "Following NetNewsWire iCloud")
		}
	}
}

/// The OPML file where the official NetNewsWire app keeps its iCloud account’s subscriptions.
private enum NetNewsWireSubscriptions {

	private static let filePath = "Library/Containers/com.ranchero.NetNewsWire-Evergreen/Data/Library/Application Support/NetNewsWire/Accounts/2_iCloud/Subscriptions.opml"

	/// The feeds and folders in the file.
	@MainActor static func read() async throws -> [OPMLItem] {
		let fileURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(filePath)
		let parserData = ParserData(url: fileURL.absoluteString, data: try await contents(of: fileURL))
		return try OPMLParser.parseOPML(with: parserData).children ?? []
	}

	/// Read off the main thread: macOS blocks the read while it asks the user for permission.
	@concurrent private static func contents(of fileURL: URL) async throws -> Data {
		try Data(contentsOf: fileURL)
	}
}

// MARK: - Mirroring

extension Account {

	/// Make this account’s feeds and folders match the OPML items, adding and removing only what differs.
	///
	/// Does nothing if there are no feeds in the items, so that a reset source can’t empty this account.
	func mirrorOPMLItems(_ items: [OPMLItem]) {
		let normalizedItems = OPMLNormalizer.normalize(items)
		guard normalizedItems.contains(where: { $0.containsFeed }) else {
			return
		}

		// A feed that moves leaves its old container before it reaches the new one. Remember it, so it can be reused.
		let previousFeeds = idToFeedDictionary

		BatchUpdate.shared.perform {
			mirrorFeeds(normalizedItems, in: self, reusing: previousFeeds)
			mirrorFolders(normalizedItems.filter { $0.feedSpecifier == nil }, reusing: previousFeeds)
		}
	}
}

private extension Account {

	/// Make the folders match the folder items. Items with the same title share one folder.
	func mirrorFolders(_ folderItems: [OPMLItem], reusing previousFeeds: [String: Feed]) {
		let itemsByTitle = Dictionary(grouping: folderItems) { $0.titleFromAttributes ?? "" }

		for folder in folders ?? [] where itemsByTitle[folder.nameForDisplay] == nil {
			removeFolderFromTree(folder)
		}
		for (title, items) in itemsByTitle {
			if let folder = ensureFolder(with: title) {
				mirrorFeeds(items.flatMap { $0.children ?? [] }, in: folder, reusing: previousFeeds)
			}
		}
	}

	/// Make the container’s top-level feeds match the feed items. Ignores folder items.
	func mirrorFeeds(_ items: [OPMLItem], in container: Container, reusing previousFeeds: [String: Feed]) {
		let feedSpecifiers = items.compactMap { $0.feedSpecifier }
		let mirroredFeedIDs = Set(feedSpecifiers.map { $0.feedURL })
		let currentFeedIDs = container.topLevelFeeds.feedIDs()

		for feed in container.topLevelFeeds where !mirroredFeedIDs.contains(feed.feedID) {
			container.removeFeedFromTreeAtTopLevel(feed)
		}
		for feedSpecifier in feedSpecifiers where !currentFeedIDs.contains(feedSpecifier.feedURL) {
			// Reuse a feed the account already has: a second Feed would take over its settings.
			let feedID = feedSpecifier.feedURL
			let feed = previousFeeds[feedID] ?? existingFeed(withFeedID: feedID) ?? newFeed(with: feedSpecifier, isManualImport: true)
			container.addFeedToTreeAtTopLevel(feed)
		}
	}
}

private extension OPMLItem {

	/// True if this item is a feed, or is a folder with a feed in it.
	var containsFeed: Bool {
		feedSpecifier != nil || (children ?? []).contains { $0.containsFeed }
	}
}

#endif
