import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

val localProperties = Properties().apply {
    val file = rootProject.file("local.properties")
    if (file.isFile) {
        file.inputStream().use { load(it) }
    }
}

fun configValue(name: String, fallback: String): String {
    return providers.gradleProperty(name).orNull?.takeIf { it.isNotBlank() }
        ?: localProperties.getProperty(name)?.trim()?.takeIf { it.isNotBlank() }
        ?: fallback
}

fun endpoint(name: String, fallback: String): String {
    val value = configValue(name, fallback)
    require(value.matches(Regex("[a-zA-Z0-9.:/-]*")))
    return "\"" + value + "\""
}

android {
    namespace = "com.composeim"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.composeim.app"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "1.0.0"
        val port = configValue("IM_GATEWAY_PORT", "7443").toInt()
        require(port in 1..65535)
        buildConfigField("int", "GATEWAY_PORT", port.toString())
        buildConfigField("String", "LOCAL_JOB_CA", "\"\"")
        buildConfigField("String", "ACCOUNT_BASE", endpoint("IM_ACCOUNT_BASE_URL", ""))
        buildConfigField("String", "GATEWAY_HOST", endpoint("IM_GATEWAY_HOST", ""))

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    buildTypes {
        debug {
            providers.gradleProperty("imLocalJobCA").orNull?.let { ca ->
                require(ca.matches(Regex("[a-zA-Z0-9+/=]{1,16384}")))
                require(providers.gradleProperty("IM_ACCOUNT_BASE_URL").get().matches(Regex("https://localhost:[0-9]+")))
                require(providers.gradleProperty("IM_GATEWAY_HOST").get() == "localhost")
                buildConfigField("String", "LOCAL_JOB_CA", "\"$ca\"")
            }
            buildConfigField("String", "ACCOUNT_BASE", endpoint("IM_ACCOUNT_BASE_URL", "https://localhost"))
            buildConfigField("String", "GATEWAY_HOST", endpoint("IM_GATEWAY_HOST", "localhost"))
        }
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
        if (providers.gradleProperty("imBenchmark").orNull == "true") {
            create("benchmark") {
                initWith(getByName("release"))
                matchingFallbacks += "release"
                signingConfig = signingConfigs.getByName("debug")
                applicationIdSuffix = ".benchmark"
                isDebuggable = false
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        aidl = true
        compose = true
        buildConfig = true
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
        unitTests.all {
            it.testLogging {
                showStandardStreams = true
                events("passed", "skipped", "failed")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

val liveKitVersion = "2.32.0"

dependencies {
    implementation(project(":im-client"))
    implementation("androidx.media3:media3-transformer:1.9.4")
    implementation("com.google.zxing:core:3.4.1")
    val cameraVersion = "1.4.2"
    implementation("androidx.camera:camera-camera2:$cameraVersion")
    implementation("androidx.camera:camera-lifecycle:$cameraVersion")
    implementation("androidx.camera:camera-view:$cameraVersion")
    implementation("io.livekit:livekit-android") { version { strictly(liveKitVersion) } }
    implementation(project(":thumbhash"))
    implementation(project(":progressive-pixel-reveal"))
    androidTestImplementation(platform("androidx.compose:compose-bom:2025.12.00"))
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    androidTestImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.9.0")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    implementation(platform("androidx.compose:compose-bom:2025.12.00"))
    val nav3Version = "1.0.0"
    implementation("androidx.navigation3:navigation3-runtime:$nav3Version")
    implementation("androidx.navigation3:navigation3-ui:$nav3Version")
    implementation("org.jetbrains.kotlinx:kotlinx-collections-immutable:0.4.0")
    implementation("androidx.exifinterface:exifinterface:1.4.2")
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.lifecycle:lifecycle-viewmodel-ktx:2.8.7")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("io.coil-kt.coil3:coil-compose:3.1.0")
    implementation("io.coil-kt.coil3:coil-gif:3.1.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")

    debugImplementation("androidx.compose.ui:ui-tooling")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.9.0")
}

// Keep LiveKit's debounce interval, but serialize offers that have started negotiating.
androidComponents.onVariants { variant ->
    if (liveKitVersion != "2.32.0") return@onVariants
    variant.instrumentation.transformClassesWith(
        im.rtc.LiveKitNegotiation::class.java,
        com.android.build.api.instrumentation.InstrumentationScope.ALL
    ) {}
}

if (providers.gradleProperty("imBenchmark").orNull == "true") {
    composeCompiler {
        reportsDestination.set(layout.buildDirectory.dir("compose-reports"))
        metricsDestination.set(layout.buildDirectory.dir("compose-metrics"))
    }
}
