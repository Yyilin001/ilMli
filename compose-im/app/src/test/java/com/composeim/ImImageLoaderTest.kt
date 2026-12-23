package com.composeim

import com.composeim.media.ImImageKeys
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test
import java.util.UUID

class ImImageLoaderTest {

    @Test
    fun keysIsolateAccountsAndInvalidateOnRevisionOrMediaChange() {
        val accountA = UUID.fromString("00000000-0000-0000-0000-000000000001")
        val accountB = UUID.fromString("00000000-0000-0000-0000-000000000002")
        val user = UUID.fromString("00000000-0000-0000-0000-000000000010")
        val media1 = UUID.fromString("00000000-0000-0000-0000-000000000100")
        val media2 = UUID.fromString("00000000-0000-0000-0000-000000000200")

        // Deterministic same-key hit
        assertEquals(
            ImImageKeys.userAvatar(accountA, user, media1, 1L),
            ImImageKeys.userAvatar(accountA, user, media1, 1L),
        )
        // Cross-account isolation
        assertNotEquals(
            ImImageKeys.userAvatar(accountA, user, media1, 1L),
            ImImageKeys.userAvatar(accountB, user, media1, 1L),
        )
        // Avatar update (revision or mediaId change) busts cache immediately
        assertNotEquals(
            ImImageKeys.userAvatar(accountA, user, media1, 1L),
            ImImageKeys.userAvatar(accountA, user, media1, 2L),
        )
        assertNotEquals(
            ImImageKeys.userAvatar(accountA, user, media1, 1L),
            ImImageKeys.userAvatar(accountA, user, media2, 1L),
        )
    }

    @Test
    fun groupAvatarThumbnailAndStickerKeysStayDistinct() {
        val account = UUID.fromString("00000000-0000-0000-0000-000000000001")
        val room = UUID.fromString("00000000-0000-0000-0000-000000000020")
        val msg = UUID.fromString("00000000-0000-0000-0000-000000000030")
        val media = UUID.fromString("00000000-0000-0000-0000-000000000040")

        val group1 = ImImageKeys.groupAvatar(account, room, media, 1L)
        val group2 = ImImageKeys.groupAvatar(account, room, media, 2L)
        val thumbSm = ImImageKeys.messageThumbnail(account, room, msg, media, large = false)
        val thumbLg = ImImageKeys.messageThumbnail(account, room, msg, media, large = true)
        val sticker = ImImageKeys.stickerStill(account, media, "image/png")

        assertNotEquals(group1, group2)
        assertNotEquals(thumbSm, thumbLg)
        assertEquals(5, setOf(group1, group2, thumbSm, thumbLg, sticker).size)
    }
}
