# OMICALL SDK for React Native

[![npm version](https://img.shields.io/npm/v/omikit-plugin.svg)](https://www.npmjs.com/package/omikit-plugin)
[![npm downloads](https://img.shields.io/npm/dm/omikit-plugin.svg)](https://www.npmjs.com/package/omikit-plugin)
[![license](https://img.shields.io/badge/license-proprietary-red.svg)](./LICENSE)

```bash
npm install omikit-plugin
```

The [omikit-plugin](https://www.npmjs.com/package/omikit-plugin) enables VoIP/SIP calling via the OMICALL platform with support for both Old and **New Architecture** (TurboModules + Fabric).

> **✅ Expo is supported (v4.2.0+)** via a config plugin — works with `expo prebuild` / dev-client / EAS Build (not Expo Go, since the SDK ships native code). Verified end-to-end (outbound + inbound calls) on real iOS and Android devices. See [Expo Setup](#expo-setup). React Native CLI is also fully supported (manual native setup below).

---

## Table of Contents

- [Compatibility](#compatibility)
- [Installation](#installation)
- [Upgrading: Native Changes in Your App](#upgrading-native-changes-in-your-app)
- [Expo Setup](#expo-setup)
- [Android Setup](#android-setup)
- [iOS Setup](#ios-setup)
- [Architecture Overview](#architecture-overview)
- [Quick Start](#quick-start)
- [Authentication](#authentication)
- [Call Flows (ASCII Diagrams)](#call-flows)
- [API Reference](#api-reference)
- [Events](#events)
- [Enums](#enums)
- [Video Calls](#video-calls)
- [Push Notifications](#push-notifications)
- [Permissions (Android)](#permissions-android)
- [Quality & Diagnostics](#quality--diagnostics)
- [Advanced Features](#advanced-features)
- [Troubleshooting](#troubleshooting)
- [License](#license)

---

## Compatibility

| omikit-plugin | React Native | Architecture | Installation |
|---------------|--------------|--------------|--------------|
| **4.x** (latest) | 0.74+ | Old + New (auto-detect) | `npm install omikit-plugin` |
| 3.3.x (legacy) | 0.60 – 0.73 | Old Architecture only | `npm install omikit-plugin@3.3.29` |

**v4.0.x highlights:**
- **TurboModules (JSI)** — 4-10x faster native method calls via direct C++ bridge
- **100% backward compatible** — auto-detects architecture at runtime
- **Zero breaking changes** from v3.x for RN 0.74+
- **Bridgeless mode** support for full New Architecture (iOS & Android)

### Native SDK Versions

| Platform | SDK | Version |
|----------|-----|---------|
| Android | omi-sdk | 2.9.12 |
| iOS | OmiKit | 1.12.10 (included in the plugin, or Swift Package Manager) |

### Platform Requirements

| | Android | iOS |
|--|---------|-----|
| **Min SDK** | API 24 (Android 7.0) | iOS 15.0 (since v4.4.0; v4.3.1 and earlier: iOS 13.0) |
| **Target SDK** | API 36 (Android 16) | — |
| **Compile SDK** | API 36 | — |

### Device Requirements

| Requirement | Platform | Notes |
|-------------|----------|-------|
| **Physical device** | iOS (required) | iOS Simulator is **not supported** — OmiKit binary is arm64 device-only |
| **Physical device** | Android (recommended) | Emulator works for basic UI testing but VoIP/audio routing is unreliable |
| **Google Play Services** | Android (required) | Required for FCM push notifications |
| **Microphone** | Both (required) | Required for all calls |
| **Camera** | Both (optional) | Only required for video calls |
| **Internet** | Both (required) | SIP registration + RTP media streaming |

### Package Size

| Component | Size |
|-----------|------|
| npm package (total) | ~353 KB |
| Android native code | ~4.7 MB |
| iOS native code | ~176 KB |

> **Note:** These sizes are for the plugin only. They do not include the native SDKs, which add to the final app size: `OmiKit.xcframework` (iOS) ships inside the npm package, and `omi-sdk` (Android) is downloaded from Maven.

---

## Installation

```bash
npm install omikit-plugin
# or
yarn add omikit-plugin
```

### iOS

Set the minimum iOS version to 15.0 or higher in `ios/Podfile`:

```ruby
platform :ios, '15.0'
```

If your Podfile uses `platform :ios, min_ios_version_supported`, keep that line on React Native 0.76 or
later (it is already 15.1). On 0.74 and 0.75 it is 13.4, so replace it with the line above. Also set
**iOS Deployment Target** to 15.0 or higher for your app target in Xcode. Then run:

```bash
cd ios && pod install
```

OmiKit comes with the plugin (`ios/Frameworks/OmiKit.xcframework`). It is **not** downloaded from
CocoaPods Trunk, so:

- Do not add `pod 'OmiKit'` to your Podfile. If you have that line from an older setup, remove it and
  run `pod install` again. Otherwise the app gets two copies of OmiKit.
- To update OmiKit, update `omikit-plugin`. `pod update OmiKit` has no effect.

> **Building with Xcode 27:** iOS 27 stops an app at launch (signal 5, `EvaluateRuntimeIssueForNoSceneLifecycleAdoption`
> in the crash log) if it was built with the iOS 27 SDK and does not use the `UIScene` life cycle. This is an
> iOS rule for the app and does not come from this plugin; React Native apps that start from `AppDelegate` only
> are affected. Until your app uses `UIScene`, build it with Xcode 26.

#### OmiKit from Swift Package Manager (optional, RN 0.75+)

By default the plugin links the OmiKit.xcframework it ships with (no extra download). To pull OmiKit
from Swift Package Manager instead (`https://github.com/VIHATTeam/OmiKit.git`, 1.12.x), set the flag
at the top of your `ios/Podfile`, before `use_native_modules!`:

```ruby
$OmikitUseSPM = true
```

or run `OMIKIT_USE_SPM=1 pod install` (handy for Expo/CI). Then run `pod install` and open the
`.xcworkspace`; Xcode resolves the package on the first build. `pod install` also links the OmiKit
package into your app target (OmiKit is a dynamic framework and must be embedded in the app), and
removes it again when you switch the flag off — no manual Xcode step either way. App code is the
same in both modes (`#import <OmiKit/OmiKit.h>` / `import OmiKit`). On React Native below 0.75 the
flag is ignored with a warning and the bundled framework is used.

> The first package resolve clones the OmiKit repository (several hundred MB); later builds reuse
> Xcode's package cache.

### Android

No extra steps — permissions are declared in the module's `AndroidManifest.xml`.

---

## Upgrading: Native Changes in Your App

`npm` updates the plugin, not the native files of your app. When you upgrade to **4.4.2 or later**, check these points, then rebuild the app. No JavaScript method or parameter changed since 4.4.0.

| # | Platform | File | Change | Who needs it |
|---|----------|------|--------|--------------|
| 1 | Android | `MainActivity` | `super.onCreate(null)` | Apps using `react-native-screens` / React Navigation |
| 2 | Android, iOS | First screen after login (JS) | Open the call screen with `getInitialCall()` | All apps |
| 3 | Android, iOS | `MainApplication` / `AppDelegate` | Call `clearOnPremiseInfo` | Only apps going back from on-premise to the OMI cloud |
| 4 | iOS | `AppDelegate` | Production environment in release builds | Apps that always use `SANDBOX` |
| 5 | iOS | `Podfile`, Xcode | iOS 15.0 or higher, no `pod 'OmiKit'` | Apps coming from 4.3.1 or older; see [iOS installation](#ios) |

**Expo:** you do not edit native files. Points 1 and 4 do not need a change in `MainActivity` or `AppDelegate`: the Expo template already calls `super.onCreate(null)`, and the environment is a [plugin option](#plugin-options). Do point 2, and set the iOS deployment target ([step 3](#3-native-build-settings)).

#### 1. Android: `super.onCreate(null)`

If Android has killed your app in the background and an incoming call opens it again, `react-native-screens` crashes while restoring its screens (`Screen fragments should never be restored`), and the call is lost.

```kotlin
// android/app/src/main/java/.../MainActivity.kt
import android.os.Bundle

class MainActivity : ReactActivity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(null) // not super.onCreate(savedInstanceState)
  }
}
```

```java
// MainActivity.java
@Override
protected void onCreate(Bundle savedInstanceState) {
  super.onCreate(null);
}
```

To test it: open the app, press Home, run `adb shell am kill <your.package>`, then call the device.

#### 2. Open the call screen when the app is opened by a call

A call answered from the notification can connect before your screens listen to `onCallStateChanged`. See [Cold Start Call Handling](#cold-start-call-handling) for the code.

#### 3. Going back from on-premise to the OMI cloud

`setOnPremiseInfo` saves its values on the device, so removing the call is not enough: devices that already ran it keep using the on-premise servers. Call this once at the same place instead:

```kotlin
OmiClient.clearOnPremiseInfo(this) // Android: MainApplication.onCreate(), before SoLoader.init
```

```objc
[OmiClient clearOnPremiseInfo]; // iOS: AppDelegate, before setEnviroment
```

#### 4. iOS: environment per build type

Release builds (TestFlight, App Store) must use the production environment, otherwise VoIP pushes do not arrive:

```objc
#ifdef DEBUG
  [OmiClient setEnviroment:KEY_OMI_APP_ENVIROMENT_SANDBOX
               userNameKey:@"full_name"
                   maxCall:1
              callKitImage:@"call_image"
              typePushVoip:TYPE_PUSH_CALLKIT_DEFAULT];
#else
  [OmiClient setEnviroment:KEY_OMI_APP_ENVIROMENT_PRODUCTION
               userNameKey:@"full_name"
                   maxCall:1
              callKitImage:@"call_image"
              typePushVoip:TYPE_PUSH_CALLKIT_DEFAULT];
#endif
```

---

## Expo Setup

> For **Expo** projects using prebuild / dev-client / EAS Build. Requires a custom dev client (not Expo Go) because the SDK ships native code — this is normal for any native library. If you use **React Native CLI** (bare workflow), skip this section and follow [Android Setup](#android-setup) / [iOS Setup](#ios-setup) instead.

### What is supported

| | Status |
|--|--------|
| **Development build** (`expo run:*`), **prebuild**, **EAS Build** | ✅ Supported |
| **Expo Go** | ❌ Not possible: the SDK contains native code |
| **EAS Update** (OTA) | ✅ For your JS only. A new `omikit-plugin` version needs a new native build |
| **Expo SDK 52** (RN 0.76, New Architecture) | ✅ v4.4.0 built on Android and iOS, and started on a real Android device |
| **Expo SDK 51** (RN 0.74) | Should work, not tested with v4.4.0. Set the iOS `deploymentTarget` to `15.1` ([step 3](#3-native-build-settings)) |
| **Expo SDK 53 and later** | Not tested |
| **Expo SDK 50 and earlier** (RN 0.73) | ❌ v4 needs React Native 0.74+ |
| **iOS / Android minimum** | iOS 15.0 / Android 7.0 (API 24) |

The JavaScript API is the same as in a bare React Native app:

| Feature | Expo |
|---------|------|
| Login (user/password, API key), logout, device registration | ✅ |
| Outgoing and incoming audio calls, hold, mute, DTMF, transfer, audio output | ✅ |
| Incoming calls with the app in the background or closed | ✅ iOS: PushKit + CallKit. Android: needs Firebase |
| Answer button on the Android notification, also from the lock screen | ✅ Handled by the plugin since v4.4.0 |
| Missed-call notification and tap event | ✅ |
| Video calls | ✅ With `enableVideo: true`; see [Video calls on New Architecture](#video-calls-on-new-architecture) |
| On-premise (self-hosted) | ⚠️ iOS only. Use React Native CLI for on-premise; see [On-premise](#on-premise-self-hosted-config) |

What the config plugin sets up for you at `expo prebuild`:

- **iOS:** microphone/camera descriptions, background modes (`voip`, `remote-notification`, `fetch`), the push entitlement, and the CallKit/PushKit start-up.
- **Android:** permissions, the incoming-call `intent-filter`, `MainActivity` attributes (`showWhenLocked`, `turnScreenOn`, `singleTask`), and the Maven repositories.

### 1. Install

```bash
npx expo install omikit-plugin
```

### 2. Add the config plugin to `app.json`

The plugin automates **all** native setup (permissions, background modes, Push capability, incoming-call intent-filter, MainActivity attributes, maven repos, and OmiKit runtime init) — you do **not** edit AppDelegate, MainActivity, Info.plist, or AndroidManifest by hand.

```json
{
  "expo": {
    "plugins": [
      [
        "omikit-plugin",
        {
          "environment": "production",
          "enableVideo": false,
          "callKitImage": "call_image",
          "maxCall": 1,
          "microphonePermission": "This app needs microphone access for voice calls.",
          "cameraPermission": "This app needs camera access for video calls."
        }
      ]
    ]
  }
}
```

### 3. Native build settings

**Android — Maven credentials & Kotlin version**

The Android SDK (`io.omicrm.vihat:omi-sdk`) is served from **GitHub Packages (private)**, so Gradle needs credentials. The config plugin adds the repo with a credentials block that reads `OMI_USER` / `OMI_TOKEN` from the environment (or a gradle property) — set them before building:

```bash
export OMI_USER=omicall
export OMI_TOKEN=<omi_github_packages_token>
```

> Contact the OMICall development team to get `OMI_USER` / `OMI_TOKEN`. On EAS Build, add them as secrets. You can also put them in `android/gradle.properties` (keep it gitignored — never commit the token).

Match your Kotlin version to your React Native version (RN 0.76 → `1.9.24`) via `expo-build-properties` to avoid a Compose-compiler mismatch:

```json
[
  "expo-build-properties",
  { "android": { "kotlinVersion": "1.9.24" } }
]
```

**iOS minimum version (Expo SDK 51 and earlier only):** the plugin needs iOS 15.0. Expo SDK 52 and later already use 15.1; on older SDKs set it in the same `expo-build-properties` entry:

```json
[
  "expo-build-properties",
  { "ios": { "deploymentTarget": "15.1" } }
]
```

**Xcode 27:** an app created by Expo SDK 52 does not use the `UIScene` life cycle, and iOS 27 stops such an app at launch when it was built with the iOS 27 SDK. Build with Xcode 26; on EAS Build choose an Xcode 26 image (`"ios": { "image": "..." }` in `eas.json`).

### 4. Prebuild & run

```bash
npx expo prebuild --clean
npx expo run:ios                 # iOS — use a physical device to test VoIP push
OMI_USER=omicall OMI_TOKEN=… npx expo run:android   # Android needs the token
```

On EAS Build, no extra steps besides the secrets above — the plugin runs during the prebuild phase.

### Plugin options

| Option | Type | Default | Platform | Description |
|--------|------|---------|----------|-------------|
| `environment` | `'sandbox' \| 'production'` | `'production'` | iOS | Push environment. Use `sandbox` for builds signed for development, `production` for TestFlight and App Store |
| `apsEnvironment` | `'development' \| 'production'` | `'development'` | iOS | `aps-environment` entitlement. Keep it in line with `environment` |
| `enableVideo` | `boolean` | `false` | Both | Adds the camera permission and `NSCameraUsageDescription`. Leave `false` for audio-only apps |
| `userNameKey` | `string` | `'full_name'` | iOS | OmiKit userNameKey |
| `maxCall` | `number` | `1` | iOS | Max concurrent calls |
| `callKitImage` | `string` | `'call_image'` | iOS | CallKit image asset name |
| `microphonePermission` | `string` | (generic) | iOS | `NSMicrophoneUsageDescription` message |
| `cameraPermission` | `string` | (generic) | iOS | `NSCameraUsageDescription` message (video only) |
| `onPremise` | `object` | — | iOS | On-premise endpoint overrides (see below) |
| `typePushVoip` | `'default' \| 'callkit'` | `'default'` | — | Accepted, but has no effect yet |

On Android, set the notification texts and icons with `configPushNotification()` from JavaScript.

### On-premise (self-hosted) config

For customers routing traffic to their own infrastructure, pass an `onPremise` object. `mobileSdkHost` is required; omit any other field to keep the SDK default (OMI cloud). The SDK applies these **before** its first request at launch.

> **iOS only.** On Android the SDK does not read these values and keeps using the OMI cloud. For on-premise deployments, use a React Native CLI app and call `OmiClient.setOnPremiseInfo(...)` in `MainApplication.onCreate()`.

```json
[
  "omikit-plugin",
  {
    "environment": "production",
    "onPremise": {
      "mobileSdkHost": "omisdk.your-domain.com",
      "publicApiHost": "public.your-domain.com",
      "pushInfoHost": "push-info.your-domain.com",
      "logUploadHost": "log.your-domain.com",
      "sipProxy": "sip.your-domain.com",
      "stunServer": "stun.your-domain.com",
      "turnServer": "turn.your-domain.com",
      "turnUsername": "your-turn-user",
      "turnPassword": "your-turn-pass"
    }
  }
]
```

> **⚠️ Secrets:** `app.json` is committed to git. Do **not** put a real `turnPassword` there for production — inject it via an env-driven prebuild config (e.g. `app.config.js` reading `process.env`) or EAS secrets.

### Firebase / FCM

**Android inbound calls require FCM** (iOS uses PushKit, handled natively — no Firebase needed for iOS calls). Firebase is *your* dependency — omikit-plugin does not bundle it. Install it and let its own config plugin wire the native side:

1. Install: `npx expo install @react-native-firebase/app @react-native-firebase/messaging`
2. Supply your Google services files: `google-services.json` (Android) and `GoogleService-Info.plist` (iOS).
3. Fetch the FCM token via `messaging().getToken()` and pass it to the SDK at login.

Declare everything in `app.json` (see the combined block below).

> **Use `useFrameworks: "dynamic"` — not `"static"`.** `@react-native-firebase` on iOS needs `use_frameworks!`. Choose **dynamic**: Firebase v21 supports it and OmiKit ships as a dynamic xcframework, so it builds out of the box. `"static"` triggers `GoogleUtilities does not define modules` and (on New Architecture) `Redefinition of module 'ReactCommon'` — do not use it.
>
> You do **not** need to create any custom config plugin (no `plugins/*.js` file). Every plugin below comes from npm and is referenced by name.

### Full Expo `app.json` (copy-paste)

```json
{
  "expo": {
    "ios": {
      "bundleIdentifier": "your.bundle.id",
      "googleServicesFile": "./GoogleService-Info.plist"
    },
    "android": {
      "package": "your.package.name",
      "googleServicesFile": "./google-services.json"
    },
    "plugins": [
      ["expo-build-properties", { "ios": { "useFrameworks": "dynamic" } }],
      ["react-native-permissions", { "iosPermissions": ["Microphone"] }],
      "@react-native-firebase/app",
      "@react-native-firebase/messaging",
      ["omikit-plugin", { "environment": "production" }]
    ]
  }
}
```

Then `npx expo prebuild --clean && npx expo run:ios`. See `expo-example/` for a complete, working setup (its `google-services.json` / `GoogleService-Info.plist` are gitignored — supply your own).

> **Microphone permission:** `react-native-permissions` with `iosPermissions: ["Microphone"]` is required — it generates `setup_permissions(['Microphone'])` in the Podfile so the SDK can request the mic. Without it, iOS reports the mic as `unavailable` and calls fail.

### Video calls on New Architecture

Video views (`OmiLocalCameraView` / `OmiRemoteCameraView`) are legacy ViewManagers and require **bridge mode**. If you enable `enableVideo` on New Architecture, do **not** enable React Native bridgeless mode, or video won't render.

### How it works (no AppDelegate/MainActivity edits)

OmiKit's runtime init runs via native lifecycle hooks shipped in the SDK, so there is nothing to inject into your `AppDelegate` / `MainActivity` and nothing breaks across RN/Expo upgrades:

- **iOS** — `OmikitExpoAppDelegateBridge` (an Objective-C class in the pod) registers itself as an Expo AppDelegate subscriber at load time (`+load`) and runs the OmiKit init (CallKit provider, PushKit registry, `setEnviroment`, on-premise, notification-center delegate), reading its config from the Info.plist keys the config plugin writes. On a bare React Native app (no ExpoModulesCore) it detects Expo is absent and no-ops, so your existing AppDelegate integration is untouched.
- **Android** — Expo autolinking discovers the plugin via `expo-module.config.json` and registers `OmikitReactActivityLifecycleListener`, which forwards `onResume` / `onNewIntent` to the SDK.

To check that it works, look for `[OMI NATIVE] OmikitPlugin.init` (iOS) or `addCallStateListener: listener=com.omikitplugin` (Android) in the native log after launch.

---

## Android Setup

> **Note:** This section is for **React Native CLI** (bare) projects. Expo projects should use [Expo Setup](#expo-setup) instead — the config plugin does all of this automatically.

### 1. Permissions

Add to `android/app/src/main/AndroidManifest.xml`:

```xml
<!-- Required for all calls -->
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.RECORD_AUDIO" />
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_PHONE_CALL" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_MICROPHONE" />
<uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
<uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT" />

<!-- Only required for video calls -->
<uses-permission android:name="android.permission.CAMERA" />
```

> **Note:** If your app does **NOT** use video calls, add the following to your app's `AndroidManifest.xml` to remove the camera foreground service permission declared by the SDK:
>
> ```xml
> <!-- Remove camera foreground service if NOT using video call -->
> <uses-permission android:name="android.permission.FOREGROUND_SERVICE_CAMERA"
>     tools:node="remove" />
> ```

> **Note:** By default, the SDK declares `WRITE_CALL_LOG` permission to save calls to the device's call history. If your app does **NOT** want calls saved to the device call log, add the following to remove it:
>
> ```xml
> <!-- Remove if you do NOT want calls saved to device call history -->
> <uses-permission android:name="android.permission.WRITE_CALL_LOG"
>     tools:node="remove" />
> ```
>
> Make sure to add the `tools` namespace to your manifest tag: `xmlns:tools="http://schemas.android.com/tools"`

### 2. Incoming Call Activity (Required)

Your main Activity must handle incoming call intents from the SDK. Add the following `intent-filter` to your `MainActivity` in `AndroidManifest.xml`:

```xml
<activity
  android:name=".MainActivity"
  android:showWhenLocked="true"
  android:turnScreenOn="true"
  android:launchMode="singleTask"
  ...>

  <!-- Incoming call intent-filter (required for lock screen) -->
  <intent-filter>
    <action android:name="${applicationId}.ACTION_INCOMING_CALL" />
    <action android:name="android.intent.action.CALL" />
    <category android:name="android.intent.category.DEFAULT" />
    <data android:host="incoming_call" android:scheme="omisdk" />
  </intent-filter>
</activity>
```

> **Important:** The `${applicationId}.ACTION_INCOMING_CALL` action ensures incoming calls show correctly on **lock screen** for Android 9-14. Without this, the default dialer may intercept the intent instead of your app.

> **Answer button (v4.4.0+):** the plugin answers the call when the user taps **Answer** on the incoming-call notification, also when the phone has to be unlocked first. You do not need any code in `MainActivity`. Existing code that calls `OmikitPluginModule.onGetIntentFromNotification(...)` can stay; each tap answers only once.

> **Using `react-native-screens` (React Navigation)?** `MainActivity` must call `super.onCreate(null)`, not `super.onCreate(savedInstanceState)`, as the `react-native-screens` setup requires. Otherwise the app crashes when Android has killed it in the background and an incoming call opens it again, and that call is lost.
>
> ```kotlin
> override fun onCreate(savedInstanceState: Bundle?) {
>   super.onCreate(null)
> }
> ```

### 3. Firebase Cloud Messaging (FCM)


Add your `google-services.json` to `android/app/`.

In `android/app/build.gradle`:

```groovy
apply plugin: 'com.google.gms.google-services'
```

### 4. Maven Repository

**Option A — `settings.gradle.kts` (recommended for new projects)**

```kotlin
// settings.gradle.kts
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
        maven { url = uri("https://jitpack.io") }
        maven {
            url = uri("https://maven.pkg.github.com/omicall/OMICall-SDK")
            credentials {
                username = providers.gradleProperty("OMI_USER").getOrElse("")
                password = providers.gradleProperty("OMI_TOKEN").getOrElse("")
            }
            authentication {
                create<BasicAuthentication>("basic")
            }
        }
    }
}
```

**Option B — `build.gradle` (Groovy / legacy projects)**

```groovy
// android/build.gradle (project level)
allprojects {
    repositories {
        google()
        mavenCentral()
        maven { url 'https://jitpack.io' }
        maven {
            url "https://maven.pkg.github.com/omicall/OMICall-SDK"
            credentials {
                username = project.findProperty("OMI_USER") ?: ""
                password = project.findProperty("OMI_TOKEN") ?: ""
            }
            authentication {
                basic(BasicAuthentication)
            }
        }
    }
}
```

Then add your credentials to `~/.gradle/gradle.properties` (or project-level `gradle.properties`):

```properties
OMI_USER=omi_github_username
OMI_TOKEN=omi_github_access_token
```

> **Note:** Contact the OMICall development team to get `OMI_USER` and `OMI_TOKEN` credentials.

### 5. New Architecture (Optional)

To enable New Architecture on Android, in `android/gradle.properties`:

```properties
newArchEnabled=true
```

### 6. Code Shrinking (R8 / ProGuard)

**No configuration needed.** Turning on `minifyEnabled true` in your release build works
out of the box from **v4.2.7** — the plugin ships its ProGuard rules through
`consumerProguardFiles`, and the OMI Android SDK ships its own, so your app inherits both
automatically:

```gradle
// android/app/build.gradle — this is enough
buildTypes {
    release {
        minifyEnabled true
        proguardFiles getDefaultProguardFile("proguard-android.txt"), "proguard-rules.pro"
    }
}
```

Do **not** copy plugin rules into your own `proguard-rules.pro`; they are applied for you.

<details>
<summary>What the bundled rules protect (and why)</summary>

R8 removes and renames code it believes is unused. Several things here are reached only by
name at runtime, so R8 cannot see the reference and would strip them — the app then fails
at runtime with no build-time warning:

| Kept | Why |
|------|-----|
| `com.omikitplugin.**` | React Native instantiates native modules and view managers reflectively and looks them up by the string returned from `getName()` |
| `com.omikitplugin.expo.OmikitExpoPackage` | Expo autolinking loads it by the class name written in `expo-module.config.json` |
| `vn.vihat.omicall.**`, `net.gotev.sipservice.**`, `org.pjsip.**` | SIP stack and SDK entry points resolved by name (shipped by the OMI SDK) |
| `retrofit2.Call`, `retrofit2.Response`, generic signatures | Retrofit reads the generic type argument at call time; stripping it throws `ClassCastException: java.lang.Class cannot be cast to java.lang.reflect.ParameterizedType` |
| SDK data models | Gson maps JSON keys to field **names**; renaming a field silently turns parsed values into `null` |

</details>

**If you are on a version older than 4.2.7** and cannot upgrade yet, add these to your app's
`proguard-rules.pro` as a stopgap:

```proguard
-keep class com.omikitplugin.** { *; }
-keep class vn.vihat.omicall.** { *; }
-keep class net.gotev.sipservice.** { *; }
-keep class org.pjsip.** { *; }
-keep,allowobfuscation,allowshrinking interface retrofit2.Call
-keep,allowobfuscation,allowshrinking class retrofit2.Response
-keep,allowobfuscation,allowshrinking class kotlin.coroutines.Continuation
-keepattributes Signature, *Annotation*, InnerClasses, EnclosingMethod
```

---

## iOS Setup

### 1. Info.plist

Add to your `Info.plist`:

```xml
<key>NSMicrophoneUsageDescription</key>
<string>Required for VoIP calls</string>
<key>NSCameraUsageDescription</key>
<string>Required for video calls</string>
```

### 2. Background Modes

In Xcode, enable the following Background Modes:

- [x] Voice over IP
- [x] Remote notifications
- [x] Background fetch

### 3. Push Notifications

Enable **Push Notifications** capability in Xcode for VoIP push (PushKit).

### 4. AppDelegate Setup

The AppDelegate template differs depending on your React Native version. Choose the one that matches your project:

#### RN 0.74 – 0.78 (RCTAppDelegate pattern)

<details>
<summary>AppDelegate.h</summary>

```objc
#import <RCTAppDelegate.h>
#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>
#import <OmiKit/OmiKit.h>

@interface AppDelegate : RCTAppDelegate <UIApplicationDelegate, RCTBridgeDelegate, UNUserNotificationCenterDelegate>

@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) PushKitManager *pushkitManager;
@property (nonatomic, strong) CallKitProviderDelegate *provider;
@property (nonatomic, strong) PKPushRegistry *voipRegistry;

@end
```

</details>

<details>
<summary>AppDelegate.mm</summary>

```objc
#import "AppDelegate.h"
#import <Firebase.h>
#import <React/RCTBundleURLProvider.h>
#import <OmiKit/OmiKit.h>

#if __has_include("OmikitNotification.h")
#import "OmikitNotification.h"
#else
#import <omikit_plugin/OmikitNotification.h>
#endif

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions
{
  self.moduleName = @"YourAppName"; // Replace with your app name

  // ----- OmiKit Config ------
  [OmiClient setEnviroment:KEY_OMI_APP_ENVIROMENT_SANDBOX
                userNameKey:@"full_name"
                    maxCall:2
               callKitImage:@"call_image"
              typePushVoip:TYPE_PUSH_CALLKIT_DEFAULT];

  self.provider = [[CallKitProviderDelegate alloc]
      initWithCallManager:[OMISIPLib sharedInstance].callManager];
  self.voipRegistry = [[PKPushRegistry alloc]
      initWithQueue:dispatch_get_main_queue()];
  self.pushkitManager = [[PushKitManager alloc]
      initWithVoipRegistry:self.voipRegistry];

  if (@available(iOS 10.0, *)) {
    [UNUserNotificationCenter currentNotificationCenter].delegate =
        (id<UNUserNotificationCenterDelegate>)self;
  }

  if ([FIRApp defaultApp] == nil) {
    [FIRApp configure];
  }
  // ----- End OmiKit Config ------

  return [super application:application didFinishLaunchingWithOptions:launchOptions];
}

// Handle foreground notifications
- (void)userNotificationCenter:(UNUserNotificationCenter *)center
       willPresentNotification:(UNNotification *)notification
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions))completionHandler
{
  completionHandler(UNAuthorizationOptionSound | UNAuthorizationOptionAlert | UNAuthorizationOptionBadge);
}

// Handle missed call notification tap
- (void)userNotificationCenter:(UNUserNotificationCenter *)center
didReceiveNotificationResponse:(UNNotificationResponse *)response
         withCompletionHandler:(void (^)())completionHandler
{
  NSDictionary *userInfo = response.notification.request.content.userInfo;
  if (userInfo && [userInfo valueForKey:@"omisdkCallerNumber"]) {
    [OmikitNotification didRecieve:userInfo];
  }
  completionHandler();
}

// Register push notification token
- (void)application:(UIApplication *)app
    didRegisterForRemoteNotificationsWithDeviceToken:(NSData *)devToken
{
  const unsigned char *data = (const unsigned char *)[devToken bytes];
  NSMutableString *token = [NSMutableString string];
  for (NSUInteger i = 0; i < [devToken length]; i++) {
    [token appendFormat:@"%02.2hhX", data[i]];
  }
  [OmiClient setUserPushNotificationToken:[token copy]];
}

// Terminate all calls when app is killed
- (void)applicationWillTerminate:(UIApplication *)application {
  @try {
    [OmiClient OMICloseCall];
  } @catch (NSException *exception) {}
}

- (NSURL *)sourceURLForBridge:(RCTBridge *)bridge
{
  return [self bundleURL];
}

- (NSURL *)bundleURL
{
#if DEBUG
  return [[RCTBundleURLProvider sharedSettings] jsBundleURLForBundleRoot:@"index"];
#else
  return [[NSBundle mainBundle] URLForResource:@"main" withExtension:@"jsbundle"];
#endif
}

@end
```

</details>

#### RN 0.79+ (RCTReactNativeFactory pattern)

RN 0.79+ uses `RCTReactNativeFactory` instead of `RCTAppDelegate`. Add OmiKit setup in your existing AppDelegate:

<details>
<summary>AppDelegate.swift (Swift template)</summary>

```swift
import UIKit
import React
import ReactAppDependencyProvider
import OmiKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
  var window: UIWindow?
  var provider: CallKitProviderDelegate?
  var pushkitManager: PushKitManager?
  var voipRegistry: PKPushRegistry?

  func application(_ application: UIApplication,
                   didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    // React Native setup
    let delegate = ReactNativeDelegate()
    let factory = RCTReactNativeFactory(delegate: delegate)
    delegate.dependencyProvider = RCTAppDependencyProvider()

    window = UIWindow(frame: UIScreen.main.bounds)
    factory.startReactNative(
      withModuleName: "YourAppName",
      in: window,
      launchOptions: launchOptions
    )

    // ----- OmiKit Config ------
    #ifdef DEBUG
    OmiClient.setEnviroment(KEY_OMI_APP_ENVIROMENT_SANDBOX,
                            userNameKey: "full_name",
                            maxCall: 1,
                            callKitImage: "call_image",
                            typePushVoip: TYPE_PUSH_CALLKIT_DEFAULT)
    #else
    OmiClient.setEnviroment(KEY_OMI_APP_ENVIROMENT_PRODUCTION,
                            userNameKey: "full_name",
                            maxCall: 1,
                            callKitImage: "call_image",
                            typePushVoip: TYPE_PUSH_CALLKIT_DEFAULT)
    #endif

    provider = CallKitProviderDelegate(callManager: OMISIPLib.sharedInstance().callManager)
    voipRegistry = PKPushRegistry(queue: .main)
    pushkitManager = PushKitManager(voipRegistry: voipRegistry!)

    UNUserNotificationCenter.current().delegate = self
    FirebaseApp.configure()
    // ----- End OmiKit Config ------

    return true
  }

  // Handle missed call notification tap
  func userNotificationCenter(_ center: UNUserNotificationCenter,
                              didReceive response: UNNotificationResponse,
                              withCompletionHandler completionHandler: @escaping () -> Void) {
    let userInfo = response.notification.request.content.userInfo
    if userInfo["omisdkCallerNumber"] != nil {
      OmikitNotification.didRecieve(userInfo)
    }
    completionHandler()
  }

  // Register push notification token
  func application(_ application: UIApplication,
                   didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    let token = deviceToken.map { String(format: "%02.2hhX", $0) }.joined()
    OmiClient.setUserPushNotificationToken(token)
  }

  // Terminate all calls when app is killed
  func applicationWillTerminate(_ application: UIApplication) {
    try? OmiClient.omiCloseCall()
  }
}

class ReactNativeDelegate: RCTDefaultReactNativeFactoryDelegate {
  override func sourceURL(for bridge: RCTBridge) -> URL? {
    return bundleURL()
  }

  override func bundleURL() -> URL? {
    #if DEBUG
    return RCTBundleURLProvider.sharedSettings().jsBundleURL(forBundleRoot: "index")
    #else
    return Bundle.main.url(forResource: "main", withExtension: "jsbundle")
    #endif
  }
}
```

</details>

<details>
<summary>AppDelegate.mm (Objective-C template)</summary>

```objc
#import "AppDelegate.h"
#import <Firebase.h>
#import <React/RCTBundleURLProvider.h>
#import <React/RCTReactNativeFactory.h>
#import <ReactAppDependencyProvider/RCTAppDependencyProvider.h>
#import <OmiKit/OmiKit.h>

#if __has_include("OmikitNotification.h")
#import "OmikitNotification.h"
#else
#import <omikit_plugin/OmikitNotification.h>
#endif

@interface ReactNativeDelegate : RCTDefaultReactNativeFactoryDelegate
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions
{
  ReactNativeDelegate *delegate = [ReactNativeDelegate new];
  RCTReactNativeFactory *factory = [[RCTReactNativeFactory alloc] initWithDelegate:delegate];
  delegate.dependencyProvider = [RCTAppDependencyProvider new];

  self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
  [factory startReactNativeWithModuleName:@"YourAppName" in:self.window launchOptions:launchOptions];

  // ----- OmiKit Config ------
  #ifdef DEBUG
        [OmiClient setEnviroment:KEY_OMI_APP_ENVIROMENT_SANDBOX userNameKey:@"full_name" maxCall:1 callKitImage:@"icYourApp" typePushVoip:@"background"];
  #else
        [OmiClient setEnviroment:KEY_OMI_APP_ENVIROMENT_PRODUCTION userNameKey:@"full_name" maxCall:1 callKitImage:@"icYourApp" typePushVoip:@"background"];
  #endif

  self.provider = [[CallKitProviderDelegate alloc]
      initWithCallManager:[OMISIPLib sharedInstance].callManager];
  self.voipRegistry = [[PKPushRegistry alloc]
      initWithQueue:dispatch_get_main_queue()];
  self.pushkitManager = [[PushKitManager alloc]
      initWithVoipRegistry:self.voipRegistry];

  if (@available(iOS 10.0, *)) {
    [UNUserNotificationCenter currentNotificationCenter].delegate =
        (id<UNUserNotificationCenterDelegate>)self;
  }

  if ([FIRApp defaultApp] == nil) {
    [FIRApp configure];
  }
  // ----- End OmiKit Config ------

  return YES;
}

// Handle missed call notification tap
- (void)userNotificationCenter:(UNUserNotificationCenter *)center
didReceiveNotificationResponse:(UNNotificationResponse *)response
         withCompletionHandler:(void (^)())completionHandler
{
  NSDictionary *userInfo = response.notification.request.content.userInfo;
  if (userInfo && [userInfo valueForKey:@"omisdkCallerNumber"]) {
    [OmikitNotification didRecieve:userInfo];
  }
  completionHandler();
}

// Register push notification token
- (void)application:(UIApplication *)app
    didRegisterForRemoteNotificationsWithDeviceToken:(NSData *)devToken
{
  const unsigned char *data = (const unsigned char *)[devToken bytes];
  NSMutableString *token = [NSMutableString string];
  for (NSUInteger i = 0; i < [devToken length]; i++) {
    [token appendFormat:@"%02.2hhX", data[i]];
  }
  [OmiClient setUserPushNotificationToken:[token copy]];
}

// Terminate all calls when app is killed
- (void)applicationWillTerminate:(UIApplication *)application {
  @try {
    [OmiClient OMICloseCall];
  } @catch (NSException *exception) {}
}

@end

@implementation ReactNativeDelegate

- (NSURL *)sourceURLForBridge:(RCTBridge *)bridge
{
  return [self bundleURL];
}

- (NSURL *)bundleURL
{
#if DEBUG
  return [[RCTBundleURLProvider sharedSettings] jsBundleURLForBundleRoot:@"index"];
#else
  return [[NSBundle mainBundle] URLForResource:@"main" withExtension:@"jsbundle"];
#endif
}

@end
```

</details>

> **Note:** Replace `YourAppName` with your app's module name. For production, change `KEY_OMI_APP_ENVIROMENT_SANDBOX` to `KEY_OMI_APP_ENVIROMENT_PRODUCTION`.

### 5. New Architecture (Optional)

In your `Podfile`:

```ruby
ENV['RN_NEW_ARCH_ENABLED'] = '1'
```

For **New Architecture with video call support**, add Fabric interop registration in `AppDelegate.mm` inside `didFinishLaunchingWithOptions`, **before** `return [super ...]`:

```objc
// Required imports at the top of AppDelegate.mm
#import <React-RCTFabric/React/RCTComponentViewFactory.h>
#import <React-RCTFabric/React/RCTLegacyViewManagerInteropComponentView.h>

// Inside didFinishLaunchingWithOptions, before return:
[RCTLegacyViewManagerInteropComponentView supportLegacyViewManagerWithName:@"OmiLocalCameraView"];
[RCTLegacyViewManagerInteropComponentView supportLegacyViewManagerWithName:@"OmiRemoteCameraView"];
```

> **Important:** Bridgeless mode is **not yet supported** for video call views. If you use New Architecture, keep bridge mode enabled (do **not** add `bridgelessEnabled` returning `YES`).

Then run `cd ios && pod install`.

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                     React Native App                        │
│                                                             │
│   import { startCall, omiEmitter } from 'omikit-plugin'     │
└──────────────────────────┬──────────────────────────────────┘
                           │
              ┌────────────▼────────────┐
              │   Architecture Bridge   │
              │                         │
              │  TurboModule? ──► JSI   │  (New Arch: direct C++ calls)
              │       │                 │
              │       └──► NativeModule │  (Old Arch: JSON bridge)
              └────────────┬────────────┘
                           │
          ┌────────────────┼────────────────┐
          │                                 │
   ┌──────▼──────┐                  ┌───────▼──────┐
   │   Android   │                  │     iOS      │
   │             │                  │              │
   │ OmikitPlugin│                  │ OmikitPlugin │
   │  Module.kt  │                  │   .swift     │
   │      │      │                  │      │       │
   │      ▼      │                  │      ▼       │
   │  OMIKIT SDK │                  │  OmiKit SDK  │
   │  (v2.6.5)   │                  │  (v1.11.4)  │
   │      │      │                  │      │       │
   │      ▼      │                  │      ▼       │
   │  SIP Stack  │                  │  SIP Stack   │
   │  (OMSIP)    │                  │  (OMSIP)     │
   └─────────────┘                  └──────────────┘
```

---

## Quick Start

```typescript
import {
  startServices,
  initCallWithUserPassword,
  startCall,
  joinCall,
  endCall,
  omiEmitter,
  OmiCallEvent,
  OmiCallState,
} from 'omikit-plugin';

// Step 1: Start SDK services
// ⚠️ Call ONCE on app launch (e.g., in App.tsx / index.js / useEffect in root component)
// Do NOT call this multiple times — it initializes native audio and event listeners.
await startServices();

// Step 2: Login with SIP credentials
const loginResult = await initCallWithUserPassword({
  userName: 'sip_user',
  password: 'sip_password',
  realm: 'your_realm',
  host: '',              // SIP proxy, defaults to vh.omicrm.com
  isVideo: false,
  fcmToken: 'your_fcm_token',
  projectId: 'your_project_id', // firebase project id
});

// Step 3: Listen to call events
const subscription = omiEmitter.addListener(
  OmiCallEvent.onCallStateChanged,
  (data) => {
    console.log('Call state:', data.status);

    switch (data.status) {
      case OmiCallState.incoming:
        // Show incoming call UI
        // data.callerNumber, data.isVideo
        break;
      case OmiCallState.confirmed:
        // Call connected — show active call UI
        break;
      case OmiCallState.disconnected:
        // Call ended
        // data.codeEndCall — SIP end code
        break;
    }
  }
);

// Step 4: Make outgoing call
const result = await startCall({
  phoneNumber: '0901234567',
  isVideo: false,
});

if (result.status === 8) {
  console.log('Call started, ID:', result._id);
}

// Step 5: Accept incoming call
await joinCall();

// Step 6: End call
await endCall();

// Cleanup on unmount
subscription.remove();
```

---

## Authentication

Two authentication methods are available. Each supports two login modes depending on who is using the app:

| Mode | `isSkipDevices` | Use Case | Capabilities |
|------|-----------------|----------|--------------|
| **Agent** (default) | `false` | Employees / call center agents | Can make outbound calls to any telecom number |
| **Customer** | `true` | End customers | Can only call the business hotline (no outbound to external numbers) |

### Option 1: Username + Password (SIP Credentials)

```typescript
await initCallWithUserPassword({
  userName: string,         // SIP username
  password: string,         // SIP password
  realm: string,            // SIP realm/domain
  host?: string,            // SIP proxy server (optional)
  isVideo: boolean,         // Enable video capability
  fcmToken: string,         // Firebase token for push notifications
  projectId: string,       // Firebase project ID 
  isSkipDevices?: boolean,  // true = Customer mode, false = Agent mode (default)
});
```

#### Agent Login (default)

For employees / call center agents who can make outbound calls to any phone number:

```typescript
await initCallWithUserPassword({
  userName: '100',
  password: 'sip_password',
  realm: 'your_realm',
  host: '',
  isVideo: false,
  fcmToken: fcmToken,
  // isSkipDevices defaults to false — Agent mode
});
```

#### Customer Login

For end customers who can only call the business hotline — no outbound dialing to external telecom numbers, no assigned phone number:

```typescript
await initCallWithUserPassword({
  userName: '200',
  password: 'sip_password',
  realm: 'your_realm',
  host: '',
  isVideo: false,
  fcmToken: fcmToken,
  isSkipDevices: true,  // Customer mode — skip device registration
});
```

### Option 2: API Key

```typescript
await initCallWithApiKey({
  fullName: string,    // Display name
  usrUuid: string,     // User UUID from OMICALL
  apiKey: string,      // API key from OMICALL dashboard
  isVideo: boolean,    // Enable video capability
  phone: string,       // Phone number
  fcmToken: string,    // Firebase token for push notifications
  projectId?: string,  // OMICALL project ID (optional)
});
```

### Option 3: App-to-App API (v4.0+)

Starting from **v4.0**, customers using the **App-to-App** service must call the OMICALL API to provision SIP extensions before initializing the SDK. The API returns SIP credentials that you pass to `initCallWithUserPassword()` with `isSkipDevices: true`.

> For full API documentation (endpoints, request/response formats), see the [API Integration Guide](./docs/api-integration-guide.md).

**Quick flow:**

```
Your Backend                    OMICALL API                 Mobile App (SDK)
     │                              │                            │
     │  1. POST .../init            │                            │
     ├─────────────────────────────►│                            │
     │  {domain, extension,         │                            │
     │   password, proxy}           │                            │
     │◄─────────────────────────────┤                            │
     │                              │                            │
     │  2. Return credentials       │                            │
     ├──────────────────────────────────────────────────────────►│
     │                              │   3. startServices()       │
     │                              │   4. initCallWithUserPassword
     │                              │      (isSkipDevices: true) │
     │                              │                            │
```

```typescript
// After getting credentials from your backend:
await startServices();

await initCallWithUserPassword({
  userName: credentials.extension,     // from API response
  password: credentials.password,      // from API response
  realm: credentials.domain,           // from API response
  host: credentials.outboundProxy,     // from API response
  isVideo: false,
  fcmToken: 'your-fcm-token',
  isSkipDevices: true,                 // Required for App-to-App
});
```

> **Important:**
> - Call the OMICALL API from your **backend server** only — never expose the Bearer token in client-side code.
> - You **must** call the [Logout API](./docs/api-integration-guide.md#5-logout) before switching users. Otherwise, both devices using the same SIP extension will receive incoming calls simultaneously.
> - Use getter functions (`getProjectId()`, `getAppId()`, `getDeviceId()`, `getFcmToken()`, `getVoipToken()`) to retrieve device params for the [Add Device](./docs/api-integration-guide.md#4-add-device) and Logout APIs.

---

## Call Flows

### Outgoing Call Flow

```
 ┌──────────┐          ┌──────────┐          ┌──────────┐
 │  JS App  │          │  Native  │          │ SIP/PBX  │
 └────┬─────┘          └────┬─────┘          └────┬─────┘
      │                     │                     │
      │  startCall()        │                     │
      ├────────────────────►│                     │
      │                     │  SIP INVITE         │
      │                     ├────────────────────►│
      │                     │                     │
      │  calling (1)        │  180 Ringing        │
      │◄────────────────────┤◄────────────────────┤
      │                     │                     │
      │  early (3)          │  183 Progress       │
      │◄────────────────────┤◄────────────────────┤
      │                     │                     │
      │  connecting (4)     │  200 OK             │
      │◄────────────────────┤◄────────────────────┤
      │                     │                     │
      │  confirmed (5)      │  ACK                │
      │◄────────────────────┤────────────────────►│
      │                     │                     │
      │     ══════ Active Call (RTP audio/video) ══════
      │                     │                     │
      │  endCall()          │                     │
      ├────────────────────►│  BYE                │
      │                     ├────────────────────►│
      │  disconnected (6)   │  200 OK             │
      │◄────────────────────┤◄────────────────────┤
      │                     │                     │
```

### Incoming Call — App in Foreground

```
 ┌──────────┐          ┌──────────┐          ┌──────────┐
 │  JS App  │          │  Native  │          │ SIP/PBX  │
 └────┬─────┘          └────┬─────┘          └────┬─────┘
      │                     │                     │
      │                     │  SIP INVITE         │
      │                     │◄────────────────────┤
      │                     │  180 Ringing        │
      │                     ├────────────────────►│
      │                     │                     │
      │  incoming (2)       │                     │
      │◄────────────────────┤  (event emitted)    │
      │                     │                     │
      │  ┌──────────────┐   │                     │
      │  │ Show Call UI │   │                     │
      │  │[Accept][Deny]│   │                     │
      │  └──────────────┘   │                     │
      │                     │                     │
      │  joinCall()         │                     │
      ├────────────────────►│  200 OK             │
      │                     ├────────────────────►│
      │  confirmed (5)      │  ACK                │
      │◄────────────────────┤◄────────────────────┤
      │                     │                     │
      │     ══════ Active Call (RTP audio/video) ══════
      │                     │                     │
```

### Incoming Call — App in Background / Killed

```
 ┌──────────┐    ┌──────────┐    ┌──────────┐    ┌──────────┐
 │  JS App  │    │  Native  │    │Push Svc  │    │ SIP/PBX  │
 └────┬─────┘    └────┬─────┘    └────┬─────┘    └────┬─────┘
      │               │               │               │
      │               │               │  Push Notify  │
      │               │               │◄──────────────┤
      │               │               │               │

  ┌───────────────── iOS (VoIP Push) ───────────────────┐
  │   │               │               │               │ │
  │   │               │  PushKit VoIP │               │ │
  │   │               │◄──────────────┤               │ │
  │   │               │               │               │ │
  │   │               │  Show CallKit │               │ │
  │   │               │  ┌──────────┐ │               │ │
  │   │               │  │ System   │ │               │ │
  │   │               │  │ Call UI  │ │               │ │
  │   │               │  │[Slide ►] │ │               │ │
  │   │               │  └──────────┘ │               │ │
  │   │               │               │               │ │
  │   │  App launched │               │               │ │
  │   │◄──────────────┤               │               │ │
  │   │  incoming (2) │               │               │ │
  │   │◄──────────────┤               │               │ │
  └─────────────────────────────────────────────────────┘

  ┌───────────────── Android (FCM) ─────────────────────┐
  │   │               │               │               │ │
  │   │               │  FCM Message  │               │ │
  │   │               │◄──────────────┤               │ │
  │   │               │               │               │ │
  │   │               │  Start Foreground Service     │ │
  │   │               │  ┌──────────────────────┐     │ │
  │   │               │  │ Full-screen Notif    │     │ │
  │   │               │  │ [Accept]  [Decline]  │     │ │
  │   │               │  └──────────────────────┘     │ │
  │   │               │               │               │ │
  │   │  App launched │               │               │ │
  │   │◄──────────────┤               │               │ │
  │   │  incoming (2) │               │               │ │
  │   │◄──────────────┤               │               │ │
  └─────────────────────────────────────────────────────┘

      │               │               │               │
      │  joinCall()   │               │               │
      ├──────────────►│  200 OK       │               │
      │               ├──────────────────────────────►│
      │  confirmed (5)│               │               │
      │◄──────────────┤               │               │
      │               │               │               │
```

### Missed Call Flow

```
 ┌──────────┐          ┌──────────┐          ┌──────────┐
 │  JS App  │          │  Native  │          │ SIP/PBX  │
 └────┬─────┘          └────┬─────┘          └────┬─────┘
      │                     │                     │
      │                     │  SIP INVITE         │
      │                     │◄────────────────────┤
      │  incoming (2)       │                     │
      │◄────────────────────┤                     │
      │                     │                     │
      │     (user ignores / timeout / caller hangs up)
      │                     │                     │
      │                     │  CANCEL             │
      │                     │◄────────────────────┤
      │  disconnected (6)   │  200 OK             │
      │◄────────────────────┤────────────────────►│
      │                     │                     │
      │                     │  Show Missed Call   │
      │                     │  Notification       │
      │                     │                     │
      │  (user taps notif)  │                     │
      │                     │                     │
      │  onClickMissedCall  │                     │
      │◄────────────────────┤                     │
      │                     │                     │
```

### Call Transfer Flow

```
 ┌──────────┐          ┌──────────┐          ┌──────────┐
 │  JS App  │          │  Native  │          │ SIP/PBX  │
 └────┬─────┘          └────┬─────┘          └────┬─────┘
      │                     │                     │
      │     ══════ Active Call with Party A ══════
      │                     │                     │
      │  transferCall(B)    │                     │
      ├────────────────────►│  SIP REFER → B      │
      │                     ├────────────────────►│
      │                     │                     │
      │                     │  202 Accepted       │
      │                     │◄────────────────────┤
      │                     │                     │
      │  disconnected (6)   │  BYE (from A)       │
      │◄────────────────────┤◄────────────────────┤
      │                     │                     │
      │     ══════ Party A now talks to B ══════
      │                     │                     │
```

### Reject / Drop Call Flow

```
 ┌──────────┐          ┌──────────┐          ┌──────────┐
 │  JS App  │          │  Native  │          │ SIP/PBX  │
 └────┬─────┘          └────┬─────┘          └────┬─────┘
      │                     │                     │
      │  incoming (2)       │  SIP INVITE         │
      │◄────────────────────┤◄────────────────────┤
      │                     │                     │
  ┌── rejectCall() ───┐                           │
  │ Decline this      │  486 Busy Here            │
  │ device only       ├─────────────────────────► │
  └───────────────────┘  (other devices ring)     │
      │                     │                     │
  ┌── dropCall() ─────┐                           │
  │ Decline + stop    │  603 Decline              │
  │ ALL devices       ├─────────────────────────► │
  └───────────────────┘  (PBX stops all ringing)  │
      │                     │                     │
```

---

## API Reference

### Service & Auth

| Function | Returns | Description |
|----------|---------|-------------|
| `startServices()` | `Promise<boolean>` | Initialize SDK. **Call once** on app launch (e.g., `App.tsx` or `index.js`). Do not call multiple times |
| `initCallWithUserPassword(data)` | `Promise<boolean>` | Login with SIP username/password. Since v4.4.0: updates the device for the current user, logs out first for another user ([details](#logging-in-again)) |
| `initCallWithApiKey(data)` | `Promise<boolean>` | Login with API key. Since v4.4.0: updates the device for the current user, logs out first for another user ([details](#logging-in-again)) |
| `logout()` | `Promise<boolean>` | Logout and unregister SIP |
| `logoutAndWait()` | `Promise<boolean>` | (v4.1.7+) Logout that **resolves only after** the SDK finishes the backend `devices/remove` HTTP call and clears local state. Not needed before a login: since v4.4.0 both login methods log a different user out first |

#### Logging in again

You can log in every time the app opens. Since v4.4.0:

- **Same user:** the device record is updated (`devices/add`) without removing it first, so the device keeps receiving calls meanwhile.
- **Do not call `logout()` before logging in the same user again.** It removes the device and makes the login slower.
- **Another user**, or a different `realm`, `host`, `projectId`, `apiKey` or `isSkipDevices`: the previous session is logged out first, for at most 3 seconds, then the new login runs. On Android this can take about 4 seconds, because the SDK restarts its SIP stack, so show a loading state.

#### Login during a call

Since v4.4.0 a login never drops a call that is ringing or in progress. It is safe to log in every time the app opens, including when an incoming call opened it:

- **Same user as the current session:** the promise resolves `true` at once, and the login is applied again after the call ends.
- **Another user, or the first login after updating the plugin:** the promise stays pending until the call ends, then the login runs. Do not block your call screen on it.
- **`logout()` / `logoutAndWait()` while a login is waiting:** the login is cancelled. `initCallWithApiKey` resolves `false`; `initCallWithUserPassword` rejects.

### Call Control

| Function | Returns | Description |
|----------|---------|-------------|
| `startCall({ phoneNumber, isVideo })` | `Promise<{ status, message, _id }>` | Initiate outgoing call |
| `startCallWithUuid({ usrUuid, isVideo })` | `Promise<boolean>` | Call by user UUID |
| `joinCall()` | `Promise<any>` | Accept incoming call |
| `endCall()` | `Promise<any>` | End active call (sends SIP BYE) |
| `rejectCall()` | `Promise<boolean>` | Reject on this device only (486) |
| `dropCall()` | `Promise<boolean>` | Reject + stop ringing on ALL devices (603) |
| `transferCall({ phoneNumber })` | `Promise<boolean>` | Blind transfer to another number |
| `getInitialCall()` | `Promise<any>` | Get pending call data on cold start |

### Media Control

| Function | Returns | Description |
|----------|---------|-------------|
| `toggleMute()` | `Promise<boolean\|null>` | Toggle microphone mute |
| `toggleSpeaker()` | `Promise<boolean>` | Toggle speakerphone |
| `toggleHold()` | `Promise<void>` | Toggle call hold |
| `onHold({ holdStatus })` | `Promise<boolean>` | Set hold state explicitly |
| `sendDTMF({ character })` | `Promise<boolean>` | Send DTMF tone (0-9, *, #) |
| `getAudio()` | `Promise<any>` | List available audio devices |
| `setAudio({ portType })` | `Promise<void>` | Set audio output device |
| `getCurrentAudio()` | `Promise<any>` | Get current audio device |

### Video Control

| Function | Returns | Description |
|----------|---------|-------------|
| `toggleOmiVideo()` | `Promise<boolean>` | Toggle video stream on/off |
| `switchOmiCamera()` | `Promise<boolean>` | Switch front/back camera |
| `registerVideoEvent()` | `Promise<boolean>` | Start receiving remote video frames |
| `removeVideoEvent()` | `Promise<boolean>` | Stop receiving remote video frames |

### User & Info

| Function | Returns | Description |
|----------|---------|-------------|
| `getCurrentUser()` | `Promise<any>` | Get logged-in user details |
| `getGuestUser()` | `Promise<any>` | Get guest/remote user details |
| `getUserInfo(phone)` | `Promise<any>` | Look up user by phone number |

### Getter Functions (v4.0.1+)

| Function | Returns | Description |
|----------|---------|-------------|
| `getProjectId()` | `Promise<string\|null>` | Current project ID |
| `getAppId()` | `Promise<string\|null>` | Current app ID. (v4.1.7+ Android) Sourced from `OmiClient.getAppId()` to match `getOmiDevices()` payload |
| `getDeviceId()` | `Promise<string\|null>` | Current device ID. (v4.1.7+ Android) Sourced from `OmiClient.getDeviceId()` to match `getOmiDevices()` payload |
| `getFcmToken()` | `Promise<string\|null>` | FCM push token |
| `getSipInfo()` | `Promise<string\|null>` | SIP info (`user@realm`) |
| `getVoipToken()` | `Promise<string\|null>` | VoIP token (iOS only) |

### On-Premise Endpoint Configuration (v4.1.8+) — Native Only

> For enterprise customers self-hosting OMI infrastructure. Override SDK default endpoints / SIP proxy / STUN / TURN with the customer's own hosts. Each field is **optional** — omit any field to keep the SDK default. Persisted natively across app relaunches.

**There is no JavaScript API for this feature.** Config must be set in `AppDelegate` (iOS) / `MainApplication` (Android), BEFORE React Native bootstraps. Setting from JS would race the SDK's first HTTP / SIP call (FCM token, push registration, VoIP push handler) and those requests would hit the default cloud endpoints. The native API persists the config so subsequent app launches are race-free.

#### iOS — `AppDelegate.m`

Add the call at the top of `didFinishLaunchingWithOptions:`, BEFORE the existing RN bootstrap and BEFORE any other Omi call:

```objc
#import <OmiKit/OmiKit.h>

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {

  [OmiClient setOnPremiseInfoWithMobileSdkHost:@"omisdk.your-domain.com"
                                callEventHost:@"call-event.your-domain.com"
                                publicApiHost:@"public.your-domain.com"
                                 pushInfoHost:@"push-info.your-domain.com"
                                  app2AppHost:@"app-2-app.your-domain.com"
                                logUploadHost:@"log-upload.your-domain.com"
                                     sipProxy:@"sig.your-domain.com:5222"
                                   stunServer:@"stun.your-domain.com:3478"
                                   turnServer:@"turn.your-domain.com:2222"
                                 turnUsername:@"your-turn-user"
                                 turnPassword:@"your-turn-pass"];

  // ... existing RN bootstrap (RCTAppDelegate / RCTReactNativeFactory)
}
```

To revert: `[OmiClient clearOnPremiseInfo];`

#### Android — `MainApplication.kt`

Add the call at the top of `onCreate()`, BEFORE `SoLoader.init` and RN init:

```kotlin
import vn.vihat.omicall.omisdk.OmiClient

class MainApplication : Application(), ReactApplication {
  override fun onCreate() {
    super.onCreate()

    OmiClient.setOnPremiseInfo(
      this,
      mobileSdkHost = "omisdk.your-domain.com",
      callEventHost = "call-event.your-domain.com",
      publicApiHost = "public.your-domain.com",
      pushInfoHost  = "push-info.your-domain.com",
      app2AppHost   = "app-2-app.your-domain.com",
      logUploadHost = "log-upload.your-domain.com",
      sipProxy      = "sig.your-domain.com:5222",
      stunServer    = "stun.your-domain.com:3478",
      turnServer    = "turn.your-domain.com:2222",
      turnUsername  = "your-turn-user",
      turnPassword  = "your-turn-pass",
    )

    SoLoader.init(this, false)
    // ... existing RN bootstrap
  }
}
```

To revert: `OmiClient.clearOnPremiseInfo(this)`.

#### Field Reference

**HTTP host groups** (SDK replaces scheme + host only; path + query preserved 100%):

| Field | Replaces |
|-------|----------|
| `mobileSdkHost` | `omisdk-v1*.omicrm.com` — devices, extensions, network info, ICE provider, rtp log |
| `callEventHost` | `call-event-v2*.omicrm.com` — call-action APIs |
| `publicApiHost` | `public-v1*.omicrm.com` — init call API |
| `pushInfoHost` | `push-info-v2*.omicrm.com` — has-answered |
| `app2AppHost` | `app-2-app*.omicrm.com` — agent/customer login |
| `logUploadHost` | `elastic-v2*.omicrm.com` — log upload |

**SIP / Media** (`"host:port"` format):

| Field | SDK default |
|-------|------------|
| `sipProxy` | `171.244.138.14:5222` |
| `stunServer` | `stun.omicrm.com:3478` |
| `turnServer` | `turn.omicrm.com:2222` |
| `turnUsername` | embedded credentials |
| `turnPassword` | embedded credentials |

#### Behavior Notes

- Config is **persisted** natively (iOS `NSUserDefaults` key `omicall/onpremise_config_v1`, Android `SharedPreferences` `omicall_onpremise`/`config_v1`) — no need to set on every app launch after the first.
- Priority: **HTTP** → on-premise > SDK default. **SIP / Media** → on-premise > dynamic API provider > SDK default.
- **Android DNS**: when on-premise is active, the SDK bypasses custom public DNS (`8.8.8.8` / `1.1.1.1`) and uses **system DNS** so internal hostnames resolve over the customer's private network / VPN. Applies to both OkHttp HTTP layer and PJSIP native.
- Empty strings, null, and missing fields are treated identically as "keep SDK default" for that field.
- Requires native SDK: iOS `OmiKit ≥ 1.11.25`, Android `OMICore ≥ 2.7.4`.
- Backward compatible: clients that do not call `setOnPremiseInfo` see byte-for-byte identical behavior to earlier versions.

### Backend Device Registration Check (v4.1.7+)

> Read-only diagnostics for verifying the local device record still exists on the OMI backend. Useful after app reinstall, account migration, or backend cleanup. The SDK **never** auto-logouts — your app decides the recovery action.

| Function | Returns | Description |
|----------|---------|-------------|
| `getOmiDevices()` | `Promise<OmiDeviceInfo[]>` | Fetch all devices registered on the OMI backend for the active SIP user. Empty array when not logged in / network error / parse error — never rejects |
| `isCurrentDeviceRegistered()` | `Promise<boolean>` | `true` if the local `deviceId` + `appId` is in the backend list. Returns `false` early when not logged in (no HTTP call) |
| `needsReLogin()` | `Promise<boolean>` | `true` when SIP user is set locally but the backend has no matching device (stale session — user must logout + login again) |
| `findSipNumberByDeviceId(devices, deviceId)` | `string \| null` | Pure JS helper. Returns the `sipNumber` for the given device ID in the array, or `null` if not found |

**`OmiDeviceInfo` shape (camelCase, normalized at JS layer):**

```typescript
type OmiDeviceInfo = {
  deviceId: string;
  token: string;
  deviceType: 'ios' | 'android' | string;
  voipToken: string;
  appId: string;
  createdTime: string;
  projectId: string;
  sipNumber: string;
};
```

**Recommended usage:**

```typescript
import {
  getOmiDevices,
  needsReLogin,
  findSipNumberByDeviceId,
  getDeviceId,
} from 'omikit-plugin';


// Or: verify the SIP account matches the one bound to this device
const devices = await getOmiDevices();
const myDeviceId = await getDeviceId();
const boundSip = findSipNumberByDeviceId(devices, myDeviceId ?? '');
if (boundSip !== expectedUsername) {
  // Log in again with the correct credentials.
  // initCallWithUserPassword() registers the device again.
}
```

**Notes:**

- Each call performs a fresh HTTP request — no caching. Call once after login / on foreground, not in tight loops.
- Requires native SDK: iOS `OmiKit ≥ 1.11.19`, Android `OMICore ≥ 2.6.21`.

### Notification Control

| Function | Returns | Description |
|----------|---------|-------------|
| `configPushNotification(data)` | `Promise<any>` | Configure push notification settings |
| `hideSystemNotificationSafely()` | `Promise<boolean>` | Hide notification without unregistering |
| `hideSystemNotificationOnly()` | `Promise<boolean>` | Hide notification only |
| `hideSystemNotificationAndUnregister(reason)` | `Promise<boolean>` | Hide + unregister with reason |

---

## Events

Use `omiEmitter` to listen for events emitted by the native SDK.

```typescript
import { omiEmitter, OmiCallEvent } from 'omikit-plugin';
```

### Event Reference

| Event | Payload | Description |
|-------|---------|-------------|
| `onCallStateChanged` | `{ status, callerNumber, isVideo, incoming, codeEndCall }` | Call lifecycle changes |
| `onMuted` | `boolean` | Microphone mute toggled |
| `onSpeaker` | `boolean` | Speaker toggled |
| `onHold` | `boolean` | Hold state changed |
| `onRemoteVideoReady` | — | Remote video stream is ready |
| `onClickMissedCall` | `{ callerNumber }` | User tapped missed call notification |
| `onSwitchboardAnswer` | `{ data }` | Switchboard answered |
| `onCallQuality` | `{ quality, stat }` | Call quality metrics (see [Quality & Diagnostics](#quality--diagnostics)) |
| `onAudioChange` | `{ data }` | Audio device changed |
| `onRequestPermissionAndroid` | `{ permissions }` | Permission request needed (Android only) |

### Usage Example

```typescript
import { omiEmitter, OmiCallEvent, OmiCallState } from 'omikit-plugin';

useEffect(() => {
  const subscriptions = [
    // Call state changes
    omiEmitter.addListener(OmiCallEvent.onCallStateChanged, (data) => {
      console.log('State:', data.status, 'Caller:', data.callerNumber);

      if (data.status === OmiCallState.incoming) {
        // Navigate to incoming call screen
      }
      if (data.status === OmiCallState.confirmed) {
        // Call connected
      }
      if (data.status === OmiCallState.disconnected) {
        // Call ended, check data.codeEndCall for reason
      }
    }),

    // Mute state
    omiEmitter.addListener(OmiCallEvent.onMuted, (isMuted) => {
      setMuted(isMuted);
    }),

    // Speaker state
    omiEmitter.addListener(OmiCallEvent.onSpeaker, (isOn) => {
      setSpeaker(isOn);
    }),

    // Missed call notification tapped
    omiEmitter.addListener(OmiCallEvent.onClickMissedCall, (data) => {
      // Navigate to call history or callback
    }),

    // Call quality & diagnostics
    omiEmitter.addListener(OmiCallEvent.onCallQuality, ({ quality, stat }) => {
      console.log('Quality level:', quality); // 0=Good, 1=Medium, 2=Bad
      if (stat) {
        console.log('MOS:', stat.mos, 'Jitter:', stat.jitter, 'Latency:', stat.latency);
      }
    }),
  ];

  return () => subscriptions.forEach(sub => sub.remove());
}, []);
```

---

## Enums

### OmiCallState

| Value | Name | Description |
|-------|------|-------------|
| 0 | `unknown` | Initial/unknown state |
| 1 | `calling` | Outgoing call initiated, waiting for response |
| 2 | `incoming` | Incoming call received |
| 3 | `early` | Early media (183 Session Progress) |
| 4 | `connecting` | 200 OK received, establishing media |
| 5 | `confirmed` | Call active, RTP media flowing |
| 6 | `disconnected` | Call ended |
| 7 | `hold` | Call on hold |

### OmiStartCallStatus

| Value | Name | Description |
|-------|------|-------------|
| 0 | `invalidUuid` | Invalid user UUID |
| 1 | `invalidPhoneNumber` | Invalid phone number format |
| 2 | `samePhoneNumber` | Calling your own number |
| 3 | `maxRetry` | Max retry attempts exceeded |
| 4 | `permissionDenied` | General permission denied |
| 450 | `permissionMicrophone` | Microphone permission needed |
| 451 | `permissionCamera` | Camera permission needed |
| 452 | `permissionOverlay` | Overlay permission needed |
| 5 | `couldNotFindEndpoint` | SIP endpoint not found |
| 6 | `accountRegisterFailed` | SIP registration failed |
| 7 | `startCallFailed` | Call initiation failed |
| 8 | `startCallSuccess` | Call started successfully (Android) |
| 407 | `startCallSuccessIOS` | Call started successfully (iOS) |
| 9 | `haveAnotherCall` | Another call is in progress |
| 10 | `accountTurnOffNumberInternal` | Internal number has been deactivated |
| 11 | `noNetwork` | No network connection available |

### OmiAudioType

| Value | Name | Description |
|-------|------|-------------|
| 0 | `receiver` | Phone earpiece |
| 1 | `speaker` | Speakerphone |
| 2 | `bluetooth` | Bluetooth device |
| 3 | `headphones` | Wired headphones |

### End Call Status Codes (`codeEndCall`)

When a call ends (state = `disconnected`), the `codeEndCall` field in the `onCallStateChanged` event payload contains the status code indicating why the call ended.

#### Standard SIP Codes

| Code | Description |
|------|-------------|
| 200 | Normal call ending |
| 408 | Call timeout — no answer |
| 480 | Temporarily unavailable |
| 486 | Busy (or call rejected via `rejectCall()`) |
| 487 | Call cancelled before being answered |
| 500 | Server error |
| 503 | Server unavailable |

#### OMICALL Extended Codes

| Code | Description |
|------|-------------|
| 600 | Call declined |
| 601 | Call ended by customer |
| 602 | Call answered / ended by another agent |
| 603 | Call declined (via `dropCall()` — stops ringing on ALL devices) |

#### Business Rule Codes (PBX)

| Code | Description |
|------|-------------|
| 850 | Exceeded concurrent call limit |
| 851 | Exceeded call limit |
| 852 | No service plan assigned — contact provider |
| 853 | Internal number has been deactivated |
| 854 | Number is in DNC (Do Not Call) list |
| 855 | Exceeded call limit for trial plan |
| 856 | Exceeded minute limit for trial plan |
| 857 | Number blocked in configuration |
| 858 | Unknown or unconfigured number prefix |
| 859 | No available number for Viettel direction — contact provider |
| 860 | No available number for Vinaphone direction — contact provider |
| 861 | No available number for Mobifone direction — contact provider |
| 862 | Number prefix temporarily locked for Viettel |
| 863 | Number prefix temporarily locked for Vinaphone |
| 864 | Number prefix temporarily locked for Mobifone |
| 865 | Advertising call outside allowed time window — try again later |

**Common scenarios:**

```
User hangs up normally           → 200
Caller cancels before answer     → 487
Callee rejects (this device)     → 486  (rejectCall)
Callee rejects (all devices)     → 603  (dropCall)
Callee busy on another call      → 486
No answer / timeout              → 408 or 480
Answered by another agent        → 602
Exceeded concurrent call limit   → 850
Number in DNC list               → 854
```

**Usage:**

```typescript
omiEmitter.addListener(OmiCallEvent.onCallStateChanged, (data) => {
  if (data.status === OmiCallState.disconnected) {
    const code = data.codeEndCall;

    if (code === 200) {
      console.log('Call ended normally');
    } else if (code === 487) {
      console.log('Call was cancelled');
    } else if (code === 602) {
      console.log('Call was answered by another agent');
    } else if (code >= 850 && code <= 865) {
      console.log('Business rule error:', code);
      // Show user-friendly message based on code
    } else {
      console.log('Call ended with code:', code);
    }
  }
});
```

---

## Video Calls

> **Important:** To use video calls, you must login with `isVideo: true` in `initCallWithUserPassword()`. This enables camera support during SIP registration.

### Prerequisites

```typescript
// Login with video support enabled
await initCallWithUserPassword({
  userName: 'sip_user',
  password: 'sip_password',
  realm: 'your_realm',
  isVideo: true,       // Required for video call support
  fcmToken: fcmToken,
});
```

### Video Components

```tsx
import {
  OmiLocalCameraView,   // Your camera preview
  OmiRemoteCameraView,  // Remote party's video
  registerVideoEvent,
  removeVideoEvent,
  refreshRemoteCamera,
  refreshLocalCamera,
  switchOmiCamera,
  toggleOmiVideo,
  setupVideoContainers, // iOS Fabric only
  setCameraConfig,      // iOS Fabric only
  omiEmitter,
  OmiCallEvent,
  OmiCallState,
} from 'omikit-plugin';
```

### Platform Differences

| Feature | Android | iOS (Old Arch) | iOS (New Arch / Fabric) |
|---------|---------|----------------|------------------------|
| Video rendering | JSX components | JSX components | Native window containers |
| Camera views | `<OmiRemoteCameraView>` in JSX | `<OmiRemoteCameraView>` in JSX | `setupVideoContainers()` from JS |
| Style control | React `style` props | React `style` props | `setCameraConfig()` from JS |
| Controls overlay | Overlay on video | Overlay on video | Below video (split layout) |

### Cross-Platform Video Call Example

Complete example supporting both Android and iOS (Old + New Architecture):

```tsx
import React, { useCallback, useEffect, useRef, useState } from 'react';
import { View, Text, TouchableOpacity, StyleSheet, Platform, Dimensions } from 'react-native';
import {
  OmiRemoteCameraView, OmiLocalCameraView,
  omiEmitter, OmiCallEvent, OmiCallState,
  registerVideoEvent, removeVideoEvent,
  refreshRemoteCamera, refreshLocalCamera,
  setupVideoContainers, setCameraConfig,
  switchOmiCamera, toggleOmiVideo, toggleMute, endCall,
} from 'omikit-plugin';

const { width: SW, height: SH } = Dimensions.get('window');

export const VideoCallScreen = ({ navigation, route }) => {
  const [isCallActive, setIsCallActive] = useState(false);
  const [isMuted, setIsMuted] = useState(false);
  const [cameraOn, setCameraOn] = useState(true);
  const hasNavigated = useRef(false);

  // iOS Fabric: configure native video container position/size
  const configureIOSVideo = useCallback(() => {
    setCameraConfig({
      target: 'remote',
      x: 0, y: 0, width: SW, height: SH * 0.65,
      scaleMode: 'fill', backgroundColor: '#000',
    });
    setCameraConfig({
      target: 'local',
      x: SW - 136, y: 60, width: 120, height: 180,
      borderRadius: 12, scaleMode: 'fill',
    });
  }, []);

  useEffect(() => {
    // iOS: register video events before call
    if (Platform.OS === 'ios') registerVideoEvent();

    const sub = omiEmitter.addListener(OmiCallEvent.onCallStateChanged, (data) => {
      const { status } = data;

      if (status === OmiCallState.confirmed) {
        setIsCallActive(true);

        if (Platform.OS === 'android') {
          // Android: connect video feeds to TextureView surfaces
          refreshRemoteCamera();
          refreshLocalCamera();
        } else {
          // iOS Fabric: create native window containers + connect SDK
          setupVideoContainers().then(() => configureIOSVideo());
        }
      }

      if ((status === OmiCallState.disconnected || status === 6) && !hasNavigated.current) {
        hasNavigated.current = true;
        // iOS: hide native containers before navigating
        if (Platform.OS === 'ios') {
          setCameraConfig({ target: 'remote', hidden: true });
          setCameraConfig({ target: 'local', hidden: true });
        }
        setTimeout(() => {
          navigation.reset({ index: 0, routes: [{ name: 'Home' }] });
        }, 100);
      }
    });

    return () => {
      sub.remove();
      if (Platform.OS === 'ios') removeVideoEvent();
    };
  }, [navigation, configureIOSVideo]);

  const handleEndCall = useCallback(() => {
    if (hasNavigated.current) return;
    hasNavigated.current = true;
    if (Platform.OS === 'ios') {
      setCameraConfig({ target: 'remote', hidden: true });
      setCameraConfig({ target: 'local', hidden: true });
    }
    endCall();
    setTimeout(() => {
      navigation.reset({ index: 0, routes: [{ name: 'Home' }] });
    }, 1000);
  }, [navigation]);

  return (
    <View style={styles.container}>
      {/* ============ VIDEO AREA ============ */}

      {/* Android: camera views via JSX — controls can overlay on top */}
      {Platform.OS === 'android' && isCallActive && (
        <>
          <OmiRemoteCameraView style={StyleSheet.absoluteFillObject} />
          <OmiLocalCameraView style={styles.localPiP} />
        </>
      )}

      {/* iOS Fabric: native video renders on window (top ~65%).
          React controls render below video area. */}

      {/* ============ CONTROLS AREA ============ */}

      {/* Spacer — pushes controls to bottom */}
      <View style={{ flex: 1 }} />

      {/* Controls panel */}
      {isCallActive && (
        <View style={styles.controls}>
          <TouchableOpacity onPress={() => { toggleMute(); setIsMuted(m => !m); }}>
            <Text style={styles.btn}>{isMuted ? 'Unmute' : 'Mute'}</Text>
          </TouchableOpacity>
          <TouchableOpacity onPress={() => { toggleOmiVideo(); setCameraOn(c => !c); }}>
            <Text style={styles.btn}>{cameraOn ? 'Cam Off' : 'Cam On'}</Text>
          </TouchableOpacity>
          <TouchableOpacity onPress={switchOmiCamera}>
            <Text style={styles.btn}>Flip</Text>
          </TouchableOpacity>
          <TouchableOpacity onPress={handleEndCall}>
            <Text style={[styles.btn, { backgroundColor: 'red' }]}>End</Text>
          </TouchableOpacity>
        </View>
      )}

      {/* Answer/Reject for incoming calls */}
      {!isCallActive && (
        <View style={styles.controls}>
          <TouchableOpacity onPress={handleEndCall}>
            <Text style={[styles.btn, { backgroundColor: 'red' }]}>Reject</Text>
          </TouchableOpacity>
        </View>
      )}
    </View>
  );
};

const styles = StyleSheet.create({
  container: { flex: 1, backgroundColor: '#1E3050' },
  localPiP: {
    position: 'absolute', top: 60, right: 16,
    width: 120, height: 180, borderRadius: 12, overflow: 'hidden', zIndex: 10,
  },
  controls: {
    flexDirection: 'row', justifyContent: 'space-evenly',
    paddingVertical: 20, paddingHorizontal: 16,
    backgroundColor: 'rgba(0,0,0,0.5)', borderTopLeftRadius: 24, borderTopRightRadius: 24,
    paddingBottom: 40,
  },
  btn: {
    color: '#fff', fontSize: 14, paddingVertical: 12, paddingHorizontal: 16,
    backgroundColor: 'rgba(255,255,255,0.2)', borderRadius: 24, overflow: 'hidden',
  },
});
```

> **Key differences per platform:**
> - **Android**: `<OmiRemoteCameraView>` + `<OmiLocalCameraView>` render in JSX. Call `refreshRemoteCamera()` + `refreshLocalCamera()` when confirmed. Controls overlay on video.
> - **iOS (Old Arch)**: Same as Android — JSX camera views work normally.
> - **iOS (New Arch/Fabric)**: `RCTViewManager.view()` not called. Use `setupVideoContainers()` to create native window containers, then `setCameraConfig()` to adjust position/style. Controls render below video (split layout).
> - **Disconnect**: On iOS, call `setCameraConfig({ target: 'remote', hidden: true })` before navigating to prevent stale video overlay. Use `setTimeout` for navigation — native event callback may block immediate navigation.
> - **End call**: Use `navigation.reset()` instead of `goBack()` to clear stacked screens. Guard with `useRef` to prevent multiple navigations.

### `setCameraConfig()` — iOS Fabric Only

Control native video container style from JS:

```typescript
setCameraConfig({
  target: 'local' | 'remote',
  x?: number,              // X position
  y?: number,              // Y position
  width?: number,          // View width
  height?: number,         // View height
  borderRadius?: number,   // Corner radius
  borderWidth?: number,    // Border width
  borderColor?: string,    // Hex color (#RRGGBB or #RRGGBBAA)
  backgroundColor?: string,
  opacity?: number,        // 0.0 - 1.0
  hidden?: boolean,        // Show/hide
  scaleMode?: 'fill' | 'fit' | 'stretch',
});
```

### Video API Reference

| Function | Description | Platform |
|----------|-------------|----------|
| `registerVideoEvent()` | Register for video notifications | iOS only |
| `removeVideoEvent()` | Cleanup video notifications | iOS only |
| `refreshRemoteCamera()` | Connect remote video feed to surface | Both |
| `refreshLocalCamera()` | Connect local camera feed to surface | Both |
| `switchOmiCamera()` | Switch front/back camera | Both |
| `toggleOmiVideo()` | Toggle camera on/off during call | Both |
| `setupVideoContainers()` | Create native video containers on window | iOS Fabric only |
| `setCameraConfig()` | Control video container style/position | iOS Fabric only |

### Known Limitations

- **iOS Fabric**: Controls cannot overlay on top of video (native window z-order). Use split layout — video top, controls bottom.
- **iOS Fabric**: Camera switch has ~3-6s delay (SDK Metal stabilization).
- **Android**: Must login with `isVideo: true` for camera to initialize. Without it, colorbar test pattern shows instead of camera.
- **Simulator**: Video calls require physical device on both platforms.

See [Known Issues](./docs/known-issues.md) for full details.

---

## Push Notifications

> **Setup Guide:** To configure VoIP (iOS) and FCM (Android) for receiving incoming calls, follow the detailed guide at [OMICall Mobile SDK Setup](https://omicrm.io/post/detail/mobile-sdk-post89?lng=vi&p=BrwVVWCLGM).

### Configuration

```typescript
// Call after startServices(), before or after login
await configPushNotification({
  // Your platform-specific push configuration
});
```

### How Push Works

#### iOS — VoIP Push (PushKit)

```
PBX ──► APNS ──► PushKit ──► App wakes up
                              ├── Report to CallKit
                              ├── Show system call UI
                              └── Register SIP & connect
```

- Uses PushKit VoIP push for reliable delivery even when app is killed
- CallKit provides native system call UI (slide to answer)
- No user-visible notification — CallKit handles the UI

#### Android — FCM

```
PBX ──► FCM ──► App receives data message
                 ├── Start foreground service
                 ├── Show full-screen notification
                 └── Register SIP & connect
```

- Uses FCM data message (not notification message)
- Foreground service keeps the app alive during the call
- Full-screen intent for lock screen call UI

---

## Permissions

Runtime permissions must be granted before making or receiving calls. We recommend using [`react-native-permissions`](https://github.com/zoontek/react-native-permissions) for a consistent cross-platform experience.

### Install

```bash
npm install react-native-permissions
# iOS
cd ios && pod install
```

### Android Runtime Permissions

```typescript
import { check, request, PERMISSIONS, RESULTS, Platform } from 'react-native-permissions';

async function requestCallPermissions(isVideo: boolean) {
  if (Platform.OS !== 'android') return true;

  // Voice call permissions
  const permissions = [
    PERMISSIONS.ANDROID.RECORD_AUDIO,
    PERMISSIONS.ANDROID.CALL_PHONE,
    PERMISSIONS.ANDROID.POST_NOTIFICATIONS, // Android 13+
  ];

  // Video call — add camera
  if (isVideo) {
    permissions.push(PERMISSIONS.ANDROID.CAMERA);
  }

  const results = await Promise.all(permissions.map((p) => request(p)));
  return results.every((r) => r === RESULTS.GRANTED);
}
```

### iOS Runtime Permissions

```typescript
import { request, PERMISSIONS, RESULTS, Platform } from 'react-native-permissions';

async function requestCallPermissions(isVideo: boolean) {
  if (Platform.OS !== 'ios') return true;

  const micResult = await request(PERMISSIONS.IOS.MICROPHONE);
  if (micResult !== RESULTS.GRANTED) return false;

  if (isVideo) {
    const camResult = await request(PERMISSIONS.IOS.CAMERA);
    if (camResult !== RESULTS.GRANTED) return false;
  }

  return true;
}
```

### Overlay Permission (Android only)

To show incoming call UI on lock screen, overlay permission is required:

```typescript
import { requestSystemAlertWindowPermission, openSystemAlertSetting } from 'omikit-plugin';

// Request overlay permission
await requestSystemAlertWindowPermission();

// Or open system settings directly
await openSystemAlertSetting();
```

### Permission Summary

| Permission | Platform | Required for |
|-----------|----------|--------------|
| Microphone (`RECORD_AUDIO`) | Android & iOS | All calls |
| Camera (`CAMERA`) | Android & iOS | Video calls only |
| Phone (`CALL_PHONE`) | Android | VoIP calls |
| Notification (`POST_NOTIFICATIONS`) | Android 13+ | Incoming call notifications |
| Overlay (`SYSTEM_ALERT_WINDOW`) | Android | Incoming call popup on lock screen |

> **Note:** On iOS, microphone and camera permissions are handled via `Info.plist` descriptions and system prompts. Overlay permission is not applicable on iOS.

---

## Quality & Diagnostics

The `onCallQuality` event provides real-time call quality metrics during an active call.

### Event Payload

```typescript
{
  quality: number;   // 0 = Good, 1 = Medium, 2 = Bad
  stat: {
    mos: number;         // Mean Opinion Score (1.0 – 5.0)
    jitter: number;      // Jitter in milliseconds
    latency: number;     // Round-trip latency in milliseconds
    packetLoss: number;  // Packet loss percentage (0 – 100)
    lcn?: number;        // Loss Connect Number (Android only)
  }
}
```

### MOS Score Thresholds

| MOS Range | Quality | Description |
|-----------|---------|-------------|
| ≥ 4.0 | Excellent | Clear, no perceptible issues |
| 3.5 – 4.0 | Good | Minor impairments, generally clear |
| 3.0 – 3.5 | Fair | Noticeable degradation |
| 2.0 – 3.0 | Poor | Significant degradation |
| < 2.0 | Bad | Nearly unusable |

### Network Freeze Detection

When `lcn` (Loss Connect Number) increases consecutively, it indicates potential network freeze — useful for showing a "weak network" warning in the UI.

### Usage Example

```typescript
import { omiEmitter, OmiCallEvent } from 'omikit-plugin';

omiEmitter.addListener(OmiCallEvent.onCallQuality, ({ quality, stat }) => {
  // quality: 0 = Good, 1 = Medium, 2 = Bad
  if (quality >= 2 && stat) {
    console.warn(
      `Poor call quality — MOS: ${stat.mos}, Jitter: ${stat.jitter}ms, ` +
      `Latency: ${stat.latency}ms, Loss: ${stat.packetLoss}%`
    );
    // Show weak network warning to user
  }
});
```

---

## Advanced Features

### Check Credentials Without Connecting

Validate credentials without establishing a SIP connection:

```typescript
const result = await checkCredentials({
  userName: 'sip_user',
  password: 'sip_password',
  realm: 'your_realm',
});
// result: { success: boolean, statusCode: number, message: string }
```

### Register With Options

Full control over registration behavior:

```typescript
const result = await registerWithOptions({
  // Registration options
});
// result: { success: boolean, statusCode: number, message: string }
```

### Keep-Alive

Monitor and maintain SIP connection:

```typescript
// Check current keep-alive status
const status = await getKeepAliveStatus();

// Manually trigger a keep-alive ping
await triggerKeepAlivePing();
```

### Cold Start Call Handling

When the user answers from the notification, the call can connect before your screens listen to `onCallStateChanged`, so that event is missed. Ask for the current call when the first screen after login opens, and each time the app comes back to the foreground:

```typescript
const isCallScreenOpen = useRef(false); // set it to false when the call screen closes

const openCurrentCall = useCallback(async () => {
  const call = await getInitialCall(); // no call: false on Android, null on iOS
  if (!call || isCallScreenOpen.current) return;

  isCallScreenOpen.current = true;
  navigation.navigate('CallScreen', {
    callerNumber: call.callerNumber,
    status: call.status, // OmiCallState.confirmed (5): already answered, show the active call
    isVideo: call.isVideo,
    isOutgoing: call.incoming === false, // `incoming` is Android only
  });
}, [navigation]);

useEffect(() => {
  openCurrentCall();
  const sub = AppState.addEventListener('change', (state) => {
    if (state === 'active') openCurrentCall();
  });
  return () => sub.remove();
}, [openCurrentCall]);
```

On Android `getInitialCall()` waits up to 4 seconds for a call before it returns `false`; do not block your UI on it.

---

## Troubleshooting

| Problem | Cause | Solution |
|---------|-------|----------|
| `LINKING_ERROR` on launch | Native module not linked | Run `pod install` (iOS) or rebuild the app |
| Login returns `false` | Wrong SIP credentials or network | Verify `userName`, `password`, `realm`, `host` |
| `accountRegisterFailed` (status 6) | SIP registration failed | Check `realm` and `host` params; verify network connectivity |
| No incoming calls | Push not configured | Ensure FCM (Android) / PushKit VoIP (iOS) is set up |
| No incoming calls on iOS (killed) | Missing Background Mode | Enable "Voice over IP" in Background Modes |
| Incoming call on Android — no UI | Missing overlay permission | Call `requestSystemAlertWindowPermission()` |
| `startCall` returns 450/451/452 | Missing runtime permissions | Call `requestPermissionsByCodes([code])` |
| No audio during call | Audio route issue | Check `getAudio()` and `setAudio()` |
| Video not showing (iOS) | Video event not registered | Call `registerVideoEvent()` before the call |
| Video shows colorbar (Android) | Login with `isVideo: false` | Login with `isVideo: true` to enable camera |
| Video black screen (Android) | Feed not connected | Ensure `refreshRemoteCamera()` + `refreshLocalCamera()` called on confirmed |
| iOS Fabric: controls hidden | Native video on UIWindow covers React | Use split layout — video top, controls bottom. See [Known Issues](./docs/known-issues.md) |
| NativeEventEmitter warning (iOS) | Old RN bridge issue | Upgrade to v4.0.x with New Architecture |
| `Invalid local URI` in logs | Empty proxy/host in login | Pass `host` parameter in `initCallWithUserPassword` |
| Build error with New Arch | Codegen not configured | Ensure `codegenConfig` exists in `package.json` |
| iOS Simulator build fails (arm64) | OmiKit binary does not include simulator slice | **iOS Simulator is not supported.** OmiKit SDK is device-only (`arm64` real device). Always build and test on a physical iOS device |
| Release build crashes / calls fail, debug is fine | `minifyEnabled true` and R8 stripped classes reached by name | Upgrade to **v4.2.7+** — rules ship with the plugin. See [Code Shrinking](#6-code-shrinking-r8--proguard) |
| `ClassCastException: java.lang.Class cannot be cast to java.lang.reflect.ParameterizedType` | R8 removed Retrofit's generic metadata, breaking every SDK API that returns `GeneralResponse<T>` (`getHasConfig`, `getOmiDevices`…) | Upgrade to **v4.2.7+** (Android SDK 2.8.17 fixes its own rules), or add the stopgap rules in [Code Shrinking](#6-code-shrinking-r8--proguard) |

---

## Documentation

More documentation in [`./docs/`](./docs/):

- [API Integration Guide (App-to-App)](./docs/api-integration-guide.md)
- [Known Issues & Limitations](./docs/known-issues.md)

## License

MIT — [ViHAT Group](https://github.com/VIHATTeam)
