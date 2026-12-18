import os

gp = "android/app/build.gradle.kts"
gs = open(gp, "r", encoding="utf-8").read()
if "isCoreLibraryDesugaringEnabled" not in gs:
    gs = gs.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
    gs += '\ndependencies { coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4") }\n'
    open(gp, "w", encoding="utf-8").write(gs)

p = "android/app/src/main/AndroidManifest.xml"
s = open(p, "r", encoding="utf-8").read()
perms = "\n    ".join([
    '<uses-permission android:name="android.permission.INTERNET"/>',
    '<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>',
    '<uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>',
    '<uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE"/>',
    '<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE"/>',
    '<uses-permission android:name="android.permission.CAMERA"/>',
    '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>',
    '<uses-permission android:name="android.permission.VIBRATE"/>',
])
s = s.replace("<application", perms + '\n    <application android:usesCleartextTraffic="true"', 1)
intent_filter = """            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="p2pdirect" android:host="connect" />
            </intent-filter>
        </activity>"""
s = s.replace("</activity>", intent_filter, 1)
open(p, "w", encoding="utf-8").write(s)

kt_path = "android/app/src/main/kotlin/io/github/alsawagh8/p2p_messenger/MainActivity.kt"
kt_code = """package io.github.alsawagh8.p2p_messenger

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private var initialLink: String? = null
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        initialLink = intent?.dataString
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "p2p_direct/deeplink")
        channel?.setMethodCallHandler { call, result ->
            if (call.method == "getInitialLink") {
                result.success(initialLink)
                initialLink = null
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.dataString?.let { link ->
            channel?.invokeMethod("onLink", link)
        }
    }
}
"""
open(kt_path, "w", encoding="utf-8").write(kt_code)
print("Android setup complete.")
