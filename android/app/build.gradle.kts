plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Firma fija de MiSan: la guarda el servidor y el flujo «Android · APK» la trae solo para compilar
// (ver infra/firma_android.sh). Llega por variables de entorno; sin ellas se firma con la llave de pruebas.
val firmaAlmacen: String? = System.getenv("MISAN_FIRMA_ALMACEN")?.takeIf { it.isNotBlank() }
val firmaClave: String? = System.getenv("MISAN_FIRMA_CLAVE_ARCHIVO")?.takeIf { it.isNotBlank() }
    ?.let { file(it).readText().trim() }

android {
    namespace = "com.misanrd.misan"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.misanrd.misan"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Anfitrión de la app de este entorno para los App Links del manifiesto (el flujo de la APK exporta APP_HOST).
        manifestPlaceholders["appHost"] = System.getenv("APP_HOST")?.takeIf { it.isNotBlank() } ?: "app.misan.do"
    }

    signingConfigs {
        if (firmaAlmacen != null && firmaClave != null) {
            create("misan") {
                storeFile = file(firmaAlmacen)
                storeType = "pkcs12"
                storePassword = firmaClave
                keyAlias = System.getenv("MISAN_FIRMA_ALIAS")?.takeIf { it.isNotBlank() } ?: "misan"
                keyPassword = firmaClave
            }
        }
    }

    buildTypes {
        release {
            // Con la firma fija, una APK nueva se instala encima de la anterior. Sin ella (compilar en casa),
            // la llave de pruebas: sirve para probar, pero obliga a desinstalar antes.
            signingConfig = signingConfigs.findByName("misan") ?: signingConfigs.getByName("debug")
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
