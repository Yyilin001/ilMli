plugins { kotlin("jvm") }

kotlin { compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) } }
java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}
dependencies { testImplementation("junit:junit:4.13.2") }
dependencies {
    api(project(":im-protocol"))
    api("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.9.0")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.9.0")
}

val testIdentity by tasks.registering(Exec::class) {
    val file = layout.buildDirectory.file("tls/loopback.p12").get().asFile
    outputs.file(file)
    doFirst {
        file.parentFile.mkdirs()
        if (file.exists()) file.delete()
    }
    commandLine(
        "${System.getProperty("java.home")}/bin/keytool", "-genkeypair", "-alias", "loopback",
        "-keystore", file, "-storetype", "PKCS12", "-storepass", "test-only",
        "-keyalg", "EC", "-dname", "CN=localhost", "-ext", "SAN=dns:localhost", "-validity", "365"
    )
}
tasks.test { dependsOn(testIdentity) }
