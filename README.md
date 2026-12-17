# PBS Taipei Radio（警廣臺北 FM 94.3）

A single-station Flutter Android app for listening to PBS Taipei
（警察廣播電臺臺北分臺，警廣臺北）, FM 94.3 only. One screen, one station:
play / pause / stop / retry, system-volume slider, background playback with
a media notification.

Repository: https://github.com/jimmypan2723/pbs-taipei-radio

## Stream source

Live HLS stream from 警察廣播電臺 (Police Broadcasting Service):

```
https://stream.pbs.gov.tw/live/TPS/playlist.m3u8
```

Verified 2026-12-16 and 2026-12-17 to return an AAC ~128 kbps HLS
playlist. The stream belongs to 警察廣播電臺; this personal listener app is
not affiliated with or endorsed by the station.

## Prerequisites

- Flutter (stable) with Dart >= 3.5
- JDK 17 or 21
- Android SDK (platform matching Flutter's compileSdk) with licenses accepted

## Build / test

```sh
flutter pub get
flutter analyze
flutter test
flutter run                 # connected Android device/emulator
flutter build apk --debug   # debug APK: build/app/outputs/flutter-apk/app-debug.apk
```

The debug APK uses the standard Android debug signing key: fine for
installing on your own phone, not a Play Store release. A signed release
needs your own signing key and a Google Play developer account.

## Permissions (Android)

- `INTERNET` — play the live stream.
- `POST_NOTIFICATIONS` (Android 13+) — show the media notification with
  play/pause/stop controls. Asked on first play; playback still works if
  declined, only the notification controls may be hidden.
- `FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_MEDIA_PLAYBACK` — keep
  playback running in the background (audio_service, type `mediaPlayback`).
- `WAKE_LOCK` — keep audio playing while the screen is off.

The stream is HTTPS, so cleartext traffic is not enabled.

## GitHub Actions

`.github/workflows/build-apk.yml` builds the debug APK in CI on pushes to
`main` and on manual dispatch: it sets up JDK 21 + Flutter (stable), runs
`flutter analyze` and `flutter test`, builds `flutter build apk --debug`,
and uploads `app-debug.apk` as a workflow artifact. Pushing a version tag
(`v*`), or manual dispatch with the `release` input enabled, additionally
builds `flutter build apk --release` and publishes `app-release.apk` to a
GitHub Release using the workflow `GITHUB_TOKEN` (`contents: write`). It
only takes effect once this change is pushed to GitHub.

## Roadmap (next versions)

Planned feature branches, to be created from `main` after the current
release is pushed:

- `feature/now-playing-metadata` — singer/album now-playing display.
  Note: checked 2026-12-17, the PBS HLS stream itself carries no
  now-playing metadata (no `EXT-X-DATERANGE`/session data in the playlist;
  segment ID3 contains only the `com.apple.streaming` transport timestamp,
  no title/artist/album frames), so this needs an external source
  (e.g. audio recognition or a programme/song database), not stream tags.
- `feature/auto-reconnect` — automatic reconnect on stream drop.
- `feature/sleep-timer` — stop playback after a chosen duration.
- `feature/program-schedule` — show the PBS Taipei programme schedule.
