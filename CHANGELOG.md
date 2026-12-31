# Changelog

All notable changes to this project will be documented in this file.

## 4.4.4 [31/12/2026]

Native SDK upgrade. No public API change; no app code change required.

- **[UPGRADE] Android `omi-sdk 2.9.12 → 2.9.13`.**
  - An incoming call no longer rings for 1–3 seconds and then ends with 503 when the app was in the background.
  - A call whose cancel message was lost no longer stays "ringing" for minutes or hours, which made the phone look busy. The SDK now ends it (480).
  - Android no longer freezes the app while a call is ringing.
  - A push that arrives while the previous connection is closing registers the phone again.
  - **[CHANGE] The phone unregisters from the switchboard 4–8 seconds after the app goes to the background without a call**, and registers again when the app is opened. In the background, calls arrive through the push only, so the app must log in with a valid FCM token. An app that logs in without a device registration (`isSkipDevices: true`) gets no calls while it is in the background, unless it runs its own foreground service.
- **[UPGRADE] iOS `OmiKit 1.12.10 → 1.12.11`.**
  - A slow or blocked STUN server no longer delays a call by up to 12.8 seconds or makes it fail; a call waits for it at most 1.5 seconds.
  - Fix: the app no longer freezes after a video call is answered from the lock screen or in the background.
  - Fix: possible crash or missing video when audio was ready before video.
  - Fix: the screen no longer freezes for 1–3 seconds when an outgoing video call starts on a slow network.

## 4.4.3 [30/12/2026]

iOS only. No public API change; no app code change required.

- **[UPGRADE] iOS `OmiKit 1.12.9 → 1.12.10`.** A second incoming call that is declined because another call is ringing now appears in the iPhone's Recents with the caller's number and name. It was listed without a number ("Unknown"). With phone masking on, the masked number is shown.

## 4.4.2 [30/12/2026]

- **[FIX] Android: `incoming` is now right for incoming calls** in `getInitialCall()`, and in the `connecting` and `confirmed` events when a push started the app. It was `false`, as for an outgoing call.
- **[DOCS] Opening the call screen after answering from the notification.** The call can connect before the app listens to `onCallStateChanged`; the README now shows how to open the call screen with `getInitialCall()`. The example app does the same.
- **[DOCS] Android: apps with `react-native-screens` must call `super.onCreate(null)` in `MainActivity`.** Otherwise an incoming call crashes the app after Android has killed it in the background. The example app had this mistake.
- **[DOCS] README: new section "Upgrading: Native Changes in Your App"**, listing what to check in `MainActivity`, `MainApplication`, `AppDelegate` and the Podfile.

## 4.4.1 [30/12/2026]

### Fix — plugin

- **[FIX] Android: the "Answer" button answers the call of the notification that was tapped**, also when several calls arrive close together. 4.4.0 ignored the tap when the call id of the SIP call was not the one from the push.
- **[FIX] Android: login waits for the SDK's second attempt.** On networks that block TCP, `omi-sdk` registers again over UDP; the login no longer fails after the first attempt.
- **[NEW] iOS: a missed-call notification for a call declined because another call was ringing.** It uses the same texts as other missed calls.
- **[FIX] iOS: no crash when a missed call has no caller number.**

### Upgrade — native SDK

No public API change on either platform; no app code change required.

- **[UPGRADE] iOS `OmiKit 1.12.8 → 1.12.9`.** A second incoming call that arrives while another one is ringing now rings before it is declined (180, then 486), so the switchboard records the ring time.
- **[UPGRADE] Android `omi-sdk 2.9.10 → 2.9.12`.**
  - Android 12+: incoming and ongoing call notifications use the system `CallStyle`; the ongoing one has an End button.
  - Answer and Decline act on the right call when several calls arrive close together.
  - The call notification disappears at once when the other side hangs up (it stayed about 4 seconds).
  - Changing network during a call no longer ends the call after 15 seconds.
  - When registration fails over TCP the SDK tries UDP, and the other way round, and remembers it per network for 24 hours. Apps that set a fixed transport are not affected.
  - A second push on a slow network no longer cancels the registration in progress.
  - Switching users no longer loses the new device record when `devices/remove` is slow.
  - Fewer false video quality warnings.
  - Call quality logs are sent with the id of their call. They were sent with an empty id, so the server could not link them to a call.
  - `transaction_id` is no longer null when a call ends after the app has cleared the call information.

## 4.4.0 [29/12/2026]

### Change — login updates the device for the same user, logs out first for another user

**Files:** `ios/CallProcess/SessionQueue.swift` (new), `ios/CallProcess/CallManager.swift`, `ios/Library/OmikitPlugin.swift`, `android/src/main/java/com/omikitplugin/OmikitPluginModule.kt`

No change to the JS parameters or return types of `initCallWithUserPassword` / `initCallWithApiKey`.

- **[CHANGE] Logging in again with the same user no longer removes the device first, on both platforms.** It only sends `devices/add`, which updates the record. Android used to send `devices/remove` before every login, so calls made between the two requests were lost, and a slow remove could delete the new record.
- **[CHANGE] Logging in with another user logs the previous one out first**, on iOS as on Android. A different `realm`, `host`, `projectId`, `apiKey` or `isSkipDevices` counts as another user, and so does the first login after updating the plugin. The promise resolves after the new login is applied. If the logout takes more than 3 seconds, the login goes ahead.
  - If a slow logout ends after the new login, OmiKit 1.12.7 keeps the new login and registers the device again.
  - `logout()`, `logoutAndWait()` and the two login methods run one at a time, in the order they were called.
- **[FIX] A login no longer drops a call, on both platforms.** Logging in while a call was ringing or in progress logged out first and could end that call.
  - Same user as the current session: the promise resolves `true` at once, and the login is applied again after the call.
  - Another user, or the first login after updating the plugin: the login waits for the call to end, and so does the promise.
  - A `logout()` made meanwhile cancels the waiting login: `initCallWithApiKey` resolves `false`, `initCallWithUserPassword` rejects (Android: `ERROR_INITIALIZATION_CANCELLED`, iOS: `INIT_FAILED`).
- **[FIX] iOS: login no longer blocks the main thread.** OmiKit's login waits for its HTTP requests (up to 30 seconds each on a bad network), and the plugin ran it on the main thread. During that time the UI froze and an incoming-call push could not be handled. The login now runs in the background.
- **[FIX] Android: overlapping logins no longer mix.** `initCallWithUserPassword` did not use the lock that `initCallWithApiKey` used, and the lock was lost on a JS reload. A second login now waits for the first one to finish.
- **[FIX] Android: the 3-second logout limit now works.** The SDK could hold the login for up to 5 seconds while the SIP service stopped. A login with no previous session no longer waits 3 seconds for nothing.
- **[FIX] Android: the "Answer" button of the incoming-call notification now always answers.** The button opens the app, and the app's `MainActivity` had to pass that intent to the plugin. On the New Architecture the usual code for this found no React context, so the tap was lost, for example when the phone was locked and had to be unlocked first. The plugin now handles the intent itself; no app code is needed, and existing `MainActivity` code can stay.
- **[FIX] Android: a login or logout right after the app opened no longer crashes the app.** The SDK registers by itself at app start, and a logout while its SIP stack was still starting crashed in native code (`SipService.unregisterAccounts`, SIGSEGV). Every login used to log out first, so apps that log in at launch were exposed. The plugin now waits for the SDK to finish starting before it logs out.
- **[FIX] Android: login no longer hangs or fails when the SDK registers at the same time.** `omi-sdk` drops a registration result that repeats the previous one within 1 second, so a login made just after the app opened could wait 45 seconds for nothing. It could also report the 503 timeout of an earlier login. The plugin now reads every SIP registration result itself.
- **[FIX] Android: the login promise always settles, once.** If the SDK never reports a registration result, `initCallWithUserPassword` rejects with `ERROR_INITIALIZATION_TIMEOUT` and `initCallWithApiKey` resolves `false` after 45 seconds.
- **[FIX] Android: switching users no longer risks losing the new device record.** `omi-sdk` 2.9.10 sends `devices/remove` in the background, so the server could handle it after the `devices/add` of the new login. The plugin now sends `devices/add` once more after the new login is registered.

### Upgrade — native SDK

No public API change on either platform.

- **[BREAKING] iOS: the minimum version is now iOS 15.0** (was 13.0), required by OmiKit since 1.12.7. Set `platform :ios, '15.0'` or higher in the Podfile and the same iOS Deployment Target in the app. Apps that must support iOS 13 or 14 stay on 4.3.1.
- **[UPGRADE] iOS `OmiKit 1.12.5 → 1.12.8`.** OmiKit ships inside the plugin and is not taken from CocoaPods Trunk: remove any `pod 'OmiKit'` line from your Podfile.
  - Fix: an incoming call from a push no longer stays on "connecting" after it is answered, when the push arrives while the SDK is starting or just after the previous call.
  - Fix: a login right after a logout no longer loses the new account or its push registration.
  - Fix: after a reboot and before the first unlock, a logged-in phone no longer removes its own push token.
  - Fix: a video call made just after an audio call now has video. Remote video freezes are shorter.
  - `device_id` is now kept in the Keychain, so reinstalling the app updates the same device record. Upgrading keeps the current `device_id`.
  - A failed `devices/add` is retried in the background, up to 5 times over about 8 minutes. One login no longer sends the same request several times.
  - Fix: the SDK log file no longer loses lines or mixes up their order.
  - Fix: when an answered call has no audio because the sound device did not open, the SDK opens it again about 4 seconds after the call connects.
  - Login and API requests no longer wait 2–8 seconds before being sent (`getOmiDevices` measured at 0.05 s instead of 12.85 s).
  - SIP authentication values, media encryption keys, tokens and passwords are masked in logs. Release builds print only warnings and errors to the device console.
- **[UPGRADE] Android `omi-sdk 2.9.9 → 2.9.10`.**
  - Fixes: a push that arrives after the call was answered no longer rings or shows the incoming call screen again; the incoming call screen opened from the notification no longer misses the number or shows the previous caller.
  - Customer information and SIP authentication values are masked in logs.

## 4.3.1 [21/11/2026]

### Upgrade — native SDK

No public API change on either platform; no plugin or app code change required.

- **[UPGRADE] Android `omi-sdk 2.9.5 → 2.9.9`.**
  - Fixes: native crash when the TCP connection to the PBX fails; ANRs on answer / DNS lookup / service stop; incoming calls lost when they hit a stopping SIP stack (ghost ringing, answer does nothing); on Android 15+ the incoming call screen not showing while the app is in the background; double ringtone.
  - Connecting to the PBX no longer stalls ~38 s when the network blocks STUN.
  - Call log upload: an outgoing call no longer sends an empty `refId` (the log server rejected it with `invalidParams`), and a rejected upload is now reported as a failure instead of "sent successfully".
  - The telephony hardware feature is no longer required.
- **[UPGRADE] iOS `OmiKit 1.12.3 → 1.12.5`.**
  - Clearer push log entries; the full VoIP push payload is no longer printed to the console; the SDK log file is excluded from iCloud and computer backups.
  - Behaviour change, only for apps that call `[OmiClient setIsPartialPhoneNumber:YES]` natively (the plugin does not expose it): incoming calls now store the masked number as the CallKit handle, so iPhone Recents no longer leaks the real number. Calling back from Recents then dials the masked number, and iOS no longer matches the call to a saved contact. Calls with masking off are unchanged.

## 4.3.0 [04/11/2026]

### Upgrade — native SDK

No public API change on either platform; no plugin or app code change required.

- **[UPGRADE] iOS `OmiKit 1.11.29 → 1.12.3`.** Public headers only gain APIs (consult transfer, Picture-in-Picture, remote-connection state, `OMICall.pushPayload`, `setLogWhitelist`). Behaviour changes worth knowing:
  - Video calls show a remote-connection overlay ("reconnecting" / weak network) on the remote video by default.
  - `call_secs` keeps counting while the call is on hold.
  - Outgoing video is 540x960 on good networks.
  - Fixes: Opus stays at 48 kHz on mid-call re-INVITE (distorted, delayed audio); no audio after a Wi-Fi ↔ cellular switch on incoming calls; the SDK log is uploaded when a VoIP push rings without a call.
- **[UPGRADE] Android `omi-sdk 2.8.17 → 2.9.5`.** Calls survive network changes; fixes for lost uplink audio after a network switch, the SDK hanging up the active call when a second call arrives, the speaker on Android 12+ and with wired headsets, and stuck calls that blocked later incoming calls. Native crashes are now symbolicated on Crashlytics.

### New — iOS: OmiKit from Swift Package Manager

**Files:** `omikit-plugin.podspec`, `README.md`

- **[FEAT] `$OmikitUseSPM = true` in the Podfile (or `OMIKIT_USE_SPM=1`)** makes the pod take OmiKit from `https://github.com/VIHATTeam/OmiKit.git` (up to next minor from 1.12.3) through React Native's `spm_dependency` instead of the bundled `ios/Frameworks/OmiKit.xcframework`. CocoaPods with the bundled framework stays the default. Needs React Native 0.75+; older versions fall back to the bundled framework with a warning.
- **[FEAT] `pod install` links the OmiKit package into the app target as well.** `spm_dependency` only links it into the (static) plugin pod, and Xcode embeds a dynamic package framework only into targets that link it — without this the app built fine but crashed at launch with `dyld: Library not loaded: @rpath/OmiKit.framework/OmiKit`. Switching the flag off removes the package from the app project again. Verified on the example app (RN 0.76, New Architecture, iOS 26.5 simulator) in both modes: clean install, launch, JS bundle loaded, plugin module registered.
- **[CHORE] `scripts/update-omikit.sh [version]`** (default: latest tag) vendors the OmiKit xcframework, refuses a tag whose binary is not that version, updates the podspec and README version, and prints the OmiKit changelog since the previous version.

## 4.2.7 [15/09/2026]

### Upgrade — native SDK

- **[UPGRADE] Android `omi-sdk 2.7.9 → 2.8.17`.** 2.8.17 fixes the SDK breaking under R8: its `consumer-rules.pro` used to protect `com.omicrm.omisdk`, a package that does not exist (the real one is `vn.vihat.omicall.omisdk`), so with `minifyEnabled true` R8 stripped Retrofit's generic metadata and every API returning `GeneralResponse<T>` threw `ClassCastException: java.lang.Class cannot be cast to java.lang.reflect.ParameterizedType` (`getHasConfig`, `getOmiDevices`, `getAccountInfo`…). It also adds an `OmiListener.onMissedCall(...)` callback with an empty default body — no plugin change required.

### Fix — Android: the plugin now ships its own R8/ProGuard rules

**Files:** `android/consumer-rules.pro` (new), `android/build.gradle`, `proguard-rules-template.pro` (removed)

- **[FIX] Host apps with `minifyEnabled true` no longer need to copy any ProGuard rules.** The plugin carried `proguard-rules-template.pro` but never declared `consumerProguardFiles`, so nothing was applied automatically and R8 was free to rename the plugin's own classes. React Native resolves native modules and view managers by the name returned from `getName()`, and Expo autolinking loads `com.omikitplugin.expo.OmikitExpoPackage` by the string in `expo-module.config.json` — R8 cannot see either reference, so renaming them broke the app at runtime with no build warning. `android/consumer-rules.pro` now keeps `com.omikitplugin.**`, the RN base classes, bridge-crossing enums and native method names, and is wired through `consumerProguardFiles` so every consuming app inherits it. Verified by building the example app with `minifyEnabled true`: `OmikitPluginModule`, `OmikitPluginPackage`, `OmiClient`, `OmiListener`, `SipServiceCommand`, `retrofit2.Call` and `retrofit2.Response` all keep their names in `mapping.txt`.
- **[CHORE] Removed `proguard-rules-template.pro`.** It was never shipped in the npm package and nothing referenced it — apps had to copy it by hand. The rules it carried are now either applied automatically (`android/consumer-rules.pro`) or shipped by the OMI SDK itself.

### Fix — Android: four bridge methods rejected the arguments the JS API sends

**Files:** `android/src/main/java/com/omikitplugin/OmikitPluginModule.kt`

The TurboModule spec (`src/NativeOmikitPlugin.ts`) declares these methods as taking an
object, and the JS wrappers send one, but the Kotlin `@ReactMethod`s declared a plain
`String`/`Boolean`/`ReadableArray`. The bridge type-checks arguments, so every call threw
`Expected argument 0 of method "<name>" to be a <type>, but got an object` and the promise
rejected. iOS was unaffected — its bridge takes `id` and accepts both shapes. All four now
take a `ReadableMap` and read the documented key; an audit of all 59 spec methods against
the Kotlin and Objective-C bridges found no other mismatch.

- **[FIX] `getUserInfo(phone)`** — spec sends `{ phone }`; Kotlin took `phone: String`. Looking up a number always failed.
- **[FIX] `requestPermissionsByCodes(codes)`** — spec sends `{ codes: number[] }`; Kotlin took `codes: ReadableArray`. This one is Android-only (iOS resolves `true` immediately), so the permission-recovery flow for error codes 450/451/452 never worked.
- **[FIX] `checkAndRequestPermissions(isVideo)`** — spec sends `{ isVideo }`; Kotlin took `isVideo: Boolean`. Requesting mic/camera permission before a call always failed, which could surface as an unexplained call failure.
- **[FIX] `hideSystemNotificationAndUnregister(reason)`** — spec sends `{ reason }`; Kotlin took `reason: String`.

### Docs — R8 / code shrinking

**Files:** `README.md`

- **[DOCS] New "Code Shrinking (R8 / ProGuard)" section** under Android Setup: `minifyEnabled true` needs no configuration from 4.2.7 on, what the bundled rules protect and why, plus stopgap rules for apps still on an older version. Two Troubleshooting rows added for the symptoms this caused (release build fails while debug works; `ClassCastException ... ParameterizedType`).
- **[DOCS] Corrected the native SDK version table** — it still listed Android `2.7.4` / iOS `1.11.25`; now `2.8.17` / `1.11.29`, matching `android/build.gradle` and `omikit-plugin.podspec`.

## 4.2.6 [19/08/2026]

### Upgrade — native SDK

- **[UPGRADE] Android `omi-sdk 2.7.8 → 2.7.9`.**

### Fix — iOS: repeated `joinCall()` taps drop the call (PJ_EINVALIDOP)

**Files:** `ios/CallProcess/CallManager.swift`

- **[FIX] `joinCall()` is now idempotent per call — repeated taps no longer drop an answered call.** When the JS UI does not reflect the connected state in time (call-state events can reach JS out of order — e.g. `Confirmed(5)` arriving before `Connecting(4)` because the two transitions are ~30 ms apart and the RN event bridge is async), the user may tap *Answer* two or three times while the call is still `Early`/`Connecting`. Answering the same leg again makes OmiKit return `PJ_EINVALIDOP` and remove the call, so a working call is dropped. `joinCall()` now records the UUID it asked OmiKit to answer (`answeringCallUUID`) and ignores a second request for that same UUID until the call is confirmed or disconnects; it also refuses to re-answer a `Confirmed` call. The guard is cleared (UUID-matched) on this call's confirm/disconnect only — a different concurrent leg ending never drops the guard on the call still being answered. Fully backward-compatible: a normal single answer is unchanged, and `maxCall = 1` is unaffected.

## 4.2.5 [19/08/2026]

### Fix — iOS: `joinCall()` answers the wrong call when multiple calls exist

**Files:** `ios/CallProcess/CallManager.swift`

- **[FIX] `joinCall()` now answers the *ringing* call, not the active one.** Previously `joinCall()` used `getAvailableCall()`, which prefers the *confirmed* (already-talking) call via `getCurrentConfirmCall()`. With more than one concurrent call (`maxCall > 1`) — e.g. answering a second incoming call while on an active one, or a PBX hunt-group re-allocating the call after a decline — it would answer the wrong leg. New `getIncomingCall()` scans `getAllCalls()` for an `Incoming`/`Early`/`Connecting` incoming leg and answers that; it reads the call list fresh on every invocation, so a re-allocated call (new UUID) is answered correctly. Falls back to `getAvailableCall()` when no ringing call is found, so `maxCall = 1` behaves exactly as before (fully backward-compatible). `joinCall()` still takes no UUID — selection stays closed inside the plugin.

## 4.2.4 [18/08/2026]

### Upgrade — native SDK

- **[UPGRADE] Android `omi-sdk 2.7.7 → 2.7.8`.**

### Fix — Android

- **[FIX] `isUserBusy` default `false → true`** (Android `configPushNotification`) to match iOS (`CallManager.swift: isUserBusy ?? true`). The prior `false` sent SIP `603 Decline` when the app omitted `isUserBusy`, which in a PBX hunt-group / call-criteria terminates the fork instead of advancing to the next user; `true` sends `486 Busy Here` so the call routes on.

## 4.2.3 [29/07/2026]

### Upgrade — native SDK

- **[UPGRADE] iOS `OmiKit 1.11.26 → 1.11.29`.**
- **[UPGRADE] Android `omi-sdk 2.7.4 → 2.7.7`.**

## 4.2.2 [20/07/2026]

### Upgrade — native SDK

- **[UPGRADE] iOS `OmiKit 1.11.25 → 1.11.26`.**

### Fix — Expo iOS: OmiKit env/CallKit/PushKit never initialized on apps with many pods (calls fail with staging host)

**Files:** `ios/Library/OmikitPlugin.swift`, `ios/OmikitExpoAppDelegateBridge.m`

- **[FIX] Outbound calls fail on Expo iOS** with `START_CALL_FAIL` because the SDK talked to the staging host (`call-event-v2-stg.omicrm.com`) and timed out. Root cause: the Expo AppDelegate bridge registered its subscriber in Objective-C `+load`, which **races** with Expo's `didFinishLaunching` subscriber dispatch. On apps with many pods the subscriber registered too late, so `didFinishLaunching` never fired, `OmiClient.setEnviroment` / on-premise / CallKit / PushKit were never run, and OmiKit fell back to its default (staging) environment. Our example app happened to win the race, so the bug only reproduced on customer apps.
  - **Init moved to `OmikitPlugin.init()`** (the RN module), which runs deterministically when the RN bridge sets up — independent of dylib load order. It reads env / on-premise / callKitImage from Info.plist, calls `setOnPremiseInfo` → `setEnviroment`, and creates CallKit + PushKit. Idempotent (guarded) and Expo-only (`NSClassFromString("EXExpoAppDelegate")`), so bare RN CLI still inits in its own AppDelegate and is unaffected.
  - The bridge is kept only to forward remote-notification / missed-call-tap callbacks; it also sets `UNUserNotificationCenter.delegate` in `+load` (deterministic) and, if `didFinishLaunching` does reach it, re-triggers the idempotent bootstrap.
  - New log line `[OMI NATIVE] OmikitPlugin.init — bootstrap OmiKit (env=…)` confirms init ran (prints on every app, regardless of pod count).

### Docs — iOS + @react-native-firebase: use dynamic frameworks

**Files:** `README.md`

- **[DOCS] Firebase on iOS** — documented that apps combining omikit-plugin with `@react-native-firebase` should set `["expo-build-properties", { "ios": { "useFrameworks": "dynamic" } }]` (not `"static"`). Firebase v21 works with dynamic frameworks and OmiKit ships as a dynamic xcframework, so `dynamic` avoids the `GoogleUtilities does not define modules` and `Redefinition of module 'ReactCommon'` build errors that `"static"` triggers on New Architecture. Also declare `ios.googleServicesFile`.

### Backward compatibility

- React Native CLI (bare) is **not affected**: the OmiKit init change is Expo-only (guarded by `NSClassFromString("EXExpoAppDelegate")`), so bare RN CLI still inits in its own AppDelegate exactly as before. Verified: bare `example/` builds and runs unchanged.

## 4.2.0 [14/07/2026]

### Feature — Expo support (config plugin + native lifecycle hooks)

**Files:** `app.plugin.js`, `plugin/**`, `expo-module.config.json`, `ios/OmikitExpoAppDelegateBridge.m`, `android/src/expo/**`, `android/build.gradle`, `omikit-plugin.podspec`, `package.json`, `README.md`, `expo-example/**`

`omikit-plugin` now integrates on **Expo** (prebuild / dev-client / EAS Build) with **zero manual native edits** — just install the package and add the plugin to `app.json` `plugins`. React Native CLI (bare) keeps working exactly as before, unchanged. **Verified end-to-end (outbound + inbound calls) on real iOS (iPhone) and Android devices.**

- **[UPGRADE] Native SDK**: iOS `OmiKit 1.11.23 → 1.11.25`, Android `omi-sdk 2.7.0 → 2.7.4`.

- **[FEATURE] Expo config plugin** — automates all native setup during prebuild:
  - **iOS** (`withInfoPlist`): `NSMicrophoneUsageDescription`, `NSCameraUsageDescription` (only when `enableVideo`), `UIBackgroundModes` (`voip`, `remote-notification`, `fetch`), and config keys for the bridge to read. (`withEntitlementsPlist`): `aps-environment` (Push Notifications capability).
  - **Android** (`withAndroidManifest`): permissions (INTERNET, RECORD_AUDIO, POST_NOTIFICATIONS, FOREGROUND_SERVICE(+PHONE_CALL/MICROPHONE), SYSTEM_ALERT_WINDOW, USE_FULL_SCREEN_INTENT, CAMERA for video), removes FOREGROUND_SERVICE_CAMERA when audio-only, MainActivity attrs (`showWhenLocked`/`turnScreenOn`/`launchMode=singleTask`), incoming-call intent-filter, config meta-data. (`withProjectBuildGradle`): adds maven `jitpack.io` + **GitHub Packages** `maven.pkg.github.com/omicall/OMICall-SDK` with credentials read from `OMI_USER`/`OMI_TOKEN` (env var or gradle property — the token is never hardcoded).

- **[FEATURE] Plugin props** (`app.json`): `environment`, `enableVideo`, `userNameKey`, `maxCall`, `callKitImage`, `typePushVoip`, `microphonePermission`, `cameraPermission`, `apsEnvironment`, and `onPremise` (11 optional host/SIP/TURN fields). Defaults match the existing RN CLI setup.

- **[FEATURE] Native lifecycle hooks** — OmiKit runtime init runs automatically instead of injecting code into AppDelegate/MainActivity:
  - **iOS** `OmikitExpoAppDelegateBridge.m` (pure Objective-C, inside the pod): registers itself as an Expo AppDelegate subscriber at `+load` (via `EXExpoAppDelegate registerSubscriber:`, called entirely through the ObjC runtime `NSClassFromString`/`performSelector` so it needs no ExpoModulesCore header). Runs `setOnPremiseInfo` → `setEnviroment` → CallKit/PushKit setup, forwards `didRegisterForRemoteNotifications` (→ `setUserPushNotificationToken`), `didReceiveNotificationResponse` (→ `OmikitNotification.didRecieve`), `applicationWillTerminate` (→ `OMICloseCall`). Reads its config from Info.plist keys.
    - **Written in ObjC (not Swift)** so `+load` is reliably force-loaded from the static lib via the `-ObjC` linker flag — a Swift `@objc` class with only a `+load` gets dead-stripped from the binary. Guarded by `#if __has_include(<OmiKit/OmiKit.h>)`; on bare RN CLI (no Expo) `+load` finds `EXExpoAppDelegate` absent and no-ops.
  - **Android** `OmikitReactActivityLifecycleListener` + `OmikitExpoPackage` (source set `android/src/expo`, compiled only when `expo-modules-core` is present, `compileOnly`): wires `onResume`, `onNewIntent` → `handlePickupIntentEarly` + `onGetIntentFromNotification`. Expo autolinking discovers it via `expo-module.config.json` and registers it automatically (no runtime hack needed as on iOS).

- **[FIX] Removed podspec `EXCLUDED_ARCHS[simulator]=arm64`** — OmiKit ≥ 1.11.23 ships an `ios-arm64-simulator` slice. The exclusion previously forced x86_64/Rosetta builds on Apple Silicon and dropped `.o` files (including the bridge's `+load`) from the simulator binary. Also benefits RN CLI (native arm64 simulator builds, faster).

### Backward compatibility (RN CLI is NOT affected)

- 100% additive. The config plugin only runs when `app.json` lists `omikit-plugin` under `plugins` (Expo). Bare RN CLI never invokes it.
- The iOS bridge is guarded by `#if __has_include(<OmiKit/OmiKit.h>)` and its `+load` no-ops when Expo is absent. The Android source set is conditional (`compileOnly expo-modules-core`). Non-Expo builds compile normally.
- No changes to `src/`, the core podspec (only OmiKit version bump + EXCLUDED_ARCHS removal), or the `react-native (>=0.74.0)` peer dependency. `expo` is an optional peer dependency; `dependencies` is empty and `@expo/config-plugins` lives in devDependencies, so RN CLI consumers pull no extra deps.

### Notes

- **Android FCM**: required to receive inbound calls. Add `@react-native-firebase/app` + `/messaging` and declare `android.googleServicesFile` in `app.json` (see `expo-example`). iOS uses PushKit (handled by the bridge — no Firebase needed).
- **Android omi-sdk** is on GitHub Packages (private) — needs `OMI_TOKEN`. Set `OMI_USER`/`OMI_TOKEN` in the environment when building, or in `android/gradle.properties` (gitignored).
- **Kotlin version**: set `kotlinVersion` via `expo-build-properties` to match your React Native version (RN 0.76 → `1.9.24`) to avoid a Compose-compiler mismatch.
- On-premise `turnPassword` passed through `app.json` props is committed to git — prefer env / `app.config.js` or EAS secrets for production.
- Video on New Architecture requires bridge mode (not bridgeless).

### Dev tooling

- `plugin/` builds separately via `tsc` (not bob); `prepack` = `bob build && tsc --build plugin`.
- Snapshot tests: `yarn test:plugin` (20 tests — iOS Info.plist/entitlements, Android manifest/gradle, integration).
- `build.sh` verifies both the RN CLI and Expo example builds before tagging + publishing.

## 4.1.8 [08/06/2026]

### Feature — On-Premise Endpoint Configuration (iOS 1.11.23 / Android 2.7.0)

Enterprise customers can now route SDK traffic to their own on-premise infrastructure (HTTP backends, SIP proxy, STUN, TURN) without forking the SDK.

**This is a native-only API.** The plugin does NOT wrap this in a JavaScript bridge method, because the JS bridge cannot run before the SDK's first HTTP / SIP call. Calling from JS would race the SDK's internal init (FCM token registration, SIP register, push setup) and ANY native call that fires before JS bundle is ready would hit the default OMI cloud endpoints. The config must be set in `AppDelegate` (iOS) / `MainApplication` (Android) so it persists in native storage before any SDK code runs.

### Where to call

**iOS — `AppDelegate.m`** (BEFORE `[super application:didFinishLaunchingWithOptions:]` and before any RN setup):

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

  // ... existing RN bootstrap
}
```

**Android — `MainApplication.kt`** (in `onCreate`, BEFORE `SoLoader.init` / RN init):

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

To revert: `[OmiClient clearOnPremiseInfo]` (iOS) / `OmiClient.clearOnPremiseInfo(this)` (Android).

### Behavior

- **Persistence**: Config saved natively (iOS `NSUserDefaults` key `omicall/onpremise_config_v1`, Android `SharedPreferences` `omicall_onpremise`/`config_v1`) so it survives app relaunch. After first install, subsequent launches read the saved config directly — no race.
- **HTTP**: replaces scheme + host only; path + query preserved 100%.
- **Priority**:
  - HTTP: **on-premise > SDK hardcoded default**
  - SIP / Media: **on-premise > dynamic API provider > SDK hardcoded default**
- **DNS (Android)**: When on-premise active, the SDK bypasses custom public DNS (`8.8.8.8` / `1.1.1.1`) and uses **system DNS** so internal hostnames resolve over the customer's private network / VPN. Applies to BOTH OkHttp HTTP layer and PJSIP native.
- **Empty / null fields**: treated as "keep SDK default" — set only the fields the customer overrides.

### Why no JS API

A `setOnPremiseInfo()` JavaScript wrapper was considered and rejected for these reasons:

1. **First-launch race**: JS bundle load takes hundreds of ms. The native SDK can fire HTTP requests (FCM registration, push setup) before JS evaluates → those requests would hit the default cloud endpoints.
2. **VoIP push entry**: On iOS, VoIP push arrives at `PKPushRegistry` → native SDK code path, which never touches JS. Config must be in native storage by then.
3. **Re-init churn**: Setting config from JS every app launch is wasteful (write to NSUserDefaults / SharedPreferences each cold start) and visually confusing — the native API is `set once on first install, persists forever` semantics.

If client apps need to switch tenants at runtime, they should call the native API + restart the SDK process (`logoutAndWait` → `startServices`) — but this is rarely needed in practice.

### Backward compatibility

100% backward compatible. Apps that do NOT call `setOnPremiseInfo` see byte-for-byte identical behavior to previous versions — same default cloud endpoints, same SIP proxy, same STUN / TURN.

### Dependencies

- Upgrade OmiKit iOS SDK: `1.11.19` → `1.11.23` (also includes 1.11.20–1.11.22: CallKit display name override, Unicode handle fix, dual-UUID display name mirror, on-premise endpoint config)
- Upgrade OMICore Android SDK: `2.6.21` → `2.7.0` (also includes 2.6.22–2.6.27: incoming call full-screen, lazy native lib loading, ZCC display name update, duplicate CallSessionActivity dedup, RTP-dead watchdog, NetworkCallback leak fix, double-free / UAF guards, audio volume boost, ring popup auto-cancel, FCM `Infinity` crash guard)

---

## 4.1.7 [19/05/2026]

### Feature — Backend device registration check APIs (iOS 1.11.19 / Android 2.6.22)

**Files:** `ios/Library/OmikitPlugin.m`, `ios/Library/OmikitPlugin.swift`, `android/src/main/java/com/omikitplugin/OmikitPluginModule.kt`, `src/NativeOmikitPlugin.ts`, `src/omikit.tsx`, `src/types/index.d.ts`

- **[FEATURE] `getOmiDevices()`** — New public API that fetches the list of devices currently registered on the OMI backend for the active SIP user. Returns `Promise<OmiDeviceInfo[]>` with normalized camelCase shape per device: `deviceId`, `token`, `deviceType` (`"ios"` / `"android"`), `voipToken`, `appId`, `createdTime`, `projectId`, `sipNumber`. Returns empty array on logout, network failure, or parse error — never rejects. Use to verify the local device record was not lost on the backend (e.g. after reinstall or backend cleanup).
- **[FEATURE] `isCurrentDeviceRegistered()`** — Verifies whether the local `deviceId` + `appId` pair appears in `getOmiDevices()` payload. Returns `false` early when not logged in, avoiding unnecessary HTTP.
- **[FEATURE] `needsReLogin()`** — Convenience guard built on `isCurrentDeviceRegistered`. Returns `true` when a SIP user is set locally but no matching device exists on backend — i.e. the local session is stale and the user must logout + login again to re-register. Recommended call sites: app foreground, before critical operations.
- **[FEATURE] `findSipNumberByDeviceId(devices, deviceId)`** — Pure JS helper that returns the `sipNumber` for a given `deviceId` in the devices array (or `null` if not found). Useful for comparing the active SIP account against the local device entry.
- **[FEATURE] `logoutAndWait()`** — Callback-aware logout that resolves **only after** the SDK finishes the backend `devices/remove` HTTP call and clears local state. Eliminates race conditions when the next operation (e.g. `initCallWithUserPassword`) needs to issue `devices/add` immediately. iOS uses `OmiClient.logoutWithCompletion:`; Android uses `OmiClient.logout(onCompleted)` with the SDK's internal 5-second wait window.

### Feature — JS event emitter unified on `DeviceEventEmitter` (Old Arch + New Arch)

**Files:** `ios/Library/OmikitPlugin.swift`, `src/omikit.tsx`

**Root cause:** In React Native New Architecture / bridgeless mode, the codegen TurboModule wrapper does not forward `addListener` / `removeListeners` calls to the underlying `RCTEventEmitter` instance, so its internal `_listenerCount` stays at `0`. `super.sendEvent` then short-circuits with *"sending event with no listeners registered"* and silently drops every event reaching JS — breaking `onCallStateChanged`, `onMuted`, `onSpeaker`, `onHold`, `onCallQuality`, etc. The previous per-module `NativeEventEmitter(module)` JS-side wrapper also did not receive events that the native bridge routed through `RCTDeviceEventEmitter`.

**Fix (iOS):** `OmikitPlugin.swift` now overrides `addListener` / `removeListeners` / `sendEvent` with a 3-tier dispatch strategy:
1. **Tier 1** — `super.sendEvent` when JS listener count > 0 (uses RN-wired path for the active architecture; works on both Old & New Arch).
2. **Tier 2** — `bridge.enqueueJSCall("RCTDeviceEventEmitter", "emit", …)` for Old Arch / interop bridge fallback.
3. **Tier 3** — `callableJSModules.invokeModule(...)` for bridgeless / pure New Arch fallback.

A local `jsListenerCount` mirrors the listener state via overridden `addListener` / `removeListeners`, guaranteeing `startObserving` / `stopObserving` fire at the right boundaries even when the codegen wrapper does not forward to `super`.

**Fix (JS):** `omiEmitter` is now exported as the global `DeviceEventEmitter` on both platforms (iOS & Android, Old Arch & New Arch). This matches the native bridge's `RCTDeviceEventEmitter` dispatch — every event emitted natively is now observable in JS regardless of architecture.

### Improvement — `getDeviceId` / `getAppId` now match `getOmiDevices` payload (Android)

- **[CHANGE] Android `getDeviceId` / `getAppId`** now prefer the new SDK public APIs `OmiClient.getDeviceId()` / `OmiClient.getAppId()` (OmiSDK 2.6.21+) over `OmiClient.registrationInfo` cache. Guarantees the returned values match the `device_id` / `app_id` returned by `getOmiDevices()` so client code can match its own device entry without knowing the internal pattern (`Settings.Secure.ANDROID_ID` / `context.packageName`). Falls back to `registrationInfo` → direct OS lookup on older SDKs.

### Bug Fix (iOS): toggleMute bypasses CallKit — lock screen / banner never updates

**Files:** `ios/CallProcess/CallManager.swift`, `ios/Library/OmikitPlugin.swift`

**Root cause:** `CallManager.toggleMute()` called `call.toggleMute()` directly on the `OMICall` object, bypassing `OMISIPLib.callManager.toggleMute(for:completion:)`. Audio-level mute worked (OMISIP conference bridge connected/disconnected correctly) but CallKit was never notified via `CXSetMutedCallAction` → lock screen mic icon and native call banner always showed mic active. `sendMuteStatus()` and `resolve()` were also called immediately after the direct call, before OMISIP had finished the operation — `call.muted` could be read before it was flipped.

**Fix:**
- `CallManager.toggleMute()` now calls `omiLib.callManager.toggleMute(for:completion:)` — routes through `CXSetMutedCallAction` → CallKit updates native UI → `performSetMutedCallAction:` → OMISIP → `OMICallMediaStateChangedNotification`.
- `OmikitPlugin.toggleMute` moves `resolve()` and `sendMuteStatus()` inside the completion block — `call.muted` is authoritative at that point.
- `toggleMute` resolve/reject params now declared `@escaping` to allow capture inside async completion block.

### Developer Workflow

- **[ADD] `scripts/sync-to-example.sh`** — Syncs `lib/`, `src/`, `ios/`, `android/`, `*.podspec` from the plugin root into `example/node_modules/omikit-plugin/`. Bridges the gap from yarn `file:..` protocol (which copies instead of symlinking) so plugin changes are reflected in the example app without a full `yarn install`.
- **[ADD] npm scripts** in root `package.json`: `yarn sync`, `yarn dev:ios`, `yarn dev:android`, `yarn dev:metro` — sync + run example app in one command.

### Notes

- No caching implemented in this version — each `getOmiDevices` / `isCurrentDeviceRegistered` / `needsReLogin` call performs a fresh HTTP request. Recommended usage: call once after login or on app foreground, not in tight loops.
- These APIs are read-only diagnostics: the SDK never auto-logouts or auto-cleans up backend records. Client apps must decide the recovery action (typically: show alert → `logoutAndWait()` → prompt user to login again).
- On iOS, SDK device-list API is synchronous (blocking HTTP) — bridge wraps in background `DispatchQueue` to keep the JS thread responsive. On Android, the SDK API is `suspend fun` already — bridge uses `Dispatchers.IO`.
- Native side returns snake_case keys on both iOS & Android for backward compatibility with existing internal pipelines; the JS layer normalizes to camelCase via `normalizeDevice()` before returning to client code.

### Dependencies

- Upgrade OmiKit iOS SDK: `1.11.18` → `1.11.19`
- Upgrade OMICore Android SDK: `2.6.20` → `2.6.21`

---

## 4.1.7-mute [04/05/2026] _(superseded — merged into 4.1.7 above)_

### Bug Fix (iOS): toggleMute bypasses CallKit — lock screen / banner never updates

**Files:** `ios/CallProcess/CallManager.swift`, `ios/Library/OmikitPlugin.swift`

**Root cause:** `CallManager.toggleMute()` called `call.toggleMute()` directly on the `OMICall` object, bypassing `OMISIPLib.callManager.toggleMute(for:completion:)`. Audio-level mute worked (OMISIP conference bridge connected/disconnected correctly) but CallKit was never notified via `CXSetMutedCallAction` → lock screen mic icon and native call banner always showed mic active. `sendMuteStatus()` and `resolve()` were also called immediately after the direct call, before OMISIP had finished the operation — `call.muted` could be read before it was flipped.

**Fix:**
- `CallManager.toggleMute()` now calls `omiLib.callManager.toggleMute(for:completion:)` — routes through `CXSetMutedCallAction` → CallKit updates native UI → `performSetMutedCallAction:` → OMISIP → `OMICallMediaStateChangedNotification`.
- `OmikitPlugin.toggleMute` moves `resolve()` and `sendMuteStatus()` inside the completion block — `call.muted` is authoritative at that point.

---

## 4.1.6 [14/04/2026]

### Bug Fixes
- **Fix Android Kotlin 2.0 compile error (all versions)** — refactored `getCurrentUser`, `getGuestUser`, `getUserInfo` to use `val` return from `withContext` + shared `resolveUserResult()` helper, eliminating `if`-as-expression issue compatible with all Kotlin versions

## 4.1.5 [14/04/2026]

### Bug Fixes
- **Fix iOS `codeEndCall` intermittently missing** — `callDealloc` now extracts `OMINotificationEndCauseKey` from the `OMICallDealloc` notification (matching native app behavior) instead of relying on `call.lastStatus` which may not be set at disconnect time
- **Fix iOS `tempCallInfo` cleared too early** — `callStateChanged` no longer resets `tempCallInfo` after disconnect event; `callDealloc` retains and clears it after use, ensuring `codeEndCall` is always available regardless of notification order

## 4.1.4 [14/04/2026]

### Bug Fixes
- **Fix Android build error on Kotlin 2.0+** — `if` without `else` in `withContext` block caused `'if' must have both main and 'else' branches if used as an expression` compile error in `getCurrentUser`

### Dependencies
- Upgrade OMICore Android SDK: 2.6.8 → 2.6.9


## 4.1.3 [13/04/2026]

### Bug Fixes
- **Fix `getCurrentUser` returning `null`/`undefined`** — added debug logging on both iOS and Android to diagnose timing issues where `getCurrentUser` is called before SIP registration completes
- **Fix iOS `getCurrentUser` returning empty object `{}`** — now returns `nil` instead of `[:]` when user not found, so JS receives `undefined` instead of misleading empty object


## 4.1.2 [07/04/2026]

### New Architecture (React Native 0.76+)
- **Fix "supports new architecture: false" warning** — podspec now uses `install_modules_dependencies` (RN 0.71+ standard) instead of manual `ENV['RCT_NEW_ARCH_ENABLED']` check
- **iOS TurboModule declaration** — `OmikitPlugin` conforms to codegen-generated `NativeOmikitPluginSpec` protocol when `RCT_NEW_ARCH_ENABLED=1` via Swift extension
- **Android TurboReactPackage** — migrated `OmikitPluginPackage` from `ReactPackage` to `TurboReactPackage` with lazy module loading via `getModule()` + `getReactModuleInfoProvider()`
- Fully compatible with Old Architecture, New Architecture (interop layer), and bridgeless mode

### Bug Fixes
- **Fix `ClassCastException` on Android (Old Architecture)** — `getInitialCall` was declared as `fun getInitialCall(counter: Int, promise)` but JS passes `{ counter: N }` as a `ReadableMap`; refactored to accept `ReadableMap` and extract `counter` correctly
- **Fix ViewManager instance sharing** — `OmiLocalCameraView` / `OmiRemoteCameraView` are now guaranteed to be the same instance when registered as both NativeModule and ViewManager (prevents `NativeModules.OmiLocalCameraView.refresh()` from affecting a different object than the rendered view)

### Documentation
- Document `tools:node="remove"` for `WRITE_CALL_LOG` permission — users who do not want calls saved to device call history can opt out via `AndroidManifest.xml`

### TurboModule Spec
- Add missing iOS-only methods to `NativeOmikitPlugin.ts` spec: `setCameraConfig`, `setupVideoContainers`, `attachRemoteView`, `attachLocalView`
- Add missing exports to `omikit.tsx`: `getKeepAliveStatus`, `triggerKeepAlivePing`

### Dependencies
- Upgrade OMICore Android SDK: 2.6.5 → 2.6.8
- Upgrade OmiKit iOS SDK: 1.11.4 → 1.11.9

## 4.1.1 [26/03/2026]

### Video Call Optimization
- **Fix video delay 9-10 seconds** (Android → iOS/Web) — real-time video, HD quality
- **Fix switch camera failure** (`PJ_EINVAL` error)
- **Android video auto-scale** — remote video fills screen with correct aspect ratio for app-to-app and app-to-web calls
- **Android video borderRadius** — `OmiLocalCameraView` / `OmiRemoteCameraView` now respect `borderRadius`, `overflow: 'hidden'` from React style props via native `ViewOutlineProvider` + `clipToOutline`

### Expo / RN 0.81+ Compatibility
- **Fix `Unresolved reference: currentActivity`** on Expo 54+ / RN 0.81 bridgeless mode — replaced all direct `currentActivity` access (15+ call sites) with `safeActivity` helper that uses `reactApplicationContext?.currentActivity`
- **Fix `Unresolved reference: runOnUiThread`** — same root cause, `runOnUiThread` accessed via `safeActivity?.runOnUiThread`
- Fully compatible with Old Architecture (bridge), New Architecture (bridgeless), and Expo managed workflow

### iOS Video Call (Fabric / New Architecture)
- **Native window video rendering** for Fabric mode — video containers added to key window with `isUserInteractionEnabled = false` (touch passthrough)
- **Split layout**: remote video top, React controls bottom (Fabric limitation — legacy ViewManager `view()` not called in Fabric)
- **`setupVideoContainers()`** — native method to initialize video when call confirmed
- **`cleanupVideoContainers()`** — native method to remove video views on disconnect
- **`setCameraConfig()`** — native method to adjust remote/local camera position, size, borderRadius, borderColor, scaleMode from JS
- Old Architecture: `<OmiRemoteCameraView>` / `<OmiLocalCameraView>` in JSX works as before

### Example App Updates
- **Video call screen** — full rewrite with proper call state management, mute/speaker/camera toggle, switch camera, call timer, end call navigation
- **Dial call screen** — audio call with hold, transfer, DTMF support
- **Incoming call routing** — auto-detect audio vs video call, navigate to correct screen
- **Disconnect handling** — `cleanupVideoContainers()` on iOS before navigation to prevent ghost video layer

### TypeScript Definitions
- Add missing exports: `OmiLocalCameraView`, `OmiRemoteCameraView`, `setupVideoContainers`, `cleanupVideoContainers`, `setCameraConfig`
- Add `OmiCallState.disconnecting = 12`
- Update all function signatures with proper return types

### Dependencies
- Upgrade OMICore Android SDK: 2.6.4 → 2.6.5
- Upgrade OmiKit iOS SDK: 1.11.2 → 1.11.4

### CI/CD
- Fix `@types/react-native` resolution error — remove deprecated package (built-in since RN 0.76)
- Regenerate `yarn.lock` without stale entries


## 4.1.0 [19/03/2026]

### Video Call — Major Rewrite (iOS + Android)

**Architecture change (iOS)**: Migrated from `OMIVideoViewManager` (manual Metal view management) to `OMIVideoCallManager` (SDK-managed lifecycle).

- **Stable video rendering** — SDK manages Metal drawable pool, frame watchdog, and error recovery automatically
- **Background/foreground recovery** — video resumes automatically when app returns from background
- **Loading indicator** — SDK shows loading overlay while waiting for video frames
- **Camera switch guard** — prevents race conditions during front/back camera switch

**Android rename & unification**: Renamed all `FL*` prefixed video classes to `Omi*` to match iOS naming convention.

- **Unified naming** — Both platforms now use `OmiLocalCameraView` / `OmiRemoteCameraView`
- **Merged ViewManager + Module** — `refresh()` method now lives directly in ViewManager (matches iOS pattern), eliminating separate `*Module` classes
- **Fixed native module registration** — `getName()` now returns `"OmiLocalCameraView"` / `"OmiRemoteCameraView"` matching JS `requireNativeComponent()` and `NativeModules.*` expectations
- **Thread-safe refresh** — `refresh()` now dispatches to UI thread via `UiThreadUtil.runOnUiThread`

### File Changes (Internal Only — JS API Unchanged)

**iOS:**
| Old (internal) | New (internal) |
|---|---|
| `FLLocalCameraView.swift` / `.m` | `OmiLocalCameraViewManager.swift` / `OmiLocalCameraViewBridge.m` |
| `FLRemoteCameraView.swift` / `.m` | `OmiRemoteCameraViewManager.swift` / `OmiRemoteCameraViewBridge.m` |

**Android:**
| Old (4 files) | New (2 files) |
|---|---|
| `FLLocalCameraView.kt` + `FLLocalCameraModule.kt` | `OmiLocalCameraView.kt` (merged) |
| `FLRemoteCameraView.kt` + `FLRemoteCameraModule.kt` | `OmiRemoteCameraView.kt` (merged) |

### Improvements

- Removed dependency on `OMIVideoViewManager` (deprecated old API)
- Reduced view hierarchy: 2 views instead of 4 (iOS), 2 classes instead of 4 (Android)
- Async video setup — no longer blocks JS thread during call connection
- Camera views accept standard RN `style` props (borderRadius, borderWidth, etc.)
- BG→FG observer in `CallManager` calls `prepareForVideoDisplay()` automatically (iOS)
- Consistent `Omi` prefix across both platforms

### Bug Fixes

- Fixed video freeze when switching camera during active call (iOS)
- Fixed memory leak from unreleased Metal views on call disconnect (iOS)
- Fixed blank remote video on incoming call from background (iOS)
- **Fixed Android video views not rendering** — `getName()` mismatch (`FL*` vs `Omi*`) caused `requireNativeComponent` and `NativeModules` to fail silently
- **Fixed Android `refresh()` crash risk** — view layout ops now run on UI thread

### Dependencies

- OmiKit iOS SDK: 1.10.34 → 1.11.2
- OmiSIP framework: Updated with CADisplayLink Metal renderer

---

## 4.0.2 [17/03/2026]

### Bug Fixes — Android Native
- Fix build failure on RN 0.80+ / Kotlin 2.x / Gradle 8.14+ — removed `buildscript` block and `kotlin-bom:1.8.0` from library `build.gradle`
- Fix `currentActivity!!` NPE crash in `checkAndRequestPermissions`, `requestPermissionsByCodes`, `requestPermission` — replaced with null safety
- Fix `getBoolean()` crash when optional params omitted — added `hasKey()` guard (8 call sites)
- Fix `checkPermissionStatus` crash from `Arguments.makeNativeMap` with nested collections — use `WritableNativeMap`
- Fix `systemAlertWindow` / `openSystemAlertSetting` crash on pre-Marshmallow — added runtime API level guard
- Migrate deprecated `lintOptions` → `lint`, `dataBinding` syntax for AGP 8+

### Bug Fixes — JS
- Fix `omiEmitter` undefined crash in New Architecture bridgeless mode — safe module resolution with try-catch fallback chain
- Fix `requireNativeComponent` crash at import time in bridgeless mode — camera views (`OmiLocalCameraView`, `OmiRemoteCameraView`) now use lazy loading via Proxy
- Fix FCM token fetch failure blocking login — wrapped in try-catch with empty string fallback

### New Architecture Support
- `omikit.tsx`: TurboModule → NativeModules → fallback resolution, safe for bridge + bridgeless mode
- `omiEmitter`: `NativeEventEmitter(module)` → `NativeEventEmitter()` → `DeviceEventEmitter` fallback
- Tested on RN 0.80.3 (Kotlin 2.1.20, Gradle 8.14.1) — both Old and New Architecture

### Documentation
- Add API Integration Guide for App-to-App service (`docs/api-integration-guide.md`)
- README: Add App-to-App API section, `startServices()` usage note, VoIP/FCM setup link, Logout API warning
- Add CHANGELOG for v4.0.2

### Build & CI
- Add GitHub Actions workflow for Android build validation on `main-v2`
- Update `gradle.properties` defaults: compileSdk 33→35, Kotlin 1.8.20→2.0.21 (fallback only)

## 4.0.1 [09/03/2026]

### New Features
- Add getter functions: `getProjectId`, `getAppId`, `getDeviceId`, `getFcmToken`, `getSipInfo`, `getVoipToken` (iOS only)
- New Architecture support: TurboModule codegen spec with runtime auto-detection
- `getConstants()` method for exporting event constants to JavaScript
- Add `isSkipDevices` parameter to `initCallWithUserPassword` — set `true` for Customer mode (hotline only), `false` for Agent mode (full outbound)
- Full Quality & Diagnostics: `onCallQuality` event now returns `{ quality, stat: { mos, jitter, latency, packetLoss, lcn } }`
- Add `noNetwork` (11) and `accountTurnOffNumberInternal` (10) to `OmiStartCallStatus` enum

### Bug Fixes
- Fix iOS `getUserInfo` selector mismatch (typo `getUserInfor`)
- Fix NativeEventEmitter crash on iOS New Architecture
- Fix Android name collision between FLLocalCameraModule and FLLocalCameraView
- Fix null guard for `refreshLocalCamera` / `refreshRemoteCamera` on iOS
- Fix Android `networkHealth` only passing `quality` int — now passes full stat map (mos, jitter, latency, packetLoss, lcn)
- Fix iOS `updateNetworkHealth` only passing `quality` int — now passes full stat data (mos, jitter, latency, packetLoss)

### Improvements
- Runtime architecture detection - automatically uses TurboModule or NativeModule
- Enhanced TypeScript definitions with proper return types
- Codegen configuration in `package.json` for automatic native code generation
- iOS TurboModule conformance and constants export
- Android `getConstants()` for event name constants
- Comprehensive README rewrite with API reference, call flow diagrams, end-call status codes, and Quality & Diagnostics documentation

### Security
- Remove `example/android/gradle.properties` from git tracking

### Dependencies
- Update OMIKIT android to version 2.6.4
- Update OMIKIT iOS to version 1.10.34
- React Native peer dependency >= 0.74.0

## 4.0.0 [05/03/2026]

### New Architecture Support
- TurboModule codegen spec (`NativeOmikitPlugin.ts`) with runtime auto-detection
- Fabric component support via interop layer (backward compatible)
- Codegen configuration in `package.json` for automatic native code generation
- iOS TurboModule conformance and `getConstants()` export
- Android `getConstants()` for event name constants
- Runtime architecture detection - automatically uses TurboModule or NativeModule

### Bug Fixes
- Fix iOS `getUserInfo` selector mismatch (typo `getUserInfor`)
- Fix NativeEventEmitter crash on iOS New Architecture
- Fix Android name collision between FLLocalCameraModule and FLLocalCameraView
- Fix null guard for `refreshLocalCamera` / `refreshRemoteCamera` on iOS

### Improvements
- Enhanced TypeScript definitions with proper return types
- React Native peer dependency >= 0.74.0

### Security
- Remove `example/android/gradle.properties` from git tracking

## 3.3.29 [04/03/2026]
- Update OMIKIT android to version 2.5.17
- Update OMIKIT iOS to version 1.10.11
- Add getter functions: `getProjectId`, `getAppId`, `getDeviceId`, `getFcmToken`, `getSipInfo`, `getVoipToken` (iOS only)
- Support 16 Kb Policy of Google

## 3.3.27 [09/02/2025]
- Update OMIKIT android to version 2.5.17
- Update OMIKIT iOS to version 1.10.11
- Support 16 Kb Policy off Google

## 3.3.25 [17/10/2025]
- Update OMIKIT android to version 2.4.25
- Update OMIKIT iOS to version 1.8.53
- Add API check login devices
- Fix issues incoming call in android 15-16


## 3.3.24 [10/10/2025]
- Update OMIKIT android to version 2.4.16
- Fix 

## 3.3.22 [08/10/2025]
- Update OMIKIT android to version 2.4.15
- Update OMIKIT iOS to version 1.8.47


## 3.3.21 [02/10/2025]
- Update OMIKIT android to version 2.4.14
- Fix ARN android


## 3.3.20 [23/09/2025]
- Update OMIKIT android to version 2.4.6


## 3.3.19 [23/09/2025]
- Update OMIKIT android to version 2.4.3
- Support policy 16kb off CH Play


## 3.3.18 [23/09/2025]
- Update OMIKIT android to version 2.4.2
- Update OMIKIT iOS to version 1.8.45
- Improve performance app android sdk  

## 3.3.15 [18/09/2025]
- Remove func check permission off func initCallWithApiKey

## 3.3.14 [17/09/2025]
- Update OMIKIT android to version 2.3.94
- Fix crash SDK Android 
- Hot Fix crash when call func startCallWithUUID 

## 3.3.9 [16/09/2025]
- Update OMIKIT android to version 2.3.90
- Fix crash SDK Android 
- Hot Fix crash when call func startCallWithUUID 


## 3.3.7, 3.3.8 [18/08/2025]
- Update OMIKIT android to version 2.3.88
- Fix crash SDK Android 
- Add func required permission before login OMI

## 3.3.5 [15/08/2025]
- Update OMIKIT android to version 2.3.87
- Fix crash SDK Android 

## 3.3.4 [29/07/2025]
- Update OMIKIT android to version 2.3.84
- Fix crash SDK Android 


## 3.3.3 [29/07/2025]
- Update OMIKIT android to version 2.3.79

  

## 3.3.2 [28/07/2025]
- Update OMIKIT android to version 2.3.78
- Remove permission `camera` at foregroundType 
  

## 3.3.1 [26/07/2025]
- Update OMIKIT android to version 2.3.77
- Update targetSDK 35
  

## 3.2.93
- Update OMIKIT android to version 2.3.76
- Fix show missed call in android
  
## 3.2.92
- Update OMIKIT iOS to version 1.8.44
- Update OMIKIT android to version 2.3.75
- Add API check show missed call 
- Import quality call android

## 3.2.91
- Update OMIKIT iOS to version 1.8.42
- Fix missed transaction_id ở step early khi gọi ra


## 3.2.90
- Fix wrong name isAnswerCallcd a

## 3.2.89
- Update OMIKIT iOS to version 1.8.40
- Update OMIKIT Android to version 2.3.71
- Hot fix reject call android

## 3.2.88
- Update OMIKIT iOS to version 1.8.38
- Hot fix crash khi ở background open foreground

## 3.2.87
- Update OMIKIT Android to version 2.3.70
- Vá lỗi từ chối cuộc gọi ở kịch bản tiêu chí
 

## 3.2.86
- Fix cú pháp swift trong class CallManager


## 3.2.85
- Update OMIKIT iOS to version 1.8.37
- Update OMIKIT Android to version 2.3.69
- Thêm func config từ chối cuộc gọi ở callkit 
- Thêm func dropCall 

## 3.2.84
- Update OMIKIT iOS to version 1.8.32

## 3.2.83
- Update OMIKIT iOS to version 1.8.27

## 3.2.82
- Update OMIKIT Android to version 2.3.67
- Update OMIKIT iOS to version 1.8.20
- Cải thiện codec, fix lỗi codec không reset khi end cuộc gọi 
- Tối ưu SDK Android, cải tiến hiệu năng
- Cải thiện công thức tính MOS
- Nâng cao chất lượng âm thanh, kết nối của cuộc gọi 


## 3.2.81
- Update OMIKIT Android to version 2.3.23

## 3.2.80
- Update OMIKIT iOS to version 1.8.16
- Update show name missed call in ios notification


## 3.2.79
- Update OMIKIT iOS to version 1.8.14
- Update show name missed call in ios notification


## 3.2.78
- Update show name missed call in ios notification

## 3.2.77
- Update OMIKIT iOS to version 1.8.12
- Fix show name missed call in ios from flow call ZCC

## 3.2.75, 3.2.76
- Update OMIKIT iOS to version 1.8.11
- Fix DNS network user block call in iOS
  

## 3.2.74
- Update OMIKIT iOS to version 1.8.10
  

## 3.2.73
- Update documents

## 3.2.72
- Update OMIKIT iOS to version 1.8.9
- Update OMIKIT android to version 2.3.22
- Format data return Client with format camelCase 
- Fix crash when login OMICAll not success 

## 3.2.70
- Update OMIKIT to version 1.8.8
- Add func toggle speaker

## 3.2.69
- Update OMIKIT to version 1.8.8
- Add func toggle speaker

## 3.2.68
- Update OMIKIT to version 1.8.6
- Fix audio when change options

## 3.2.67
- Update OMIKIT to version 1.8.5
- Update OMIKIT android to version 2.3.19

## 3.2.66
- Update Codec property 

## 3.2.65
- Update Codec property 

## 3.2.64
- Hot fix change import file Objective C

## 3.2.63 
- add format import file OmiKitNotification.m 

## 3.2.62
- Add func rejectCall for incoming call

## 3.2.52
- Add event 'onRequestPermissionAndroid' for android

## 3.2.52
- Add func toggle Hold call for ios and android 

## 3.2.51
- Config typescript for ios
  
## 3.2.50
- Try config for static library 

## 3.2.48
- Try config for static library 

## 3.2.47
- Support static library 

## 3.2.46
- Change direction import for ios

## 3.2.45
- Fix error off func getUserInfo for Typescript

## 3.2.44
- Add config for Typescript 

## 3.2.43
- Add config for Typescript 

## 3.2.42
- Add config for Typescript 


## 3.2.41
- fix sendEvent null error on react native 0.76


## 3.2.40
- Update message Error off end call 


## 3.2.39
- Update OMI core Android to version 2.3.12
- Update OMI core Android to version 1.8.1
- Update message Error off end call 
  

## 3.2.38
- Update OMI core Android to version 2.2.85
- Change repo maven
- Update OMI core Android to version 1.7.25
- Fix missed omi_call id off incoming call

## 3.2.37
- Update OMI core Android to version 2.2.83
- Change permission at android 14

## 3.2.36
- Add representName for android 


## 3.2.35
- Update OMI core Android to version 2.2.82
- Fix the error of missing 0 at the beginning of the dialed number

## 3.2.34
- Update OMI core IOS to version 1.7.23
- Update OMI core Android to version 2.2.80
- Fix accept call second for ios
- Improve start call for ios
- Improve FCM for android
- Update new format FCM for android

## 3.2.33
- Update OMI core IOS to version 1.7.17
- Fix call_id off func joinCall

## 3.2.32
- Update OMI core android to version 2.2.42
- Update BroadcastReceiver for Android 14+

## 3.2.31
- Update android maven config


## 3.2.30
- Remove glide android 


## 3.2.29
- Update OMI core android to version 2.2.41
- Remove dependencies glide in Android

## 3.2.28
- Update OMI core android to version 1.7.16

## 3.2.27
- Update OMI core android to version 2.2.40


## 3.2.26
- Update OMI core ios to version 1.7.15
- Fix callkit bug when forwarding multiple times back to self
- Update OMI core android to version 2.2.35
- Improved long call quality for android

## 3.2.25
- Update OMI core ios to version 1.6.38
- Fix missing transactionID 

## 3.2.24
- Update OMI core android to version 2.1.46
- Fix error ARN in android 


## 3.2.23
- Update OMI core android to version 2.1.45
- Update OMI core IOS to version 1.6.37
- Fix error of not being able to turn off notifications when making a call and then killing the app.
- Add log information call, you can easy see quality call in web. 

## 3.2.22
- Update core android to version 2.1.27
- Update ios to version 1.6.34
- Update audio and call quality off Android.
- Fix connection errors related to NAT in Android/iOS.
- Fix crash error related to NAT in iOS


## 3.2.21

- Update Readme
- Add field 'code_end_call' for get code end call 

## 3.2.20

- Pump core android 2.0.80
- Pump core ios 1.6.14

## 3.2.19

- Pump core android

## 3.2.18

- Turn on Log Debug

## 3.2.16

- Turn on Log Debug

## 3.2.15
  - Pump core android
  - Remove function updateToken
  - Prevent registering account multiple times
  - Add params token in fnc register

## 3.2.14
  - Pump core android
  - Add delay check get call info 


## 3.2.12
  - Pump core android

## 3.2.11
  - Pump core android

## 3.2.10
  - Pump core android

## 3.2.9
  - Pump core android

## 3.2.8
  - Pump core android

## 3.2.7
  - Pump core android

## 3.2.6
  - Pump core android

## 3.2.5
  - Pump core android


## 3.2.2
  - Pump core android
  - Add more logs call 

## 3.2.1
  - Pump core android
  - Add more logs call 

## 3.2.0
  - Pump core android
  - Add more logs call 

## 3.1.9
  - Pump core android

## 3.1.8
  - Pump core android


## 3.1.7
  - Pump core android


## 3.1.6
  - Pump core android
  - Pump core ios

## 3.1.5
  - Pump core android
  - Optimize Android performance

## 3.1.4
  - Pump core android
  - Fix issues first call with wifi of android

## 3.1.2
  - Pump core android
  - Fix issues call outgoing with wifi in android

## 3.1.0
  - Pump core android
  - Pump core ios
  - Fix issues call outgoing with wifi in android

## 3.0.9
  - Pump core android
  - Add transfer call android 

## 3.0.8
  - Pump core ios
  - Fix status call ios when endcall

## 3.0.6
  - Pump core android
  - Add function transferCall 

## 3.0.5
  - Fix bug android join call with end call 


## 3.0.4
  - Fix missing file ios



  ## 3.0.3
  - Increase android core
  - Increase android ios
  - Update State call


## 3.0.2
  - Increase android core
  - Increase android ios
  - Update State call 

## 3.0.1
  - Increase android core
  - Update new readme
  - Update sample

## 3.0.0
- **BREAKING CHANGE**
  - Increase android/core core
  - We support lifecycle for calling
  - Support cancel a call 
  - Return `startCallStatus`
  - Update sample

## 2.4.0
- **BREAKING CHANGE**
  - Increase android/core core
  - Support Swift document
  - Support to return `outgoing`, `ringing`, `connecting`, `calling` status
  - Fix null point on release mode Android
  - Improve performance
  - Update sample

## 2.3.4
  - Increase android/iOS core
  - Support to custom channel id
  - Return call quality
  - Update sample

## 2.3.3
  - Increase android core
  - Add `systemAlertWindow`, `openSystemAlertSetting` to check system alert window permission
  - Update sample

## 2.3.2
  - Increase android core
  - Improve background and kill app state
  - Update sample

## 2.3.1
  - Increase android core
  - Improve setup camera
  - Update sample

## 2.3.0
  - Increase android/iOS core
  - Support to receive switchboard
  - Update sample

## 2.2.3
  - Increase android core
  - Allow to set image for the incoming notification
  - Update sample

## 2.2.2
  - Increase android/ ios core
  - Support to change notification icon on Android
  - Update sample

## 2.2.1
  - Update readme

## 2.2.0
  - Increase Android/iOS core version
  - Replace `FMService` to `FirebaseMessageReceiver` in AndroidManifest.xml
  - Support missed call
  - Return call information after the call ending.
  - Add `getCurrentUser`, `getGuestUser` and `getUserInfo` to get user information.
  - Update document and sample
  
## 2.1.2
  - Fix crash when startCall on Android

## 2.1.1
  - Increase Android/iOS core version
  - Add `registerVideoEvent` to register remote video ready.
  - Update document and sample

## 2.1.0
  - Increase Android/iOS core version
  - Add `logout` function
  - Remove appId and deviceId in `updateToken`
  - Update sample
