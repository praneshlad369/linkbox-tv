# LinkBox TV

An Android TV / Google TV app that plays **M3U channel lists and single video links**. It is made for the TV remote, and needs no account.

![Home page with all links together](docs/home.png)

## Features

- The home page shows the channels of **all your links together**. A new link joins them by itself.
- A stream that is in two lists is shown once
- Add a link by scanning a QR code with your phone, or type it with the remote
- Every link you add is remembered. Open one by itself, or remove it.
- Groups, search, and favourites (hold OK on a channel)
- Up / Down changes channel while watching. Films and clips pause with OK and skip with Left / Right.
- A channel that does not work is skipped, up to 5 in a row
- Logos are kept on the TV, so they show at once the next time
- Saved lists open when a link cannot be reached

![Links page](docs/links.png)

## Links it starts with

| Name | From |
|---|---|
| India | [iptv-org](https://github.com/iptv-org/iptv) |
| Hindi | [iptv-org](https://github.com/iptv-org/iptv) |
| Samsung TV Plus India | [amazeyourself/m3u](https://github.com/amazeyourself/m3u) |

These are public lists kept by volunteers. To start with other links, change `startLinks` in `lib/store.dart`.

## How it works

- `lib/m3u.dart` downloads and reads the lists, away from the screen's thread so big lists do not freeze it.
- `lib/store.dart` saves links, favourites and the last copy of each list on the TV.
- `lib/logo.dart` downloads logos a few at a time and keeps them in the TV's cache folder.
- `lib/phone.dart` serves the page your phone opens. It runs only while the Add link screen is open, on your own Wi-Fi, behind a random code.
- `lib/screens/` has the home, links and player pages.

Built with Flutter. Uses the packages `video_player`, `wakelock_plus` and `qr`.

## Install

Get the APK from **Releases** if there is one, or build it. Then turn on Developer options and USB or wireless debugging on the TV, connect `adb` to it, and run:

```bash
adb push LinkBoxTV.apk /data/local/tmp/
adb shell pm install -r /data/local/tmp/LinkBoxTV.apk
```

(`adb install` can hang on some Android 14 TVs, so this copies the file first.)

## Build

With Flutter 3.50 and the Android SDK:

```bash
bash build.sh
```

## Known limits

- Many public streams stop working, or work only in some countries. The app cannot fix those.
- The same channel can appear twice when two lists use different streams for it.
- Tested on one device: Chromecast with Google TV (HD), Android 14.

## How it was made

I came up with the idea, chose what it should do, and tested it on my own TV. The code was written with [Claude Code](https://claude.com/claude-code).

## Credits and notice

- Code: [MIT License](LICENSE)
- Font: Outfit, [SIL Open Font License](assets/fonts/OFL.txt)

This app is a player. It does not host, store or sell any channel or video. The lists belong to other projects, and I have not checked the rights of every stream in them. Use only streams you are allowed to watch in your country. If a stream should not be in a list, please tell the project that keeps that list.

This project is not connected to Samsung, Google, iptv-org, linkbox.to, or any channel. Names and logos belong to their owners. The screenshots show them only to explain the app.
