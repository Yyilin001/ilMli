package com.composeim.client

import android.os.SystemClock
import com.composeim.protocol.wireBytes
import com.composeim.protocol.generated.*
import com.composeim.protocol.generated.Envelope.BodyCase
import java.util.UUID
import kotlinx.coroutines.*
import kotlinx.coroutines.channels.Channel
import org.junit.Assert.*
import org.junit.Test

class ProfileHintsTest {
    @Test fun replaceViewIgnoreOldFramesAndRefreshOnlyChangedVersions() = runBlocking {
        withTimeout(8000) {
            val viewer = Identity(UUID.randomUUID(), UUID.randomUUID())
            val stream = UUID.randomUUID()
            val user = UUID.randomUUID()
            val hints = ProfileHints(viewer)
            val views = Channel<AuthorPresentationInterests>(4)
            val ended = Channel<AuthorPresentationEnd>(4)
            val worker = launch {
                hints.run(stream) { request, expected ->
                    val reply = Envelope.newBuilder()
                    when (expected) {
                        BodyCase.AUTHOR_PRESENTATION_STARTED -> reply.authorPresentationStarted = request.authorPresentationStart
                        BodyCase.AUTHOR_PRESENTATION_INTERESTS_RECEIVED -> {
                            views.send(request.authorPresentationInterests)
                            reply.authorPresentationInterestsReceived = request.authorPresentationInterests
                        }
                        BodyCase.AUTHOR_PRESENTATION_ENDED -> {
                            val end = request.authorPresentationEnd
                            ended.send(end)
                            reply.setAuthorPresentationEnded(AuthorPresentationEnded.newBuilder()
                                .setStreamId(end.streamId).setViewId(end.viewId))
                        }
                        else -> error("Unexpected request")
                    }
                    reply.build()
                }
            }
            val profile = Profile(user, 3, 2, "active", null, "显示名称", null)
            val current = ProfileResult.Visible(profile, "备注", SystemClock.elapsedRealtime() + 15000, viewer, aliasRevision = 4)
            val events = Channel<Unit>(16)
            fun observe() = launch { hints.changes(user) { current }.collect { events.send(Unit) } }
            val first = observe()
            events.receive()
            val old = views.receive()
            assertEquals(1, old.keysCount)
            assertTrue(old.getKeys(0).directConversation)
            first.cancelAndJoin()
            assertEquals(old.viewId, ended.receive().viewId)
            val second = observe()
            events.receive()
            val fresh = views.receive()
            assertNotEquals(old.viewId, fresh.viewId)
            fun delta(sequence: Long, revision: Long) = AuthorPresentationDelta.newBuilder()
                .setViewId(fresh.viewId).setStreamId(stream.wireBytes()).setSequence(sequence)
                .setActorUserId(viewer.user.wireBytes()).setDeviceId(viewer.device.wireBytes())
                .addResults(ProfilePresentationBatchEntryWire.newBuilder().setPresentation(
                    AuthorizedProfilePresentationEntryWire.newBuilder()
                        .setLease(PresentationAccessLeaseWire.newBuilder().setKey(fresh.getKeys(0)))
                        .setView(ProfileViewWire.newBuilder().setRevision(revision).setVisibilityRevision(2))
                        .setContactAlias(ContactAliasPresentationWire.newBuilder().setRevision(4))))
            hints.receive(delta(1, 4).setViewId(old.viewId).build())
            hints.receive(delta(1, 4).setDeviceId(UUID.randomUUID().wireBytes()).build())
            hints.receive(delta(1, 3).build())
            hints.receive(delta(2, 4).build())
            hints.receive(delta(2, 4).build())
            events.receive()
            assertNull(withTimeoutOrNull(100) { events.receive() })
            second.cancelAndJoin()
            assertEquals(fresh.viewId, ended.receive().viewId)
            // One person, three distinct authorities, two consumers of the same membership.
            val room = UUID.randomUUID()
            val other = UUID.randomUUID()
            val refreshed = Channel<String>(16)
            fun observeRoom(id: UUID, label: String) = launch {
                hints.members(id, listOf(user)) { current }.collect { refreshed.send(label) }
            }
            val one = observeRoom(room, "row")
            val two = observeRoom(room, "panel")
            val three = observeRoom(other, "other")
            val contacts = launch { hints.contacts(listOf(user)) { current }.collect { refreshed.send("contact") } }
            val all = views.receive()
            assertEquals(3, all.keysCount)
            assertEquals(1, all.keysList.count { it.relationship })
            val scoped = all.keysList.single { it.roomId == room.wireBytes() }
            fun change(seq: Long, key: ProfilePresentationKey, nicknameVersion: Long) {
                val frame = delta(seq, 3).setViewId(all.viewId)
                val entry = frame.getResults(0).presentation.toBuilder()
                    .setLease(PresentationAccessLeaseWire.newBuilder().setKey(key))
                    .setGroupMember(GroupMemberPresentationWire.newBuilder().setRevision(nicknameVersion))
                frame.setResults(0, ProfilePresentationBatchEntryWire.newBuilder().setPresentation(entry))
                hints.receive(frame.build())
            }
            change(1, scoped, 1)
            assertEquals(setOf("panel", "row"), setOf(refreshed.receive(), refreshed.receive()))
            one.cancelAndJoin()
            change(2, scoped, 2)
            assertEquals("panel", refreshed.receive())
            assertNull(withTimeoutOrNull(100) { refreshed.receive() })
            two.cancelAndJoin()
            val rest = views.receive()
            assertEquals(2, rest.keysCount)
            assertFalse(rest.keysList.contains(scoped))
            change(3, scoped, 3)
            assertNull(withTimeoutOrNull(100) { refreshed.receive() })
            contacts.cancelAndJoin()
            three.cancelAndJoin()
            assertEquals(all.viewId, ended.receive().viewId)
            worker.cancelAndJoin()
        }
    }
}
