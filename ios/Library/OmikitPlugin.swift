import Foundation
import React
import OmiKit
import PushKit
import UserNotifications

#if RCT_NEW_ARCH_ENABLED
import React_Codegen
#endif

@objc(OmikitPlugin)
public class OmikitPlugin: RCTEventEmitter {

  @objc public static var instance : OmikitPlugin!

  // Strong refs so CallKit/PushKit objects survive after bootstrap (Expo only).
  private static var provider: CallKitProviderDelegate?
  private static var voipRegistry: PKPushRegistry?
  private static var pushkitManager: PushKitManager?
  private static var didBootstrapOmiKit = false

  public override init() {
    super.init()
    OmikitPlugin.instance = self
    // On Expo, the +load AppDelegate subscriber (OmikitExpoAppDelegateBridge) can
    // miss Expo's didFinishLaunching dispatch due to dylib load-order race, so
    // setEnviroment / CallKit / PushKit never run and the SDK falls back to its
    // default (staging) environment. This module's init() runs deterministically
    // when the RN bridge sets up (after Expo's launch), so bootstrap OmiKit here.
    OmikitPlugin.bootstrapOmiKitIfNeeded()
  }

  /// ObjC entry point for the Expo AppDelegate bridge's didFinishLaunching (when
  /// it does fire) to trigger the same idempotent bootstrap. Guard prevents a
  /// double init if init() already ran it.
  @objc public static func bootstrapOmiKitFromBridge() {
    bootstrapOmiKitIfNeeded()
  }

  /// Idempotent OmiKit init for Expo apps. No-op on bare RN CLI (which inits
  /// OmiKit in its own AppDelegate) and after the first run.
  private static func bootstrapOmiKitIfNeeded() {
    // Expo-only: bare RN CLI has no EXExpoAppDelegate and inits in AppDelegate.
    guard NSClassFromString("EXExpoAppDelegate") != nil else { return }
    guard !didBootstrapOmiKit else { return }
    didBootstrapOmiKit = true

    // CallKit/PushKit setup must run on the main thread (RN may init the module
    // off-main). The bare RN AppDelegate does this in didFinishLaunching (main).
    if !Thread.isMainThread {
      DispatchQueue.main.async { bootstrapOmiKitCore() }
    } else {
      bootstrapOmiKitCore()
    }
  }

  private static func bootstrapOmiKitCore() {
    let info = Bundle.main.infoDictionary ?? [:]
    let envKey = info["OMIKitEnvironment"] as? String
    let environment = envKey == "sandbox"
      ? KEY_OMI_APP_ENVIROMENT_SANDBOX
      : KEY_OMI_APP_ENVIROMENT_PRODUCTION
    let userNameKey = (info["OMIKitUserNameKey"] as? String) ?? "full_name"
    let maxCall = (info["OMIKitMaxCall"] as? Int) ?? 1
    let callKitImage = (info["OMIKitCallKitImage"] as? String) ?? "call_image"

    NSLog("[OMI NATIVE] OmikitPlugin.init — bootstrap OmiKit (env=\(envKey ?? "production"))")

    // On-premise host overrides (config plugin writes these). Applied first.
    applyOnPremise(info["OMIKitOnPremise"] as? [String: Any])

    OmiClient.setEnviroment(
      environment,
      userNameKey: userNameKey,
      maxCall: Int32(maxCall),
      callKitImage: callKitImage,
      typePushVoip: TYPE_PUSH_CALLKIT_DEFAULT
    )

    // CallKit + PushKit. Safe to create here (~RN bridge setup, shortly after
    // launch): VoIP pushes are queued until the registry exists.
    provider = CallKitProviderDelegate(callManager: OMISIPLib.sharedInstance().callManager)
    let registry = PKPushRegistry(queue: .main)
    voipRegistry = registry
    pushkitManager = PushKitManager(voipRegistry: registry)
    // NOTE: UNUserNotificationCenter.delegate is set by the Expo AppDelegate
    // bridge (which implements the missed-call-tap delegate methods), not here.
  }

  private static func applyOnPremise(_ onPremise: [String: Any]?) {
    guard let onPremise = onPremise, !onPremise.isEmpty,
          let mobileSdkHost = onPremise["mobileSdkHost"] as? String,
          !mobileSdkHost.isEmpty else { return }
    OmiClient.setOnPremiseInfoWithMobileSdkHost(
      mobileSdkHost,
      callEventHost: onPremise["callEventHost"] as? String,
      publicApiHost: onPremise["publicApiHost"] as? String,
      pushInfoHost: onPremise["pushInfoHost"] as? String,
      app2AppHost: onPremise["app2AppHost"] as? String,
      logUploadHost: onPremise["logUploadHost"] as? String,
      sipProxy: onPremise["sipProxy"] as? String,
      stunServer: onPremise["stunServer"] as? String,
      turnServer: onPremise["turnServer"] as? String,
      turnUsername: onPremise["turnUsername"] as? String,
      turnPassword: onPremise["turnPassword"] as? String
    )
    NSLog("[OMI NATIVE] applied on-premise host: \(mobileSdkHost)")
  }

  @objc public override static func moduleName() -> String! {
    return "OmikitPlugin"
  }

  // Export constants for event names
  @objc public override func constantsToExport() -> [AnyHashable : Any]! {
    return [
      "CALL_STATE_CHANGED": CALL_STATE_CHANGED,
      "MUTED": MUTED,
      "HOLD": HOLD,
      "SPEAKER": SPEAKER,
      "REMOTE_VIDEO_READY": REMOTE_VIDEO_READY,
      "CLICK_MISSED_CALL": CLICK_MISSED_CALL,
      "SWITCHBOARD_ANSWER": SWITCHBOARD_ANSWER,
      "CALL_QUALITY": CALL_QUALITY,
      "AUDIO_CHANGE": AUDIO_CHANGE,
      "REQUEST_PERMISSION": REQUEST_PERMISSION
    ]
  }
  
  
  // MARK: - Service Methods
  @objc(startServices:rejecter:)
  func startServices(resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) {
    // Ensure instance is set for callbacks
    if OmikitPlugin.instance == nil {
      OmikitPlugin.instance = self
    }

    DispatchQueue.main.async {
      CallManager.shareInstance().registerNotificationCenter(showMissedCall: true)
      resolve(true)
    }
  }
  
  @objc(configPushNotification:resolver:rejecter:)
  func configPushNotification(data: Any, resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    guard let dataOmi = data as? [String: Any] else {
      reject("INVALID_DATA", "Expected a dictionary with push notification data.", nil)
      return
    }
    CallManager.shareInstance().configNotification(data: dataOmi)
    resolve(true)
  }
  
  
  @objc(getInitialCall:resolver:rejecter:)
  func getInitialCall(_ data: Any, resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    if let call = CallManager.shareInstance().getAvailableCall() {
      let data: [String: Any] = [
        "callerNumber": call.callerNumber,
        "status": call.lastStatus,
        "muted": call.muted,
        "isVideo": call.isVideo
      ]
      resolve(data)
    } else {
      resolve(nil)
    }
  }
  
  // MARK: - Call Methods
  @objc(initCallWithUserPassword:resolver:rejecter:)
  func initCallWithUserPassword(data: Any, resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) {
      // ✅ Bước 1: Kiểm tra dữ liệu đầu vào có đúng định dạng không
      guard let dataOmi = data as? [String: Any] else {
        reject("INVALID_DATA", "Expected a dictionary with user credentials.", nil)
        return
      }
      // Logs the previous session out first; resolves once the new login is applied.
      CallManager.shareInstance().initWithUserPasswordEndpoint(params: dataOmi) { result in
        if result {
          resolve(true)
        } else {
          reject("INIT_FAILED", "Không thể login vào OMI.", nil)
        }
      }
  }
  
  @objc(initCallWithApiKey:resolver:rejecter:)
  func initCallWithApiKey(data: Any, resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) {
    guard let dataOmi = data as? [String: Any] else {
      reject("INVALID_DATA", "Expected a dictionary with API key.", nil)
      return
    }
    CallManager.shareInstance().initWithApiKeyEndpoint(params: dataOmi) { result in
      resolve(result)
    }
  }
  
  
  @objc(startCall:resolver:rejecter:)
  func startCall(data: Any, resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) {
      guard let dataOmi = data as? [String: Any],
            let phoneNumber = dataOmi["phoneNumber"] as? String else {
          reject("INVALID_DATA", "Expected a dictionary with phone number.", nil)
          return
      }

      let isVideo = dataOmi["isVideo"] as? Bool ?? false

      CallManager.shareInstance().startCall(phoneNumber, isVideo: isVideo) { callResult in
          DispatchQueue.main.async {
              if let result = callResult as? String, !result.isEmpty {
                  resolve(result)
              } else {
                  reject("CALL_FAILED", "You have not logged into OMI", nil)
              }
          }
      }
  }
  
  @objc(startCallWithUuid:resolver:rejecter:)
  func startCallWithUuid(data: Any, resolve: @escaping RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    if let dataOmi = data as? [String: Any] {
      let uuid = dataOmi["usrUuid"] as! String
      var isVideo = false
      if let isVideoCall = dataOmi["isVideo"] as? Bool {
        isVideo = isVideoCall
      }
      CallManager.shareInstance().startCallWithUuid(uuid, isVideo: isVideo) { callResult in
        resolve(callResult)
      }
    }
  }
  
  @objc(joinCall:rejecter:)
  func joinCall(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    CallManager.shareInstance().joinCall()
    resolve(true)
  }
  
  @objc(endCall:rejecter:)
  func endCall(resolve:RCTPromiseResolveBlock, reject:RCTPromiseRejectBlock) -> Void {
    CallManager.shareInstance().endCall()
    resolve(true)
  }
  
  @objc(dropCall:rejecter:)
  func dropCall(resolve:RCTPromiseResolveBlock, reject:RCTPromiseRejectBlock) -> Void {
    CallManager.shareInstance().dropCall()
    resolve(true)
  }

  @objc(toggleMute:rejecter:)
  func toggleMute(resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) -> Void {
    CallManager.shareInstance().toggleMute { [weak self] _ in
      // Read call.muted AFTER CallKit completes — value is authoritative at this point.
      let muted = CallManager.shareInstance().getAvailableCall()?.muted ?? false
      resolve(muted)
      self?.sendMuteStatus()
    }
  }
  
  @objc(toggleSpeaker:rejecter:)
  func toggleSpeaker(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    CallManager.shareInstance().toogleSpeaker()
    resolve(CallManager.shareInstance().isSpeaker)
  }
  
  
  @objc(toggleHold:rejecter:)
  func toggleHold(resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) -> Void {
    let result = CallManager.shareInstance().toggleHold()
    if let call = CallManager.shareInstance().getAvailableCall() {
      resolve(call.onHold)
    }
    sendHoldStatus()
  }
  
  @objc(sendDTMF:resolver:rejecter:)
  func sendDTMF(data: Any, resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    guard let dataOmi = data as? [String: Any],
          let character = dataOmi["character"] as? String else {
      reject("INVALID_DATA", "Expected a dictionary with a 'character' key.", nil)
      return
    }
    
    CallManager.shareInstance().sendDTMF(character: character)
    resolve(true)
  }
  
  
  // Configure camera view style (iOS Fabric mode — native window rendering)
  // target: "local" or "remote"
  @objc(setCameraConfig:resolver:rejecter:)
  func setCameraConfig(_ data: NSDictionary, resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) {
    let target = data["target"] as? String ?? "local"

    DispatchQueue.main.async {
      let callManager = CallManager.shareInstance()
      let view: UIView?
      if target == "remote" {
        view = callManager.remoteContainerView
      } else {
        view = callManager.localContainerView
      }

      guard let targetView = view else {
        resolve(false)
        return
      }

      // Frame: x, y, width, height
      if let x = data["x"] as? CGFloat,
         let y = data["y"] as? CGFloat,
         let width = data["width"] as? CGFloat,
         let height = data["height"] as? CGFloat {
        targetView.frame = CGRect(x: x, y: y, width: width, height: height)
      }

      // Border radius
      if let borderRadius = data["borderRadius"] as? CGFloat {
        targetView.layer.cornerRadius = borderRadius
        targetView.clipsToBounds = true
      }

      // Border width + color
      if let borderWidth = data["borderWidth"] as? CGFloat {
        targetView.layer.borderWidth = borderWidth
      }
      if let borderColor = data["borderColor"] as? String {
        targetView.layer.borderColor = Self.parseColor(borderColor).cgColor
      }

      // Background color
      if let bgColor = data["backgroundColor"] as? String {
        targetView.backgroundColor = Self.parseColor(bgColor)
      }

      // Opacity
      if let opacity = data["opacity"] as? CGFloat {
        targetView.alpha = opacity
      }

      // Hidden
      if let hidden = data["hidden"] as? Bool {
        targetView.isHidden = hidden
      }

      // Scale mode (contentMode for video sublayers)
      // "fill" = aspect fill, "fit" = aspect fit, "stretch" = scale to fill
      if let scaleMode = data["scaleMode"] as? String {
        let mode: UIView.ContentMode
        switch scaleMode {
        case "fit":
          mode = .scaleAspectFit
        case "stretch":
          mode = .scaleToFill
        default: // "fill"
          mode = .scaleAspectFill
        }
        targetView.contentMode = mode
        // Apply to all sublayers/subviews (Metal/GL rendering layers)
        for subview in targetView.subviews {
          subview.contentMode = mode
        }
      }

      resolve(true)
    }
  }

  // Parse hex color string (#RRGGBB or #RRGGBBAA) to UIColor
  private static func parseColor(_ hex: String) -> UIColor {
    var hexStr = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if hexStr.hasPrefix("#") { hexStr.removeFirst() }
    var rgbValue: UInt64 = 0
    Scanner(string: hexStr).scanHexInt64(&rgbValue)
    if hexStr.count == 8 {
      return UIColor(
        red: CGFloat((rgbValue >> 24) & 0xFF) / 255.0,
        green: CGFloat((rgbValue >> 16) & 0xFF) / 255.0,
        blue: CGFloat((rgbValue >> 8) & 0xFF) / 255.0,
        alpha: CGFloat(rgbValue & 0xFF) / 255.0
      )
    }
    return UIColor(
      red: CGFloat((rgbValue >> 16) & 0xFF) / 255.0,
      green: CGFloat((rgbValue >> 8) & 0xFF) / 255.0,
      blue: CGFloat(rgbValue & 0xFF) / 255.0,
      alpha: 1.0
    )
  }

  // Create video containers and add to window — called from JS when video call screen mounts.
  // On Fabric, RCTViewManager.view() is NOT called, so we create containers here.
  // Remote covers top portion of screen, local is PiP. User can adjust via setCameraConfig().
  @objc(setupVideoContainers:rejecter:)
  func setupVideoContainers(resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) {
    NSLog("📹 [OmikitPlugin] setupVideoContainers: CALLED from JS")
    DispatchQueue.main.async {
      NSLog("📹 [OmikitPlugin] setupVideoContainers: on main thread")
      let manager = CallManager.shareInstance()

      guard let window = UIApplication.shared.windows.first(where: { $0.isKeyWindow }) else {
        resolve(false)
        return
      }

      // Create remote container
      if manager.remoteContainerView == nil {
        let remote = UIView()
        remote.backgroundColor = .black
        remote.clipsToBounds = true
        manager.remoteContainerView = remote
      }
      // Create local container
      if manager.localContainerView == nil {
        let local = UIView()
        local.backgroundColor = UIColor(red: 0.118, green: 0.192, blue: 0.314, alpha: 1.0)
        local.clipsToBounds = true
        local.layer.cornerRadius = 12
        manager.localContainerView = local
      }

      guard let remote = manager.remoteContainerView,
            let local = manager.localContainerView else {
        resolve(false)
        return
      }

      // Add to window if not already
      if remote.superview == nil {
        let controlsHeight: CGFloat = 200
        remote.frame = CGRect(x: 0, y: 0, width: window.bounds.width, height: window.bounds.height - controlsHeight)
        remote.autoresizingMask = [.flexibleWidth, .flexibleBottomMargin]
        remote.isUserInteractionEnabled = false
        window.addSubview(remote)
        NSLog("📹 [OmikitPlugin] setupVideoContainers: added remote to window")
      }
      if local.superview == nil {
        let pipW: CGFloat = 120
        let pipH: CGFloat = 160
        local.frame = CGRect(x: window.bounds.width - pipW - 16, y: 56, width: pipW, height: pipH)
        local.autoresizingMask = [.flexibleLeftMargin, .flexibleBottomMargin]
        local.isUserInteractionEnabled = false
        window.addSubview(local)
        NSLog("📹 [OmikitPlugin] setupVideoContainers: added local to window")
      }

      // Trigger SDK video setup
      manager.setupVideo()
      resolve(true)
    }
  }

  @objc(switchOmiCamera:rejecter:)
  func switchOmiCamera(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    CallManager.shareInstance().switchCamera()
    resolve(true)
  }
  
  @objc(toggleOmiVideo:rejecter:)
  func toggleOmiVideo(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    CallManager.shareInstance().toggleCamera()
    resolve(true)
  }
  
  
  @objc(logout:rejecter:)
  func logout(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    CallManager.shareInstance().logout()
    resolve(true)
  }

  /// Logout and wait for the SDK to fully clean up.
  /// Uses OmiKit 1.11.x `logoutWithCompletion:` which fires on main thread
  /// after HTTP devices/remove returns AND local SIP state (`currentSip`) is
  /// reset. Safe to call `initCallWithUserPassword` immediately after this resolves.
  ///
  /// Resolves with the `success` flag from the SDK (true = backend confirmed
  /// remove, false = local cleanup happened but server call failed — either
  /// way the local state is now sane).
  @objc(logoutAndWait:rejecter:)
  func logoutAndWait(resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) -> Void {
    CallManager.shareInstance().logout { success in
      resolve(success)
    }
  }
  
  
  @objc(registerVideoEvent:rejecter:)
  func registerVideoEvent(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    CallManager.shareInstance().registerVideoEvent()
    resolve(true)
  }

  /// Find a UIView by nativeID in the view hierarchy
  private func findViewByNativeID(_ nativeID: String, in root: UIView?) -> UIView? {
    guard let root = root else { return nil }
    if root.accessibilityIdentifier == nativeID {
      return root
    }
    for subview in root.subviews {
      if let found = findViewByNativeID(nativeID, in: subview) {
        return found
      }
    }
    return nil
  }

  @objc(attachRemoteView:resolver:rejecter:)
  func attachRemoteView(_ nativeID: String, resolve: @escaping RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    DispatchQueue.main.async {
      let manager = CallManager.shareInstance()
      guard let window = UIApplication.shared.windows.first(where: { $0.isKeyWindow }),
            let targetView = self.findViewByNativeID(nativeID, in: window) else {
        NSLog("📹 [OmikitPlugin] attachRemoteView: view with nativeID=\(nativeID) not found")
        resolve(false)
        return
      }
      let container = manager.remoteContainerView ?? {
        let v = UIView()
        v.backgroundColor = .black
        v.clipsToBounds = true
        manager.remoteContainerView = v
        return v
      }()
      container.removeFromSuperview()
      container.frame = targetView.bounds
      container.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      targetView.addSubview(container)
      NSLog("📹 [OmikitPlugin] Attached remote container to view nativeID=\(nativeID)")
      manager.setupVideo()
      resolve(true)
    }
  }

  @objc(attachLocalView:resolver:rejecter:)
  func attachLocalView(_ nativeID: String, resolve: @escaping RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    DispatchQueue.main.async {
      let manager = CallManager.shareInstance()
      guard let window = UIApplication.shared.windows.first(where: { $0.isKeyWindow }),
            let targetView = self.findViewByNativeID(nativeID, in: window) else {
        NSLog("📹 [OmikitPlugin] attachLocalView: view with nativeID=\(nativeID) not found")
        resolve(false)
        return
      }
      let container = manager.localContainerView ?? {
        let v = UIView()
        v.backgroundColor = UIColor(red: 0.118, green: 0.192, blue: 0.314, alpha: 1.0)
        v.clipsToBounds = true
        v.layer.cornerRadius = 12
        manager.localContainerView = v
        return v
      }()
      container.removeFromSuperview()
      container.frame = targetView.bounds
      container.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      targetView.addSubview(container)
      NSLog("📹 [OmikitPlugin] Attached local container to view nativeID=\(nativeID)")
      manager.setupVideo()
      resolve(true)
    }
  }
  
  @objc(removeVideoEvent:rejecter:)
  func removeVideoEvent(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    CallManager.shareInstance().removeVideoEvent()
    resolve(true)
  }
  
  @objc(getCurrentUser:rejecter:)
  func getCurrentUser(resolve: @escaping RCTPromiseResolveBlock, reject:RCTPromiseRejectBlock) -> Void {
    let currentSip = OmiClient.getCurrentSip()
    NSLog("📍 [RN-getCurrentUser] called — currentSip: \(currentSip ?? "nil")")
    CallManager.shareInstance().getCurrentUser { user in
      NSLog("📍 [RN-getCurrentUser] callback result: \(user)")
      NSLog("📍 [RN-getCurrentUser] isEmpty: \(user.isEmpty), keys: \(Array(user.keys))")
      if user.isEmpty {
        NSLog("⚠️ [RN-getCurrentUser] resolved empty dict — user not found for sip: \(currentSip ?? "nil")")
        resolve(nil)
      } else {
        NSLog("✅ [RN-getCurrentUser] resolved: extension=\(user["extension"] ?? "nil"), uuid=\(user["uuid"] ?? "nil")")
        resolve(user)
      }
    }
  }
  
  @objc(getGuestUser:rejecter:)
  func getGuestUser(resolve: @escaping RCTPromiseResolveBlock, reject:RCTPromiseRejectBlock) -> Void {
    CallManager.shareInstance().getGuestUser { user in
      resolve(user)
    }
  }
  
  @objc(getUserInfo:resolver:rejecter:)
  func getUserInfo(data: Any, resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) -> Void {
    // Support both {phone: "xxx"} object and direct string
    let phone: String
    if let dict = data as? [String: Any], let p = dict["phone"] as? String {
      phone = p
    } else if let p = data as? String {
      phone = p
    } else {
      reject("INVALID_DATA", "Expected a dictionary with phone key or a phone number string.", nil)
      return
    }

    CallManager.shareInstance().getUserInfo(phone: phone) { userInfo in
      if userInfo.isEmpty {
        reject("USER_NOT_FOUND", "User not found for phone number: \(phone)", nil)
      } else {
        resolve(userInfo)
      }
    }
  }

  // MARK: - Getter Functions
  @objc(getProjectId:rejecter:)
  func getProjectId(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    resolve(OmiClient.getProjectId())
  }

  @objc(getSipInfo:rejecter:)
  func getSipInfo(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    resolve(OmiClient.getSipInfo())
  }

  @objc(getDeviceId:rejecter:)
  func getDeviceId(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    resolve(OmiClient.getDeviceId())
  }

  @objc(getFcmToken:rejecter:)
  func getFcmToken(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    resolve(OmiClient.getFcmToken())
  }

  @objc(getAppId:rejecter:)
  func getAppId(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    resolve(OmiClient.getAppId())
  }

  @objc(getVoipToken:rejecter:)
  func getVoipToken(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) -> Void {
    resolve(OmiClient.getVoipToken())
  }

  // MARK: - Backend Device Registration Check APIs (OmiKit 1.11.19)

  /// Fetch the list of devices currently registered on OMI backend for active SIP user.
  /// Runs on a background queue because OmiKit performs a synchronous HTTP request.
  @objc(getOmiDevices:rejecter:)
  func getOmiDevices(resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) -> Void {
    DispatchQueue.global(qos: .userInitiated).async {
      let devices = OmiClient.getOmiDevices()
      DispatchQueue.main.async {
        resolve(devices)
      }
    }
  }

  /// Verify whether THIS device is registered on backend for the current SIP user.
  /// Hits the network (via getOmiDevices) — dispatch off main thread.
  @objc(isCurrentDeviceRegistered:rejecter:)
  func isCurrentDeviceRegistered(resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) -> Void {
    DispatchQueue.global(qos: .userInitiated).async {
      let registered = OmiClient.isCurrentDeviceRegistered()
      DispatchQueue.main.async {
        resolve(registered)
      }
    }
  }

  /// Convenience guard built on top of isCurrentDeviceRegistered. Returns true
  /// when a SIP user is set locally but no matching device exists on backend.
  @objc(needsReLogin:rejecter:)
  func needsReLogin(resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) -> Void {
    DispatchQueue.global(qos: .userInitiated).async {
      let needs = OmiClient.needsReLogin()
      DispatchQueue.main.async {
        resolve(needs)
      }
    }
  }

  // MARK: - Audio Methods
  @objc(getAudio:rejecter:)
  func getAudio(resolve: @escaping RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    let audios = CallManager.shareInstance().getAudioOutputs()
    resolve(audios)
  }
  
  @objc(setAudio:resolver:rejecter:)
  func setAudio(data: Any, resolve: @escaping RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    guard let dataOmi = data as? [String: Any] else {
      reject("INVALID_DATA", "Expected a dictionary with port type.", nil)
      return
    }
    // Support both number and string for portType
    let portType: String
    if let pt = dataOmi["portType"] as? String {
      portType = pt
    } else if let pt = dataOmi["portType"] as? NSNumber {
      portType = pt.stringValue
    } else {
      reject("INVALID_DATA", "portType must be a number or string.", nil)
      return
    }

    CallManager.shareInstance().setAudioOutputs(portType: portType)
    resolve(true)
  }
  
  
  @objc(getCurrentAudio:rejecter:)
  func getCurrentAudio(resolve: @escaping RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    let currentAudio = CallManager.shareInstance().getCurrentAudio()
    resolve(currentAudio)
  }
  
  func sendMuteStatus() {
    if let call = CallManager.shareInstance().getAvailableCall() {
      sendEvent(withName: MUTED, body: call.muted)
    }
  }

  func sendHoldStatus() {
    if let call = CallManager.shareInstance().getAvailableCall() {
      sendEvent(withName: HOLD, body: call.onHold)
    }
  }
  
  func sendSpeakerStatus() {
    sendEvent(withName: SPEAKER, body: CallManager.shareInstance().isSpeaker)
  }
  
  @objc public func didReceive(data: [String: Any]) {
    if let callerNumber = data["omisdkCallerNumber"] as? String, let isVideo = data["omisdkIsVideo"] as? Bool {
      sendEvent(withName: CLICK_MISSED_CALL, body: [
        "callerNumber": callerNumber,
        "isVideo": isVideo,
      ])
    }
  }
  
  
  @objc(transferCall:resolver:rejecter:)
  func transferCall(data: Any, resolve: @escaping RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    guard let dataOmi = data as? [String: Any],
          let phoneNumber = dataOmi["phoneNumber"] as? String else {
      reject("INVALID_DATA", "Expected a dictionary with phone number.", nil)
      return
    }
    
    CallManager.shareInstance().transferCall(phoneNumber)
    resolve(true)
  }
  
  
  @objc(rejectCall:rejecter:)
  func rejectCall(resolve: @escaping RCTPromiseResolveBlock, reject: @escaping RCTPromiseRejectBlock) {
      do {
          let result = try CallManager.shareInstance().rejectCall()
          resolve(result) // Trả về kết quả thành công cho React Native
      } catch let error as NSError {
          reject("REJECT_CALL_ERROR", "Failed to reject call", error) // Trả về lỗi nếu xảy ra
      }
  }
  
  
  
  public override func supportedEvents() -> [String]! {
    return [
      CALL_STATE_CHANGED,
      MUTED,
      HOLD,
      SPEAKER,
      REMOTE_VIDEO_READY,
      CLICK_MISSED_CALL,
      SWITCHBOARD_ANSWER,
      CALL_QUALITY,
      AUDIO_CHANGE,
      REQUEST_PERMISSION
    ]
  }

  // Event emitter — works across Old Architecture, New Architecture (Fabric),
  // and bridgeless modes.
  //
  // Why the custom override:
  //   In NewArch, the JS side talks to the codegen TurboModule wrapper, which
  //   does NOT forward `addListener`/`removeListeners` to this Swift instance.
  //   RCTEventEmitter's private `_listenerCount` therefore stays at 0, and
  //   the default `sendEvent` short-circuits ("Sending X with no listeners
  //   registered") — dropping every event.
  //
  // The fix:
  //   1. Forward `addListener`/`removeListeners` to super so the legacy
  //      counter is incremented when JS subscribes via the interop bridge.
  //   2. Track an independent counter as a safety net for paths where super
  //      cannot increment (pure bridgeless callableJSModules-only mode).
  //   3. In `sendEvent`, try `super.sendEvent` first (uses RN-wired dispatch
  //      for the current architecture), then fall back to direct calls to
  //      `RCTDeviceEventEmitter` via bridge or callableJSModules. JS code
  //      subscribes through the global `DeviceEventEmitter`, which is the
  //      same channel.
  private var jsListenerCount: Int = 0

  @objc public override func addListener(_ eventName: String!) {
    super.addListener(eventName)
    jsListenerCount += 1
    if jsListenerCount == 1 {
      startObserving()
    }
  }

  @objc public override func removeListeners(_ count: Double) {
    super.removeListeners(count)
    jsListenerCount = max(0, jsListenerCount - Int(count))
    if jsListenerCount == 0 {
      stopObserving()
    }
  }

  @objc public override func sendEvent(withName name: String!, body: Any!) {
    // Preferred: super uses RN's wired dispatch for the active architecture.
    // Requires the counter to be non-zero, which is guaranteed by our
    // `addListener` forwarding above whenever the legacy bridge is involved.
    if jsListenerCount > 0 {
      super.sendEvent(withName: name, body: body)
      return
    }
    // Fallback 1: bridge route — works on Old Arch and NewArch interop bridge.
    if let bridge = self.bridge {
      bridge.enqueueJSCall(
        "RCTDeviceEventEmitter",
        method: "emit",
        args: body != nil ? [name as Any, body as Any] : [name as Any],
        completion: nil
      )
      return
    }
    // Fallback 2: bridgeless mode — only callableJSModules is available.
    self.callableJSModules?.invokeModule(
      "RCTDeviceEventEmitter",
      method: "emit",
      withArgs: body != nil ? [name as Any, body as Any] : [name as Any]
    )
  }

  // MARK: - Stub Methods for TurboModule Compatibility
  // These methods are Android-only but required by Codegen spec

  @objc(onHold:resolver:rejecter:)
  func onHold(data: Any, resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // iOS uses toggleHold instead
    resolve(true)
  }

  @objc(hideSystemNotificationSafely:rejecter:)
  func hideSystemNotificationSafely(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // Android-only feature
    resolve(true)
  }

  @objc(hideSystemNotificationOnly:rejecter:)
  func hideSystemNotificationOnly(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // Android-only feature
    resolve(true)
  }

  @objc(hideSystemNotificationAndUnregister:resolver:rejecter:)
  func hideSystemNotificationAndUnregister(data: Any, resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // Android-only feature
    resolve(true)
  }

  @objc(checkAndRequestPermissions:resolver:rejecter:)
  func checkAndRequestPermissions(data: Any, resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // Android-only feature, iOS handles permissions differently
    resolve(true)
  }

  @objc(checkPermissionStatus:rejecter:)
  func checkPermissionStatus(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // Android-only feature
    resolve(nil)
  }

  @objc(requestPermissionsByCodes:resolver:rejecter:)
  func requestPermissionsByCodes(data: Any, resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // Android-only feature
    resolve(true)
  }

  @objc(systemAlertWindow:rejecter:)
  func systemAlertWindow(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // Android-only feature
    resolve(true)
  }

  @objc(requestSystemAlertWindowPermission:rejecter:)
  func requestSystemAlertWindowPermission(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // Android-only feature
    resolve(true)
  }

  @objc(openSystemAlertSetting:rejecter:)
  func openSystemAlertSetting(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // Android-only feature
    resolve(nil)
  }

  @objc(checkCredentials:resolver:rejecter:)
  func checkCredentials(data: Any, resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // Stub for iOS - not implemented yet
    resolve([
      "success": true,
      "statusCode": 200,
      "message": "iOS stub"
    ])
  }

  @objc(registerWithOptions:resolver:rejecter:)
  func registerWithOptions(data: Any, resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // Stub for iOS - not implemented yet
    resolve([
      "success": true,
      "statusCode": 200,
      "message": "iOS stub"
    ])
  }

  @objc(getKeepAliveStatus:rejecter:)
  func getKeepAliveStatus(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // Android-only feature
    resolve([
      "isActive": false,
      "platform": "ios"
    ])
  }

  @objc(triggerKeepAlivePing:rejecter:)
  func triggerKeepAlivePing(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
    // Android-only feature
    resolve(true)
  }
}

// Declare conformance to codegen-generated TurboModule spec when New Architecture is enabled.
// All required methods are already implemented in the class above — this extension is
// the correct Swift pattern for conditional protocol conformance.
#if RCT_NEW_ARCH_ENABLED
extension OmikitPlugin: NativeOmikitPluginSpec {}
#endif
