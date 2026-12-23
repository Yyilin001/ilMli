package com.composeim

import org.junit.Test

class DownloadPolicyTest {
    @Test fun automaticDownloadsRequireExplicitCategoriesAndBoundedKnownLength() {
        val image = com.composeim.client.FileCategory.IMAGE
        check(!DownloadPolicy().admits(image, 1))
        val policy = DownloadPolicy(automatic = setOf(image), limitMiB = 1)
        check(!policy.admits(image, 0))
        check(policy.admits(image, 1_048_576))
        check(!policy.admits(image, 1_048_577))
        check(!policy.admits(com.composeim.client.FileCategory.VIDEO, 100))
    }

    @Test fun manualDownloadsRespectIndependentRestrictions() {
        for (cellular in listOf(false, true)) for (saver in listOf(false, true)) {
            check(DownloadPolicy().permits(cellular, saver))
            check(DownloadPolicy(cellular = false).permits(cellular, saver) == !cellular)
            check(DownloadPolicy(constrained = false).permits(cellular, saver) == !saver)
            check(DownloadPolicy(false, false).permits(cellular, saver) == !(cellular || saver))
        }
    }
}
