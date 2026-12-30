package com.omikitpluginexample

import android.app.Application
import com.facebook.react.PackageList
import com.facebook.react.ReactApplication
import com.facebook.react.ReactHost
import com.facebook.react.ReactNativeHost
import com.facebook.react.ReactPackage
import com.facebook.react.defaults.DefaultNewArchitectureEntryPoint.load
import com.facebook.react.defaults.DefaultReactHost.getDefaultReactHost
import com.facebook.react.defaults.DefaultReactNativeHost
import com.facebook.react.soloader.OpenSourceMergedSoMapping
import com.facebook.soloader.SoLoader
import com.omikitplugin.OmikitPluginPackage
import vn.vihat.omicall.omisdk.OmiClient

class MainApplication : Application(), ReactApplication {

  override val reactNativeHost: ReactNativeHost =
      object : DefaultReactNativeHost(this) {
        override fun getPackages(): List<ReactPackage> {
          // Autolinking generates PackageList with all native modules
          // Manually add OmikitPluginPackage since autolinking is disabled for it
          val packages = PackageList(this).packages.toMutableList()
          packages.add(OmikitPluginPackage())
          return packages
        }

        override fun getJSMainModuleName(): String = "index"

        override fun getUseDeveloperSupport(): Boolean = BuildConfig.DEBUG

        override val isNewArchEnabled: Boolean = BuildConfig.IS_NEW_ARCHITECTURE_ENABLED
        override val isHermesEnabled: Boolean = BuildConfig.IS_HERMES_ENABLED
      }

  override val reactHost: ReactHost
    get() = getDefaultReactHost(applicationContext, reactNativeHost)

  override fun onCreate() {
    super.onCreate()

    // ----- On-Premise Endpoint Configuration (OmiSDK 2.7.0+) ------
    // Uncomment and fill in the customer's on-premise hosts to route SDK
    // traffic to self-hosted infrastructure instead of the default OMI cloud.
    // Each field is optional — set only what the customer overrides. Config is
    // persisted in SharedPreferences, so this call is only needed on first
    // install (subsequent launches read the saved values). MUST be called
    // BEFORE SoLoader.init / RN bootstrap to avoid the first SDK HTTP request
    // hitting default cloud endpoints.
    // OmiClient.setOnPremiseInfo(
    //   this,
    //   mobileSdkHost = "mobile-sdk.your-company.com",
    //   callEventHost = null,
    //   publicApiHost = "public-api.your-company.com",
    //   pushInfoHost  = "push-info.your-company.com",
    //   app2AppHost   = null,
    //   logUploadHost = "log.your-company.com",
    //   sipProxy      = "sip.your-company.com",
    //   stunServer    = "stun.your-company.com:3478",
    //   turnServer    = "turn.your-company.com:3478",
    //   turnUsername  = "YOUR_TURN_USERNAME",
    //   turnPassword  = "YOUR_TURN_PASSWORD",
    // )
    // Values saved by an earlier build stay on the device, so clear them while the block
    // above is commented out. Remove this line when you enable it.
    OmiClient.clearOnPremiseInfo(this)

    SoLoader.init(this, OpenSourceMergedSoMapping)
    if (BuildConfig.IS_NEW_ARCHITECTURE_ENABLED) {
      // If you opted-in for the New Architecture, we load the native entry point for this app.
      load()
    }
  }
}
