//
//  CallUtils.swift
//  OMICall Contact Center
//
//  Created by Tuan on 22/03/2022.
//

import Foundation
import AVFoundation
import MediaPlayer
import SwiftUI
import OmiKit
import AVFoundation

// UIWindow that passes all touches through to the window underneath
class PassthroughWindow: UIWindow {
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    // Always return nil — all touches pass through to React window below
    return nil
  }
}

class CallManager {

  static private var instance: CallManager? = nil // Instance
  // Use lazy initialization to avoid crash during New Architecture module loading
  private lazy var omiLib: OMISIPLib = {
    return OMISIPLib.sharedInstance()
  }()
  var isSpeaker = false
  // Container views for video — created lazily, strong reference to keep alive
  var remoteContainerView: UIView?
  var localContainerView: UIView?
  // Separate UIWindow for video (fallback only)
  var videoWindow: UIWindow?
  private var isVideoSetup = false
  private var setupVideoRetryCount = 0
  private var guestPhone : String = ""
  private var lastStatusCall : String?
  private var tempCallInfo : [String: Any]?
  private var lastTimeCall : Date = Date()
  // UUID of the call we already asked OmiKit to answer. Guards joinCall() against
  // repeated taps: if the UI hasn't yet reflected the confirmed state (e.g. the
  // call-state events reached JS out of order) the user may tap Answer again while
  // the call is still Early/Connecting. Answering the same leg twice makes OmiKit
  // return PJ_EINVALIDOP and drop the call. Cleared when the call disconnects so a
  // new call (new UUID, incl. a hunt-group re-allocation) can be answered normally.
  private var answeringCallUUID : String?
  // Store original backgrounds to restore after video cleanup
  private var savedBackgrounds: [(UIView, UIColor?)] = []

  // Recursively make all views transparent, saving original colors
  static func makeViewHierarchyTransparent(_ view: UIView) {
    let manager = CallManager.shareInstance()
    manager.savedBackgrounds.append((view, view.backgroundColor))
    view.backgroundColor = .clear
    for child in view.subviews {
      makeViewHierarchyTransparent(child)
    }
  }

  // Restore saved backgrounds
  func restoreSavedBackgrounds() {
    for (view, color) in savedBackgrounds {
      view.backgroundColor = color
    }
    savedBackgrounds.removeAll()
  }

  /// Get instance
  static func shareInstance() -> CallManager {
    if (instance == nil) {
      instance = CallManager()
    }
    return instance!
  }
  
  func getAvailableCall() -> OMICall? {
    var currentCall = omiLib.getCurrentConfirmCall()
    if (currentCall == nil) {
      currentCall = omiLib.getNewestCall()
    }
    return currentCall
  }
  
  func transferCall(_ phoneNumber: String)-> Bool {
    var result = false;
    do {
      if let callInfo = omiLib.getCurrentConfirmCall() {
        if callInfo.callState != .disconnected {
          callInfo.blindTransferCall(withNumber: phoneNumber);
          result = true
        }
      }
    } catch let error {
      print("ERROR_WHEN_TRANSFER_CALL_IOS: ", error)
    }
    return result
  }
  
  
  func endCall(){
    do {
      if let callInfo = omiLib.getCurrentCall() {
        if callInfo.callState != .disconnected {
          omiLib.callManager.end(callInfo) { error in
            if error != nil {
            }
          }
        }
      }
    } catch let error {
      print("ERROR_WHEN_TRANSFER_CALL_IOS: ", error)
    }
  }
  
  func rejectCall() -> Bool {
    do {
      if let callInfo = omiLib.getCurrentCall(), callInfo.callState != .disconnected {
        if callInfo.callState == .confirmed {
          try callInfo.hangup()
        } else {
          try callInfo.decline(withBusyHere: true)  // 486
        }
        return true
      }
    } catch {
      print("ERROR_WHEN_TRANSFER_CALL_IOS:", error)
    }
    return false
  }

  func dropCall() -> Bool {
    do {
      if let callInfo = omiLib.getCurrentCall(), callInfo.callState != .disconnected {
        if callInfo.callState == .confirmed {
          omiLib.callManager.end(callInfo) { error in
            if error != nil {
            }
          }
        } else {
          try callInfo.drop()  // 603
        }
        return true
      }
    } catch {
      print("ERROR_WHEN_TRANSFER_CALL_IOS:", error)
    }
    return false
  }
  
  func configNotification(data: [String: Any]) {
    let user = UserDefaults.standard
    if let title = data["missedCallTitle"] as? String,
      let message = data["prefixMissedCallMessage"] as? String
    {
      user.set(title, forKey: "omicall/missedCallTitle")
      user.set(message, forKey: "omicall/prefixMissedCallMessage")
    }

    let isUserBusy = data["isUserBusy"] as? Bool ?? true
    OmiClient.configureDeclineCallBehavior(isUserBusy)

  }
  
  
  private func requestPermission(isVideo: Bool) {
    AVCaptureDevice.requestAccess(for: .audio) { _ in
      //            print("request audio")
    }
    if isVideo {
      AVCaptureDevice.requestAccess(for: .video) { _ in
        //                print("request video")
      }
    }
  }
  
  /// Serializes login / logout; a login for another user logs the previous session out
  /// first. Never during a call.
  private let sessionQueue = SessionQueue(isCallInProgress: {
    // OmiKit adds the call as soon as the push arrives, before the SIP INVITE, and ends it by
    // itself when no INVITE follows.
    let calls = OMISIPLib.sharedInstance().callManager.getAllCalls() as? [OMICall] ?? []
    return calls.contains { $0.callState != .disconnected }
  }, logout: { completion in
    OmiClient.logout { success in completion(success) }
  })

  func initWithApiKeyEndpoint(params: [String: Any], completion: @escaping (Bool) -> Void) {
    guard let usrUuid = params["usrUuid"] as? String,
          let fullName = params["fullName"] as? String,
          let apiKey = params["apiKey"] as? String,
          let token = params["fcmToken"] as? String else {
      completion(false)
      return
    }
    let projectId = params["projectId"] as? String ?? ""
    let isVideo = (params["isVideo"] as? Bool) ?? true

    sessionQueue.login(identity: SessionQueue.identity("uuid", usrUuid, apiKey, projectId), apply: {
      // After the logout: devices/remove must still use the previous project id.
      if !projectId.isEmpty {
        OmiClient.setFcmProjectId(projectId)
      }
      let result = OmiClient.initWithUUID(usrUuid, fullName: fullName, apiKey: apiKey)
      OmiClient.setUserPushNotificationToken(token)
      return result
    }, completion: { [weak self] result in
      if result {
        self?.requestPermission(isVideo: isVideo)
      }
      completion(result)
    })
  }

  func initWithUserPasswordEndpoint(params: [String: Any], completion: @escaping (Bool) -> Void) {
    // Validate required parameters
    guard let userName = params["userName"] as? String,
          let password = params["password"] as? String,
          let realm = params["realm"] as? String,
          let token = params["fcmToken"] as? String else {
      print("🚨 Missing login credentials!")
      completion(false)
      return
    }

    // Use host as SIP proxy (matching Android behavior)
    let host = (params["host"] as? String) ?? ""
    let proxy = host.isEmpty ? "vh.omicrm.com" : host
    let projectId = params["projectId"] as? String ?? ""
    let isSkipDevices = (params["isSkipDevices"] as? Bool) ?? false
    let isVideo = (params["isVideo"] as? Bool) ?? false

    sessionQueue.login(identity: SessionQueue.identity("sip", userName, realm, proxy, projectId, "\(isSkipDevices)"), apply: {
      // After the logout: devices/remove must still use the previous project id.
      if !projectId.isEmpty {
        OmiClient.setFcmProjectId(projectId)
      }
      OmiClient.initWithUsername(userName, password: password, realm: realm, proxy: proxy, isSkipDevices: isSkipDevices)
      OmiClient.setUserPushNotificationToken(token)
      return true
    }, completion: { [weak self] result in
      if isVideo {
        self?.requestPermission(isVideo: isVideo)
      }
      completion(result)
    })
  }
  
  func showMissedCall() {
    OmiClient.setMissedCall { call in
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        switch settings.authorizationStatus {
        case .notDetermined:
          break
        case .authorized, .provisional:
          if call == nil {
            return // No missed call to show
          }

          // A call declined because another call was ringing may have no omiId, and the check
          // answers "do not show" for an empty one.
          let omiId = call.omiId ?? ""
          let isDeclinedAsBusy = call.terminateReason == .busyOnAnotherCall
          if !(isDeclinedAsBusy && omiId.isEmpty), !OmiClient.checkHasShowMissedCall(omiId) {
            return // Do not show missed call notification 
          }
          
          // Lý do không cần hiển thị
          switch call.terminateReason {
          case .callCompletedElsewhere:
            return
          case .originatorCancel, .unknown, .busyOnAnotherCall:
            break // Tiếp tục show
          default:
            return
          }
          
          let user = UserDefaults.standard
          let title = user.string(forKey: "omicall/missedCallTitle") ?? ""
          let message = user.string(forKey: "omicall/prefixMissedCallMessage") ?? ""
          let content      = UNMutableNotificationContent()
          content.title    = title

          if let nameCallerNumber = call.callerNumber { 
            let callerName = call.callerName ?? ""
            let nameShow =  callerName.count > 0 ? callerName : nameCallerNumber
              content.body = message.isEmpty ? nameShow : "\(message) \(nameShow)"
          } else {
              content.body = message
          }

          content.sound    = .default
          content.userInfo = [
            "omisdkCallerNumber": call.callerNumber,
            "omisdkIsVideo": call.isVideo,
          ]
          let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
          let id = Int.random(in: 0..<10000000)
          let request = UNNotificationRequest(identifier: "\(id)", content: content, trigger: trigger)
          UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
        default:
          break
        }
      }
    }
  }
  
  
  func registerNotificationCenter(showMissedCall: Bool) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self, let instance = CallManager.instance else { return }
      NotificationCenter.default.removeObserver(instance)
      NotificationCenter.default.addObserver(instance,
                                             selector: #selector(self.callStateChanged(_:)),
                                             name: NSNotification.Name.OMICallStateChanged,
                                             object: nil
      )
      NotificationCenter.default.addObserver(instance,
                                             selector: #selector(self.callDealloc(_:)),
                                             name: NSNotification.Name.OMICallDealloc,
                                             object: nil
      )
      NotificationCenter.default.addObserver(instance,
                                             selector: #selector(self.switchBoardAnswer(_:)),
                                             name: NSNotification.Name.OMICallSwitchBoardAnswer,
                                             object: nil
      )
      NotificationCenter.default.addObserver(instance, selector: #selector(self.updateNetworkHealth(_:)), name: NSNotification.Name.OMICallNetworkQuality, object: nil)
      NotificationCenter.default.addObserver(instance, selector: #selector(self.audioChanged(_:)), name: NSNotification.Name.OMICallAudioRouteChange, object: nil)
      if (showMissedCall) {
        self.showMissedCall()
      }
    }
  }
  
  func registerVideoEvent() {
    DispatchQueue.main.async { [weak self] in
      guard let self = self, let instance = CallManager.instance else { return }
      NotificationCenter.default.addObserver(instance,
                                             selector: #selector(self.videoUpdate(_:)),
                                             name: NSNotification.Name.OMICallVideoInfo,
                                             object: nil
      )
      // Observe app foreground for video recovery (BG→FG)
      NotificationCenter.default.addObserver(instance,
                                             selector: #selector(self.appDidBecomeActive),
                                             name: UIApplication.didBecomeActiveNotification,
                                             object: nil
      )
    }
  }

  func removeVideoEvent() {
    DispatchQueue.main.async { [weak self] in
      guard let instance = CallManager.instance else { return }
      NotificationCenter.default.removeObserver(instance, name: NSNotification.Name.OMICallVideoInfo, object: nil)
      NotificationCenter.default.removeObserver(instance, name: UIApplication.didBecomeActiveNotification, object: nil)
      // Cleanup video when events are removed (screen dismissed)
      self?.cleanupVideo()
    }
  }

  @objc func appDidBecomeActive() {
    // Recover video after background → foreground transition
    if isVideoSetup {
      OMIVideoCallManager.shared().prepareForVideoDisplay()
    }
  }
  
  @objc func audioChanged(_ notification: NSNotification) {
    guard let userInfo = notification.userInfo,
          let audioInfo     = userInfo[OMINotificationCurrentAudioRouteKey] as? [[String: String]] else {
      return;
    }
    OmikitPlugin.instance?.sendEvent(withName: AUDIO_CHANGE, body: [
      "data": audioInfo,
    ])
    
  }
  
  @objc func updateNetworkHealth(_ notification: NSNotification) {
    guard let userInfo = notification.userInfo,
          let state     = userInfo[OMINotificationNetworkStatusKey] as? Int else {
      return;
    }
    // Build stat map with full diagnostics
    var stat: [String: Any] = [:]
    if let mos = userInfo[OMINotificationMOSKey] as? Double { stat["mos"] = mos }
    if let jitter = userInfo[OMINotificationJitterKey] as? Double { stat["jitter"] = jitter }
    if let latency = userInfo[OMINotificationLatencyKey] as? Double { stat["latency"] = latency }
    if let ppl = userInfo[OMINotificationPPLKey] as? Double { stat["packetLoss"] = ppl }
    OmikitPlugin.instance?.sendEvent(withName: CALL_QUALITY, body: [
      "quality": state,
      "stat": stat
    ])
  }
  
  @objc func videoUpdate(_ notification: NSNotification) {
    guard let userInfo = notification.userInfo,
          let state = userInfo[OMIVideoInfoState] as? Int else {
      return;
    }
    switch (state) {
    case 1:
      OmikitPlugin.instance?.sendEvent(withName: REMOTE_VIDEO_READY, body: nil)
      break
    default:
      break
    }
  }
  
  @objc func switchBoardAnswer(_ notification: NSNotification) {
    guard let userInfo = notification.userInfo,
          let sip     = userInfo[OMINotificationSIPKey] as? String else {
      return;
    }
    guestPhone = sip
    OmikitPlugin.instance?.sendEvent(withName: SWITCHBOARD_ANSWER, body: ["sip": sip])
  }
  
  @objc func callDealloc(_ notification: NSNotification) {
    // Extract endCause from OMICallDealloc notification — this is the reliable source
    // for the SIP end code (486=busy, 603=decline, 408=timeout, etc.)
    let endCause = notification.userInfo?[OMINotificationEndCauseKey] as? Int

    if var info = tempCallInfo, !info.isEmpty {
      info["status"] = OMICallState.disconnected.rawValue
      if let endCause = endCause {
        info["code_end_call"] = endCause
        info["codeEndCall"] = endCause
      }
      OmikitPlugin.instance?.sendEvent(withName: CALL_STATE_CHANGED, body: info)
      tempCallInfo = [:]
    } else if let endCause = endCause {
      // No tempCallInfo (callStateChanged fired first and cleared it),
      // but we still have an endCause — send minimal event so JS gets the code
      let fallback: [String: Any] = [
        "status": OMICallState.disconnected.rawValue,
        "code_end_call": endCause,
        "codeEndCall": endCause
      ]
      OmikitPlugin.instance?.sendEvent(withName: CALL_STATE_CHANGED, body: fallback)
    }
  }
  
  @objc fileprivate func callStateChanged(_ notification: NSNotification) {
    guard let userInfo = notification.userInfo,
          let call     = userInfo[OMINotificationUserInfoCallKey] as? OMICall,
          let callState = userInfo[OMINotificationUserInfoCallStateKey] as? Int else {
      return;
    }
    
    var dataToSend: [String: Any] = [
      "status": callState,
      "callInfo": "",
      "incoming": false,
      "callerNumber": "",
      "isVideo": false,
      "transactionId": "",
      "_id": "",
      "typeNumber": ""
    ]

    if(call != nil){
      if(call.isIncoming && callState == OMICallState.early.rawValue){
        dataToSend["status"] = OMICallState.incoming.rawValue
      }
      dataToSend["_id"] = String(describing: OmiCallModel(omiCall: call).uuid)
      dataToSend["incoming"] = call.isIncoming
      dataToSend["callerNumber"] = call.callerNumber
      dataToSend["isVideo"] = call.isVideo
      dataToSend["transactionId"] =   call.omiId
      dataToSend["typeNumber"] = OmiUtils.checkTypeNumber(phoneNumber: call.callerNumber ?? "")
    }
    
    if (callState != OMICallState.disconnected.rawValue) {
      OmikitPlugin.instance?.sendEvent(withName: CALL_STATE_CHANGED, body: dataToSend)
    }
    
    switch (callState) {
    case OMICallState.confirmed.rawValue:
      if call.isVideo {
        setupVideo()
      }
      isSpeaker = call.speaker
      lastStatusCall = "answered"
      OmikitPlugin.instance?.sendMuteStatus()
      // Answer succeeded — the in-flight guard is no longer needed (further taps are
      // stopped by the `.confirmed` check in joinCall). Clearing here also prevents a
      // stuck guard if the disconnect event for this call is ever missed.
      if answeringCallUUID == String(describing: call.uuid) {
        answeringCallUUID = nil
      }
      break
    case OMICallState.incoming.rawValue:
      guestPhone = call.callerNumber ?? ""
      break
    case OMICallState.disconnected.rawValue:
      tempCallInfo = getCallInfo(call: call)
      cleanupVideo()
      lastStatusCall = nil
      guestPhone = ""
      // Clear the answer guard only when THIS disconnected call is the one we were
      // answering — a different leg ending (e.g. a second concurrent call) must not
      // drop the guard on the call still being answered.
      if answeringCallUUID == String(describing: call.uuid) {
        answeringCallUUID = nil
      }
      var combinedDictionary: [String: Any] = dataToSend
      if (tempCallInfo != nil && tempCallInfo?.count ?? 0 > 0) {
        combinedDictionary.merge(tempCallInfo ?? [:], uniquingKeysWith: { (_, new) in new })
      }
      OmikitPlugin.instance?.sendEvent(withName: CALL_STATE_CHANGED, body: combinedDictionary )
      lastTimeCall = Date()
      // Keep tempCallInfo for callDealloc — it will clear after use
      break
    default:
      break
    }
  }
  
  private func getCallInfo(call: OMICall) -> [String: Any] {
    var direction = "outbound"
    if (guestPhone.count < 10) {
      direction = "inbound"
    }
    let user = OmiClient.getCurrentSip()
    let status = call.callState == .confirmed ? "answered" : "no_answered"
    let timeEnd = Int(Date().timeIntervalSince1970)
    return [
      "transaction_id" : call.omiId,
      "direction" : direction,
      "source_number" : user,
      "destination_number" : guestPhone,
      "time_start_to_answer" : call.createDate,
      "time_end" : timeEnd,
      "sip_user": user,
      "disposition" : lastStatusCall == nil ? "no_answered" : "answered",
      "code_end_call" : call.lastStatus,

      "transactionId" : call.omiId,
      "sourceNumber" : user,
      "destinationNumber" : guestPhone,
      "timeStartToAnswer" : call.createDate,
      "timeEnd" : timeEnd,
      "sipUser": user,
      "codeEndCall" : call.lastStatus
    ]
  }
  
  
  /// Start call
func startCall(_ phoneNumber: String, isVideo: Bool, completion: @escaping (_: String) -> Void) {
    let secondsSinceCurrentTime = lastTimeCall.timeIntervalSinceNow
    guestPhone = phoneNumber
    var isCompletionCalled = false // ✅ Biến kiểm soát callback để tránh gọi nhiều lần

    OmiClient.startCall(phoneNumber, isVideo: isVideo) { status in
        DispatchQueue.main.async {
            if isCompletionCalled { return } // ✅ Nếu callback đã gọi trước đó thì không thực hiện tiếp

            var dataToSend: [String: Any] = [
                "status": status.rawValue,
                "_id": "",
                "message": OmiUtils.messageCall(type: status.rawValue),
                "message_detail": OmiUtils.messageCallDetail(type: status.rawValue)
            ]

            // ✅ Kiểm tra và lấy ID cuộc gọi nếu có
            if let callCurrent = self.omiLib.getCurrentCall() {
                dataToSend["_id"] = String(describing: OmiCallModel(omiCall: callCurrent).uuid)
            }

            // ✅ Chuyển đổi Dictionary sang JSON
            if let jsonString = OmiUtils.convertDictionaryToJson(dictionary: dataToSend) {
                completion(jsonString)
            } else {
                completion("{\"status\": \"error\", \"message\": \"JSON conversion failed\"}")
            }

            isCompletionCalled = true // ✅ Đánh dấu callback đã được gọi
        }
    }
}
  
  
  /// Start call
  func startCallWithUuid(_ uuid: String, isVideo: Bool, completion: @escaping (_ : String) -> Void) {
    let phoneNumber = OmiClient.getPhone(uuid)
    if let phone = phoneNumber {
      guestPhone = phoneNumber ?? ""
        OmiClient.startCall(phone, isVideo: isVideo) {  statusCall in
          let callCurrent = self.omiLib.getCurrentCall()
          // completion(status.rawValue)
          var dataToSend: [String: Any] = [
            "status": statusCall.rawValue,
            "_id": "",
            "message": OmiUtils.messageCall(type: statusCall.rawValue),
            "message_detail": OmiUtils.messageCallDetail(type: statusCall.rawValue)
          ]
          if(callCurrent != nil){
            dataToSend["_id"] = String(describing: OmiCallModel(omiCall: callCurrent!).uuid)
          }
          if let jsonString = OmiUtils.convertDictionaryToJson(dictionary: dataToSend) {
            completion(jsonString)
          } else {
             completion("{\"status\": \"error\", \"message\": \"JSON conversion failed\"}")
          }
          return
          
        }
      
      return
    } else {
       var dataToSend: [String: Any] = [
            "status": 0,
            "_id": "",
            "message": "INVALID_UUID",
            "message_detail": "UUID does not exist"
          ]
          if let jsonString = OmiUtils.convertDictionaryToJson(dictionary: dataToSend) {
            completion(jsonString)
          } else {
           completion("{\"status\": \"error\", \"message\": \"JSON conversion failed\"}")
          }
          return
    }
  }
  
  func endAvailableCall() -> [String: Any] {
    guard let call = getAvailableCall() else {
      let callInfo = [
        "status": OMICallState.disconnected.rawValue,
      ]
      OmikitPlugin.instance?.sendEvent(withName: CALL_STATE_CHANGED, body: callInfo)
      return [:]
    }
    tempCallInfo = getCallInfo(call: call)
    omiLib.callManager.end(call)
    return tempCallInfo!
  }
  
  func endAllCalls() {
    omiLib.callManager.endAllCalls()
  }
  
  /// The call that is currently ringing and waiting to be answered.
  ///
  /// `getAvailableCall()` prefers the *confirmed* (already-talking) call, which is
  /// wrong for answering: with more than one concurrent call it would answer the
  /// active call instead of the one that is ringing. For join/answer we must pick
  /// the incoming leg. Scans all calls for an Incoming/Early one not yet answered;
  /// falls back to getAvailableCall() when the list is unavailable (maxCall = 1
  /// behaves exactly as before).
  func getIncomingCall() -> OMICall? {
    let allCalls = omiLib.callManager.getAllCalls() as? [OMICall] ?? []
    // A ringing call is Incoming or Early and not yet Confirmed/Disconnected.
    let ringing = allCalls.first { call in
      call.isIncoming &&
      (call.callState == .incoming || call.callState == .early ||
       call.callState == .connecting)
    }
    return ringing ?? getAvailableCall()
  }

  func joinCall() {
    guard let call = getIncomingCall() else {
      return
    }
    // Already talking — never re-answer a confirmed call.
    if call.callState == .confirmed {
      return
    }
    let uuid = String(describing: call.uuid)
    // Already asked OmiKit to answer this exact call — ignore repeated taps while
    // the answer is still in flight (call is Early/Connecting, not yet Confirmed).
    if answeringCallUUID == uuid {
      return
    }
    answeringCallUUID = uuid
    OmiClient.answerIncommingCall(call.uuid)
  }
  
  func sendDTMF(character: String) {
    guard let call = getAvailableCall() else {
      return
    }
    try? call.sendDTMF(character)
  }
  
  /// Toggle mute via CallKit so the native call UI (lock screen, banner) stays in sync.
  /// Completion fires after performSetMutedCallAction: updates call.muted — safe to read there.
  func toggleMute(completion: ((Error?) -> Void)? = nil) {
    guard let call = getAvailableCall() else {
      completion?(nil)
      return
    }
    omiLib.callManager.toggleMute(for: call) { error in
      completion?(error)
    }
  }
  
  /// Toogle hold
  func toggleHold() -> Bool {
    guard let call = getAvailableCall() else {
      return false // Không có cuộc gọi khả dụng
    }
    
    do {
      try call.toggleHold()
      return true // Thành công
    } catch {
      print("Error toggling hold: \(error)")
      return false // Thất bại
    }
  }
  
  /// Toogle speaker
  func toogleSpeaker() {
    let result = omiLib.callManager.audioController.toggleSpeaker();
    isSpeaker = result
    OmikitPlugin.instance?.sendSpeakerStatus()
  }
  
  func getAudioOutputs() -> [[String: String]] {
    return OmiClient.getAudioInDevices()
  }
  
  func setAudioOutputs(portType: String) {
    return OmiClient.setAudioOutputs(portType)
  }
  
  func getCurrentAudio() -> [[String: String]] {
    return OmiClient.getCurrentAudio()
  }

  // MARK: - Video Call (OMIVideoCallManager API)

  /// Setup video — only succeeds if containers are already set and in window.
  /// Does NOT defer or retry. Call setupVideoWithContainers() to create + setup in one step.
  @objc func setupVideo() {
    guard !isVideoSetup else {
      NSLog("📹 [RN-CallManager] setupVideo: already setup, skipping")
      return
    }
    guard let remote = self.remoteContainerView,
          let local = self.localContainerView,
          remote.window != nil else {
      NSLog("📹 [RN-CallManager] setupVideo: containers not ready or not in window")
      return
    }

    NSLog("📹 [RN-CallManager] setupVideo: calling OMIVideoCallManager.setupWithRemoteView")
    OMIVideoCallManager.shared().setup(withRemoteView: remote, localView: local)
    self.isVideoSetup = true
  }

  /// Cleanup video resources
  func cleanupVideo() {
    if isVideoSetup {
      OMIVideoCallManager.shared().cleanup()
      isVideoSetup = false
    }
    // Remove containers from window and clear references
    DispatchQueue.main.async { [weak self] in
      self?.remoteContainerView?.removeFromSuperview()
      self?.localContainerView?.removeFromSuperview()
      self?.remoteContainerView = nil
      self?.localContainerView = nil
      NSLog("📹 [RN-CallManager] cleanupVideo: removed video views from window")
    }
  }

  func toggleCamera() {
    OMIVideoCallManager.shared().toggleCamera()
  }

  func getCameraStatus() -> Bool {
    return OMIVideoCallManager.shared().isCameraOn
  }

  func switchCamera() {
    OMIVideoCallManager.shared().switchCamera()
  }
  
  func logout(completion: ((Bool) -> Void)? = nil) {
    sessionQueue.logout(completion: completion)
  }
  
  func getCurrentUser(completion: @escaping (([String: Any]) -> Void)) {
    if let sip = OmiClient.getCurrentSip() {
      getUserInfo(phone: sip, completion: completion)
    }  else {
      completion([:])
    }
  }
  
  func getGuestUser(completion: @escaping (([String: Any]) -> Void)) {
    getUserInfo(phone: guestPhone, completion: completion)
  }
  
  func getUserInfo(phone: String, completion: @escaping (([String: Any]) -> Void)) {
    if let account = OmiClient.getAccountInfo(phone) as? [String: Any] {
      completion(account)
    } else {
      completion([:])
    }
  }
  
  private func baseInfoFromCall(call: OMICall) -> [String: Any] {
    return [
      "callerNumber": call.callerNumber,
      "isVideo": call.isVideo,
      "transactionId": call.omiId,
    ]
  }
}


