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

		BatchUpdate.shared.perform {
			mirrorFeeds(normalizedItems, in: self)
			mirrorFolders(normalizedItems.filter { $0.feedSpecifier == nil })
		}
	}
}

private extension Account {

	/// Make the folders match the folder items. Items with the same title share one folder.
	func mirrorFolders(_ folderItems: [OPMLItem]) {
		let itemsByTitle = Dictionary(grouping: folderItems) { $0.titleFromAttributes ?? "" }

		for folder in folders ?? [] where itemsByTitle[folder.nameForDisplay] == nil {
			removeFolderFromTree(folder)
		}
		for (title, items) in itemsByTitle {
			if let folder = ensureFolder(with: title) {
				mirrorFeeds(items.flatMap { $0.children ?? [] }, in: folder)
			}
		}
	}

	/// Make the container’s top-level feeds match the feed items. Ignores folder items.
	func mirrorFeeds(_ items: [OPMLItem], in container: Container) {
		let feedSpecifiers = items.compactMap { $0.feedSpecifier }
		let mirroredFeedIDs = Set(feedSpecifiers.map { $0.feedURL })
		let currentFeedIDs = container.topLevelFeeds.feedIDs()

		for feed in container.topLevelFeeds where !mirroredFeedIDs.contains(feed.feedID) {
			container.removeFeedFromTreeAtTopLevel(feed)
		}
		for feedSpecifier in feedSpecifiers where !currentFeedIDs.contains(feedSpecifier.feedURL) {
			// Reuse a feed that’s also elsewhere in the account: a second Feed would take over its settings.
			let feed = existingFeed(withFeedID: feedSpecifier.feedURL) ?? newFeed(with: feedSpecifier, isManualImport: true)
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
