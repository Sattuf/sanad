import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// مفتاح توقيع المتجر من android/key.properties (خارج Git) — https://flutter.dev/to/reference-keystore
// بدونه يُرفض بناء الإصدار (الحراسة أدناه)، إلا بـ SANAD_DEV_RELEASE=1 فيُوقَّع بمفتاح التطوير ويُبلغ عنه فحص MobSF
val keystoreProperties = Properties().apply {
    rootProject.file("key.properties").takeIf { it.exists() }?.inputStream()?.use(::load)
}

android {
    namespace = "app.sanad"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications يحتاج desugaring للجدولة على إصدارات أندرويد القديمة
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "app.sanad"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystoreProperties.isNotEmpty()) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }
}

// ── حراسة بناء النشر ──────────────────────────────────────────────────────────
// بلا android/key.properties يُوقَّع الإصدار بمفتاح التطوير، وبلا SANAD_API_BASE يتجه التطبيق إلى http://localhost:5080
// (lib/core/audio.dart). كلاهما يُنتج حزمة تبدو سليمة ولا تصلح للنشر، فيُرفض البناء قبل أن تبدأ أي مهمة.
// الاستثناء المعلن: SANAD_DEV_RELEASE=1 لبناء إصدار غير منشور (فحص MobSF وقياس الحجم في CI).
// القيم تصل من `flutter build … --dart-define` في خاصية dart-defines: عناصر KEY=VALUE بترميز base64 تفصلها فواصل.
val dartDefines: Map<String, String> = ((project.findProperty("dart-defines") as String?) ?: "")
    .split(",")
    .filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }
    .filter { it.contains("=") }
    .associate { it.substringBefore("=") to it.substringAfter("=") }

gradle.taskGraph.whenReady {
    val publishing = allTasks.any { it.project == project && it.name in setOf("assembleRelease", "bundleRelease") }
    if (publishing && System.getenv("SANAD_DEV_RELEASE") != "1") {
        val problems = mutableListOf<String>()
        if (keystoreProperties.isEmpty()) {
            problems += "android/key.properties غير موجود: الإصدار سيُوقَّع بمفتاح التطوير ولن يقبله المتجر."
        } else if (keystoreProperties.getProperty("storeFile")?.let { file(it).exists() } != true) {
            problems += "storeFile في android/key.properties لا يشير إلى ملف مفتاح موجود."
        }
        val apiBase = dartDefines["SANAD_API_BASE"].orEmpty()
        // الإصدار بلا خادم (SANAD_SERVERLESS=true) لا يتصل بخادم سند أصلاً، فلا يلزمه عنوان
        if (dartDefines["SANAD_SERVERLESS"] != "true" && !apiBase.startsWith("https://")) {
            problems += "SANAD_API_BASE يجب أن يكون عنوان https للخادم (--dart-define=SANAD_API_BASE=https://…) أو SANAD_SERVERLESS=true؛ القيمة الحالية: «$apiBase»."
        }
        if (problems.isNotEmpty()) {
            throw GradleException(
                "بناء الإصدار مرفوض — لا يصلح للنشر:\n- " + problems.joinToString("\n- ") +
                    "\nراجع docs/flutter-beta-checklist.md. لبناء إصدار تجريبي غير منشور: SANAD_DEV_RELEASE=1.",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
