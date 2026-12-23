package com.composeim

import org.junit.Assert.*
import org.junit.Test

class ContactLinkTest {
    @Test fun canonicalAndLegacyCardFormats() {
        assertEquals("iim://add-friend?handle=person_9", contactLink(" @Person_9 "))
        for (input in listOf("iim://add-friend?handle=person_9", "IIM://USER/%40PERSON_9/",
            "iim://add-friend/Person_9", " iim://user?handle=%40Person_9 ")) {
            assertEquals("person_9", contactHandle(input))
        }
        assertEquals("a".repeat(32), contactHandle(contactLink("a".repeat(32))))
    }

    @Test fun rejectUnrelatedCodesAndInvalidPublicIds() {
        for (value in listOf("","ab","a".repeat(33),"@@user","bad-name","a.b","abc def","中文账号","%40%40user")) {
            assertNull(contactHandle("iim://add-friend?handle=$value"))
            assertThrows(IllegalArgumentException::class.java) { contactLink(value) }
        }
        for (input in listOf("name", "iim://group-invite?token=" + "x".repeat(43), "https://user/name",
            "iim://name@user/name", "iim://user:8080/name", "iim://user/a/b", "iim://user?handle=%",
            "iim://user?handle=foo%26bar", "iim://user?handle=a+b")) assertNull(contactHandle(input))
    }
}
