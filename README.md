# Bhasha Buddy

## Get the APK without installing anything
1. Create a repository on github.com.
2. Unzip this project and upload everything inside, including the .github folder.
   If .github is missing, use Add file > Create new file, name it .github/workflows/build.yml and paste its contents.
3. Open the Actions tab and wait for "Build APK" to finish.
4. Open that run and download BhashaBuddy-apk. Unzip it to get app-release.apk.

## Build on your own computer (Flutter 3.27)
    flutter create --platforms=android --project-name bhasha_buddy .
    Add the INTERNET permission and the label "Bhasha Buddy" to android/app/src/main/AndroidManifest.xml
    flutter pub get
    dart run flutter_launcher_icons
    flutter build apk --release

The APK is signed with a debug key: fine for testing, not for the Play Store.
Translation needs no API key. The first use needs internet to download language files.
