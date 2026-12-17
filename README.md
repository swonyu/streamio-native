# Streamio Native

Streamio brings catalogues and video playback to iPhone, iPad and Android. Both apps start with an empty catalogue. Connect a source you have permission to use, choose a catalogue, then select a title with a direct HTTPS stream. No provider, login, video or subscription is bundled.

## iPhone and iPad

Open [Streamio.xcodeproj](ios/Streamio.xcodeproj) in Xcode. Choose the **Streamio** scheme and an iPhone or iPad simulator running iOS 17 or later. Press **Run** to start or **Product → Test** to build and run the tests. The project also includes an [XcodeGen specification](ios/project.yml).

- Choose English, Arabic or the device language.
- Browse a catalogue, select episodes when the source supplies them and play compatible streams with the native player.
- Use Siri Shortcuts to search the loaded catalogue and saved titles or to open the library.
- To use a website, go to **About → Website** and enter its HTTPS home address. Website access starts off. Only links on the chosen host can be saved and opened from the library. Removing the website keeps bookmarks on the device. Sign-in happens in the system browser view and bookmarks stay local.

## Android

Open the [Android project](android) in Android Studio with JDK 17 and Android SDK 36 installed. The project includes a Gradle 8.11.1 wrapper and targets Android 8.0 or later. From the Android directory, run `./gradlew testDebugUnitTest assembleDebug` to test the URL policy and build a debug APK.

The Android preview uses Jetpack Compose and Media3. It supports browsing catalogues and playing direct video streams. Episode selection, saved bookmarks and account sync are unavailable in this version.

## Connecting a source

Enter a public HTTPS manifest address ending in `/manifest.json`. Use a source that does not require embedded credentials, query parameters or fragments. The client reads the catalogue and available streams from that provider. Access and playback depend on the provider and your permissions.

## Build dependencies

Both app identifiers use the `org.example` namespace. Choose unique identifiers and your own signing configuration for device builds. The [Gradle distribution notices](android/gradle/wrapper/NOTICE) and [license](android/gradle/wrapper/LICENSE) accompany the Android wrapper. The wrapper checks the downloaded distribution against its pinned SHA-256 hash.
