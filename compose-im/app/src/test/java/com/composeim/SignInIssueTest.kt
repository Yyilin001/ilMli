package com.composeim

import com.composeim.client.Registration
import com.composeim.client.SignInIssue
import com.composeim.client.signInIssue
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SignInIssueTest {
    @Test fun credentialsUseUtf8ByteLimitsAndAccountAlphabet() {
        assertNull(signInIssue("a-0", "字".repeat(4)))
        assertNull(signInIssue("a".repeat(64), "a".repeat(1024)))
        for (bad in listOf("ab", "a".repeat(65), "名字1", "ab c")) {
            assertEquals(SignInIssue.ACCOUNT, signInIssue(bad, "a".repeat(12)))
        }
        for (bad in listOf("字".repeat(3) + "aa", "a".repeat(1025), "a".repeat(12) + '\u0000')) {
            assertEquals(SignInIssue.PASSWORD, signInIssue("abc", bad))
        }
    }

    @Test fun identityAcceptsOneAtPrefixAndNormalizesBeforeMeasuring() {
        fun error(handle: String, name: String) = signInIssue("abc", "a".repeat(12), Registration(handle, name))
        assertNull(error("@ABC_123", "e\u0301".repeat(40)))
        assertNull(error("a".repeat(32), "中文 名"))
        for (bad in listOf("@@abc", "a-b", "ab", "a".repeat(33))) {
            assertEquals(SignInIssue.PUBLIC_HANDLE, error(bad, "小林"))
        }
        for (bad in listOf("   ", "文".repeat(27), "a\nb", "a\u200bb")) {
            assertEquals(SignInIssue.DISPLAY_NAME, error("abc", bad))
        }
    }
}
