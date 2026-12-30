# Following NetNewsWire’s iCloud Subscriptions

This app can follow the iCloud subscriptions of the official NetNewsWire app on the same Mac.

## The problem

Subscriptions synced by the official app live in the CloudKit container `iCloud.com.ranchero.NetNewsWire`. Apple grants access to a container only to apps signed by the team that owns it. This fork is signed by a different team, so no code or setting in it can open that container.

What we actually need is not the container but the list of feeds in it. The official Mac app keeps that list, up to date, in a plain OPML file:

`~/Library/Containers/com.ranchero.NetNewsWire-Evergreen/Data/Library/Application Support/NetNewsWire/Accounts/2_iCloud/Subscriptions.opml`

So: iCloud → official NetNewsWire → OPML file → this app.

## The solution

File > Follow NetNewsWire iCloud creates a dedicated On My Mac account named “NetNewsWire iCloud.” Before every refresh, the account is made to match the file: new feeds and folders are added, and missing ones are removed. Nothing is ever written back.

The account is dedicated so that removing feeds can never touch feeds that belong to another account. To stop following, delete the account.

Only differences are applied. Re-importing the whole file would replace every `Feed` object, and `FeedSettings` points at just one `Feed` per feed ID.

If the file can’t be read, or contains no feeds, the account is left alone. An empty file more likely means that iCloud was reset than that every feed was unsubscribed.

The code is in `Modules/Account/Sources/Account/NetNewsWireMirror.swift`.

## Limits

* The official app has to run for changes made on other devices to reach the file.
* macOS may ask for permission to access data from other apps. If it’s refused, following stops, and an entry appears in the Error Log.
* The app must not be sandboxed, which is the case with the `-dev` entitlements that `setup.sh` configures.
* Subscriptions only: read and starred statuses are not copied.
* A feed renamed in the official app after it was first copied keeps its old name here.
* Mac only. On iOS, apps can’t read each other’s files — export OPML from the official app and import it instead.
