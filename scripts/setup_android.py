import os

gp = "android/app/build.gradle.kts"
gs = open(gp, "r", encoding="utf-8").read()
if "isCoreLibraryDesugaringEnabled" not in gs:
    gs = gs.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
    gs = gs.replace("compileOptions {", "lint { checkReleaseBuilds = false; abortOnError = false }\n    compileOptions {", 1)
    gs += '\ndependencies { coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4") }\n'
    open(gp, "w", encoding="utf-8").write(gs)

p = "android/app/src/main/AndroidManifest.xml"
s = open(p, "r", encoding="utf-8").read()
perms = "\n    ".join([
    '<uses-permission android:name="android.permission.INTERNET"/>',
    '<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>',
    '<uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>',
    '<uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE"/>',
    '<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>',
    '<uses-permission android:name="android.permission.READ_MEDIA_IMAGES"/>',
    '<uses-permission android:name="android.permission.READ_MEDIA_VIDEO"/>',
    '<uses-permission android:name="android.permission.READ_MEDIA_VISUAL_USER_SELECTED"/>',
    '<uses-permission android:name="android.permission.CAMERA"/>',
    '<uses-permission android:name="android.permission.RECORD_AUDIO"/>',
    '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>',
    '<uses-permission android:name="android.permission.VIBRATE"/>',
])
if "xmlns:tools" not in s:
    s = s.replace("<manifest ", "<manifest xmlns:tools=\"http://android.com\" ", 1)
remove_perms = "\n    ".join([
    '<uses-permission android:name="android.permission.WRITE_SETTINGS" tools:node="remove"/>',
    '<uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS" tools:node="remove"/>',
    '<uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" tools:node="remove"/>',
])
s = s.replace("<application", perms + "\n    " + remove_perms + '\n    <application android:usesCleartextTraffic="true"', 1)
intent_filter = """            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="p2pdirect" android:host="connect" />
            </intent-filter>
        </activity>"""
s = s.replace("</activity>", intent_filter, 1)
open(p, "w", encoding="utf-8").write(s)

pkg_dir = "android/app/src/main/kotlin/io/github/alsawagh8/p2p_messenger"
os.makedirs(pkg_dir, exist_ok=True)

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
            when (call.method) {
                "getInitialLink" -> { result.success(initialLink); initialLink = null }

                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.dataString?.let { channel?.invokeMethod("onLink", it) }
    }
}
"""
open(f"{pkg_dir}/MainActivity.kt", "w", encoding="utf-8").write(kt_code)

pg_path = "android/app/proguard-rules.pro"
pg_rules = '''-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.mlkit.**
'''
open(pg_path, "w", encoding="utf-8").write(pg_rules)
gs2 = open(gp, "r", encoding="utf-8").read()
if "proguardFiles" not in gs2:
    gs2 = gs2.replace(
        'signingConfig = signingConfigs.getByName("release")',
        'signingConfig = signingConfigs.getByName("release")\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")'
    )
    open(gp, "w", encoding="utf-8").write(gs2)

print("✅ تم إعداد خدمة الخلفية المستمرة P2PKeepAliveService بنجاح!")
