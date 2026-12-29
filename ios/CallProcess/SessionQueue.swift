//
//  SessionQueue.swift
//  omikit-plugin
//

import CryptoKit
import Foundation

/// Runs login / logout one at a time.
///
/// A login for another user logs out (devices/remove + local wipe) first, then inits
/// (devices/add). A login for the current user only inits, which updates the device record:
/// removing it first would leave the device without a record, and so without pushes, until the
/// add is done.
///
/// A login never runs during a call, because that could drop the call. It waits for the
/// call to end. If the same user is already logged in, the caller gets its result at once and
/// the login is applied again after the call: an app opened by an incoming call usually awaits
/// the login before it shows the call screen.
///
/// All state is touched on the main queue only, and nothing here blocks it: OmiKit handles
/// incoming-call pushes and delivers the logout completion there. `apply` runs in the
/// background because OmiKit's login waits for its HTTP requests (up to 30 s each).
///
/// A logout that ends after the timeout is safe: since 1.12.7 OmiKit keeps a login made in the
/// meantime and registers the device again.
final class SessionQueue {
  typealias Logout = (_ completion: @escaping (Bool) -> Void) -> Void

  private struct Login {
    let identity: String
    let apply: () -> Bool
    /// nil when the caller already got its result.
    let completion: ((Bool) -> Void)?
    /// `logoutCount` when the login was made.
    let logoutCount: Int
  }

  private static let identityKey = "omikitplugin/loginIdentity"

  private let applyQueue = DispatchQueue(label: "omikit-plugin.login", qos: .userInitiated)
  private let logout: Logout
  private let isCallInProgress: () -> Bool
  private let timeout: TimeInterval
  private let pollInterval: TimeInterval
  private let defaults: UserDefaults
  private var pending: [() -> Void] = []
  private var isRunning = false
  /// Logins held back until there is no call, in the order they were made.
  private var waiting: [Login] = []
  private var isPolling = false
  private var logoutCount = 0

  /// User of the current session. Persisted: the app can be started by an incoming call.
  private var loggedInIdentity: String? {
    get { defaults.string(forKey: Self.identityKey) }
    set { defaults.set(newValue, forKey: Self.identityKey) }
  }

  /// - Parameter timeout: how long to wait for the logout before going on (Android uses 3 s too).
  init(
    timeout: TimeInterval = 3,
    pollInterval: TimeInterval = 0.5,
    defaults: UserDefaults = .standard,
    isCallInProgress: @escaping () -> Bool,
    logout: @escaping Logout
  ) {
    self.timeout = timeout
    self.pollInterval = pollInterval
    self.defaults = defaults
    self.isCallInProgress = isCallInProgress
    self.logout = logout
  }

  /// Logs out unless `identity` is already logged in, then calls `apply` on a background queue.
  /// `completion` is called exactly once: with the result of `apply`, with true when `identity`
  /// is already logged in and a call is in progress, or with false when a logout cancels a
  /// login that was still waiting for a call to end.
  func login(identity: String, apply: @escaping () -> Bool, completion: @escaping (Bool) -> Void) {
    onMain { [self] in
      if isCallInProgress(), loggedInIdentity == identity {
        // Only the newest repeat of this login is worth applying after the call.
        waiting.removeAll { $0.completion == nil }
        waiting.append(Login(identity: identity, apply: apply, completion: nil, logoutCount: logoutCount))
        completion(true)
      } else {
        waiting.append(Login(identity: identity, apply: apply, completion: completion, logoutCount: logoutCount))
      }
      startWaitingLogins()
    }
  }

  /// `completion` is called when the SDK is done, even if that takes longer than the timeout.
  func logout(completion: ((Bool) -> Void)? = nil) {
    onMain { [self] in
      logoutCount += 1
      let cancelled = waiting
      waiting = []
      enqueue { [self] in
        logoutOrTimeout(onLogout: completion) { self.finishJob() }
      }
      cancelled.forEach { $0.completion?(false) }
    }
  }

  private func startWaitingLogins() {
    guard !waiting.isEmpty else { return }
    guard isCallInProgress() else {
      let logins = waiting
      waiting = []
      logins.forEach { login in enqueue { [self] in run(login) } }
      return
    }
    guard !isPolling else { return }
    isPolling = true
    DispatchQueue.main.asyncAfter(deadline: .now() + pollInterval) { [self] in
      isPolling = false
      startWaitingLogins()
    }
  }

  private func run(_ login: Login) {
    // A call may have started while this login was behind another job.
    if isCallInProgress() {
      if login.logoutCount == logoutCount {
        waiting.append(login)
      } else {
        login.completion?(false)
      }
      finishJob()
      startWaitingLogins()
      return
    }
    if loggedInIdentity == login.identity {
      apply(login)
    } else {
      logoutOrTimeout { [self] in apply(login) }
    }
  }

  private func apply(_ login: Login) {
    applyQueue.async { [self] in
      let result = login.apply()
      DispatchQueue.main.async { [self] in
        // After a failure the next login starts from a clean session.
        loggedInIdentity = result ? login.identity : nil
        login.completion?(result)
        finishJob()
      }
    }
  }

  /// Hash of everything that decides which device record belongs to the session. Leave out what
  /// devices/add only updates (push token, password).
  static func identity(_ parts: String...) -> String {
    SHA256.hash(data: Data(parts.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
  }

  private func onMain(_ block: @escaping () -> Void) {
    if Thread.isMainThread { block() } else { DispatchQueue.main.async(execute: block) }
  }

  private func enqueue(_ job: @escaping () -> Void) {
    pending.append(job)
    runNext()
  }

  private func runNext() {
    guard !isRunning, !pending.isEmpty else { return }
    isRunning = true
    pending.removeFirst()()
  }

  private func finishJob() {
    isRunning = false
    runNext()
  }

  /// `next` must end with `finishJob()`.
  private func logoutOrTimeout(onLogout: ((Bool) -> Void)? = nil, then next: @escaping () -> Void) {
    loggedInIdentity = nil
    var isDone = false
    let finish = {
      guard !isDone else { return }
      isDone = true
      next()
    }
    logout { success in
      onLogout?(success)
      finish()
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: finish)
  }
}
