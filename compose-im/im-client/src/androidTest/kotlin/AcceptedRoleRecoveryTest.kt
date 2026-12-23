package com.composeim.client

import android.os.Bundle
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.network.RealtimeConnection
import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.Envelope
import com.composeim.protocol.generated.MessageSendOperationRecover
import java.net.URL
import java.util.UUID
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeTrue
import org.junit.Test

class AcceptedRoleRecoveryTest {
    @Test fun acceptedBeforeRevocation() = runBlocking {
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.containsKey("fixture") && args.containsKey("phase"))
        val name = checkNotNull(args.getString("fixture"))
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        val tls = fixtureTrust(args)
        val base = URL("https://localhost:" + args.getString("accountPort")!!.toInt())
        fun client(key: String) = AccountClient(CredentialVault(context, key + name), AccountHttp(base, tls),
            RealtimeConnection("localhost", args.getString("gatewayPort")!!.toInt(), tls))
        val sender = client("member")
        val peer = client("owner")
        val proof = context.getSharedPreferences("accepted-$name", 0)
        val text = "撤权前已送达 $name"
        if (args.getString("phase") == "send") {
            val member = sender.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "成员"))
            val owner = peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "群主"))
            val room = peer.groups(owner).create(GroupCreation(owner.user, "回执恢复", listOf(member.user)))
            val queue = MessageOutbox(context, member)
            val row = queue.enqueue(room, text)
            sender.withRealtime { session ->
                val policy = session.groupPolicy(room)
                check(GroupPermission.SEND_MESSAGES in policy.permissions.getValue(MemberRole.MEMBER))
                queue.deliver(row) { body ->
                    check(body.hasMessageSendOperation())
                    val result = session.request(body, Envelope.BodyCase.MESSAGE_SEND_OPERATION_RESULT)
                        .messageSendOperationResult
                    check(result.receipt.hasAccepted())
                    val accepted = result.receipt.accepted
                    val message = accepted.messageId.wireUuid()
                    val deny = GroupEdit.Policy(MemberRole.MEMBER, emptySet(), policy.revision)
                    check(peer.groupAdmin(owner).apply(GroupCommand(room, deny)) is GroupResult.Saved)
                    val latest = session.groupPolicy(room)
                    check(latest.revision == policy.revision + 1 && latest.permissions.getValue(MemberRole.MEMBER).isEmpty())
                    val history = RoomHistory(context, owner)
                    peer.withRealtime { history.synchronize(it, room) }
                    val seen = history.messages(room).single()
                    check(seen.id == message && seen.sequence == accepted.roomSequence && seen.sender == member.user && seen.text == text)
                    check(queue.pending().single() == row && queue.failed().isEmpty())
                    check(proof.edit().putString("operation", row.clientId.toString())
                        .putString("room", room.toString()).putString("message", message.toString())
                        .putLong("sequence", accepted.roomSequence).putLong("policy", latest.revision).commit())
                    // Keep the receipt outside MessageOutbox until the host kills this test process.
                    instrumentation.sendStatus(2, Bundle().apply { putString("boundary", "accepted") })
                    delay(60000)
                    error("Host did not terminate the process")
                }
            }
            error("Unexpected completion")
        }
        check(args.getString("phase") == "restore")
        val member = checkNotNull(sender.restore())
        val owner = checkNotNull(peer.restore())
        val queue = MessageOutbox(context, member)
        val row = queue.pending().single()
        val room = row.room
        check(room.toString() == proof.getString("room", null) && row.text == text)
        check(row.clientId.toString() == proof.getString("operation", null))
        val expected = Delivery.Sent(UUID.fromString(proof.getString("message", null)), proof.getLong("sequence", -1))
        val history = RoomHistory(context, member)
        sender.withRealtime { session ->
            val policy = session.groupPolicy(room)
            check(policy.revision == proof.getLong("policy", -1) && policy.permissions.getValue(MemberRole.MEMBER).isEmpty())
            var queries = 0
            val recovered = queue.deliver(row) { body ->
                check(body.hasMessageSendOperationRecover())
                val query = body.messageSendOperationRecover
                check(query.action == MessageSendOperationRecover.Action.QUERY && ++queries == 1)
                check(query.identity.operationId.wireUuid() == row.clientId && query.identity.roomId.wireUuid() == room)
                check(query.firstSubmissionDeadlineMs == row.deadline)
                session.request(body, Envelope.BodyCase.MESSAGE_SEND_OPERATION_RESULT).messageSendOperationResult
            }
            check(queries == 1 && recovered == expected)
            check(queue.pending().isEmpty() && queue.failed().isEmpty())
            check(MessageOutbox(context, member).deliver(row) { error("Replayed a settled send") } == expected)
            check(!queue.resolveFailed(row.clientId, retry = true))
            // Submit directly at the transport boundary to verify server authorization independently of the UI.
            val denied = queue.enqueue(room, "撤权后新操作")
            check(queue.deliver(session, denied) == Delivery.Rejected(SendRejection.PERMISSION_DENIED))
            check(queue.failed().single() == FailedMessage(denied, SendRejection.PERMISSION_DENIED))
            check(queue.resolveFailed(denied.clientId, retry = false))
            history.synchronize(session, room)
        }
        val recipient = RoomHistory(context, owner)
        peer.withRealtime { recipient.synchronize(it, room) }
        for (cache in listOf(history, recipient)) {
            val message = cache.messages(room).single()
            check(message.id == expected.message && message.sequence == expected.sequence &&
                message.sender == member.user && message.text == text)
        }
        check(queue.pending().isEmpty() && queue.failed().isEmpty())
        instrumentation.sendStatus(2, Bundle().apply {
            putString("acceptedGroup", "$room ${member.user} ${expected.message} ${expected.sequence}")
        })
        sender.signOut()
        peer.signOut()
        Unit
    }
}
