pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
        maven("https://jitpack.io") { content { includeModule("com.github.davidliu", "audioswitch") } }
    }
}

rootProject.name = "ComposeIM"
include(":app")
include(":thumbhash")
include(":im-compression")
include(":progressive-pixel-reveal")
include(":media-range-core")
include(":message-substring-search")
include(":im-protocol")
include(":im-network")
include(":im-client")
