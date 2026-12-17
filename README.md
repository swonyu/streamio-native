# Streamio Native

Streamio lets you browse a catalogue and play direct HTTPS video on iPhone, iPad and Android. Both apps start with an empty catalogue. Connect a free source you have permission to use. No provider, login, video or subscription is bundled.

## Connecting a source

1. Open **Catalogue** on iOS or the main screen on Android. Enter a public HTTPS address ending in `/manifest.json` and choose **Connect**. Leave out credentials, query strings and fragments.
2. Pick a catalogue, then a movie. On iOS, tap **Find playable sources**. Android looks them up when you select the movie.
3. Choose a stream. If the lookup succeeds but no compatible streams appear, check that the provider supplies direct HTTPS links. Entries with torrent hashes are skipped. Playback also depends on the device and codec.

If the request fails, check the manifest address and connection first. Both clients limit each catalogue API response to 2,000,000 bytes. Use the final URL because [Android](android/app/src/main/java/org/example/streamio/AddonClient.kt) rejects redirects and [iOS](ios/Sources/AddonClient.swift) restricts them to the original host.

## iPhone and iPad

Open [Streamio.xcodeproj](ios/Streamio.xcodeproj) in Xcode. Select **Streamio** and a simulator running iOS 17 or later. Choose **Run**. On first launch, pick English, Arabic or the device language. You can change the language in **About**.

- For a series, pick an episode. If the provider returns no episodes, tap **Reload episodes** to retry.
- **Discover** and Siri Shortcuts search the loaded catalogue and saved titles. A shortcut can also open **My Library**.
- Website access starts off. Under **About → Website**, enter an HTTPS home address and tap **Use this website**. In **My Library**, tap **+**, enter a title and an HTTPS link on that host without a query string, then tap **Save**. Sign-in happens in the system browser view. Removing the website keeps [local bookmarks](ios/Sources/Library.swift). Select the same host again to open them.

## Android

Open the [Android project](android) in Android Studio with JDK 17 and Android SDK 36. The Android preview runs on Android 8.0 or later. It uses Jetpack Compose and Media3 and includes English and Arabic resources. Episode selection, saved bookmarks and account sync are unavailable.

From the repository root, build a debug APK with the Gradle 8.11.1 wrapper. The first build may download dependencies.

```sh
cd android
./gradlew testDebugUnitTest assembleDebug
```

## Try it without a provider

In Xcode's Test navigator, run [AddonTests](ios/Tests/AddonTests.swift) and [EpisodeTests](ios/Tests/EpisodeTests.swift). The sample catalogue decodes to **Test title**. In the four-entry stream response, only the HTTPS video qualifies. No video plays during these tests.

Use a fresh simulator for **Product → Test**. The full scheme includes [UI tests](ios/UITests/StreamioUITests.swift) that change the app language, save a sample bookmark, take screenshots and open Apple Shortcuts.

With Gradle and the dependencies cached, run `./gradlew --offline testDebugUnitTest` from `android`. The [catalogue unit tests](android/app/src/test/java/org/example/streamio/CatalogBrowserTest.kt) simulate selecting a second movie while the first request is pending. If the first request fails late, the results should still contain the second movie's stream. The [URL tests](android/app/src/test/java/org/example/streamio/SourcePolicyTest.kt) cover rejected addresses and encoded identifiers.

## Build dependencies

Both app identifiers use `org.example`. Choose unique identifiers and your own signing configuration for device builds. The [XcodeGen specification](ios/project.yml) disables signing. The [Gradle wrapper](android/gradle/wrapper/gradle-wrapper.properties) checks the distribution against its pinned SHA-256 hash. See the [notices](android/gradle/wrapper/NOTICE) and [license](android/gradle/wrapper/LICENSE).
