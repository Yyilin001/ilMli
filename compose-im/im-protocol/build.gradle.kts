plugins {
    kotlin("jvm")
    id("com.google.protobuf") version "0.9.5"
}

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}
kotlin { compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) } }

val realtime = rootProject.file("../Protocol/im_realtime")
sourceSets.main { proto { srcDir(realtime) } }

protobuf {
    protoc { artifact = "com.google.protobuf:protoc:4.33.0" }
    generateProtoTasks {
        all().configureEach { builtins { named("java") { option("lite") } } }
    }
}

val generateVersion by tasks.registering {
    val source = realtime.resolve("protocol_version.txt")
    val out = layout.buildDirectory.dir("generated/version")
    inputs.file(source)
    outputs.dir(out)
    doLast {
        val version = source.readText().trim().toInt()
        require(version in 1..255)
        out.get().file("WireVersion.kt").asFile.writeText(
            "package com.composeim.protocol\n\nconst val WIRE_VERSION = $version\n"
        )
    }
}
kotlin.sourceSets.main { kotlin.srcDir(generateVersion) }

dependencies {
    api("com.google.protobuf:protobuf-javalite:4.33.0")
    implementation(project(":im-compression"))
    testImplementation("junit:junit:4.13.2")
}
