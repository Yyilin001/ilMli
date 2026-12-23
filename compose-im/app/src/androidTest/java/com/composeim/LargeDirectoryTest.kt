package com.composeim

import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.Test

class LargeDirectoryTest : NativeUiFixture() {
    @Test fun directory() = fixture { context, name, account, peer ->
        val id = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "通讯录")) }
        val api = account.contacts(id)
        try {
            val expected = runBlocking {
                (0..250).associate { index ->
                    val key = index.toString().padStart(3, '0')
                    val handle = "p$name$key"
                    val other = peer.signIn(handle, UUID.randomUUID().toString(), Registration(handle, "联系人 $key"))
                    val remote = peer.contacts(other)
                    remote.change(remote.prepare(remote.state(id.user), ContactAction.REQUEST))
                    api.change(api.prepare(api.state(other.user), ContactAction.ACCEPT))
                    if (index < 250) peer.signOut()
                    if (index % 25 == 0) android.util.Log.i("LargeContacts", "Created ${index + 1}")
                    other.user to "联系人 $key"
                }
            }
            val model = NativeModel(context, account)
            try {
                rule.setContent { NativeApp(model) }
                tap("联系人")
                rule.waitUntil(60000) {
                    val state = model.ui.value
                    !state.loadingContacts && !state.incompleteContacts && state.people.size == expected.size &&
                        state.people.all { it.display?.name != null }
                }
                val rows = model.ui.value.people
                check(rows.map { it.id } == expected.keys.toList())
                check(rows.all { it.status == RelationshipStatus.ACCEPTED && it.display?.name == expected[it.id] })
                runBlocking {
                    val store = PersonalSync(context, id)
                    val directory = store.contacts()
                    check(directory.blocked.isEmpty())
                    check(directory.relationships.size == expected.size)
                    check(directory.relationships.map { it.target }.toSet() == expected.keys)
                    val cursor = store.position()
                    check(cursor.applied > 500 && cursor.applied == cursor.acknowledged)
                }
                val list = rule.onNodeWithTag("contacts-list")
                list.performScrollToNode(hasText("联系人 250"))
                rule.onNodeWithText("联系人 250").assertIsDisplayed()
                list.performScrollToIndex(0)
                enter("contact-search", "Ｐ${name.uppercase()}２５０")
                waitFor(hasText("联系人 250"))
                rule.onNodeWithText("联系人 000").assertDoesNotExist()
                val unchanged = model.ui.value.people.first().display
                runBlocking {
                    val other = checkNotNull(peer.identity.value)
                    val profiles = peer.profiles(other)
                    check(profiles.update(ProfileChange(other.user, profiles.own().revision, "联系人 250 改名")) is ProfileOutcome.Updated)
                }
                waitFor(hasText("联系人 250 改名"))
                check(model.ui.value.people.first().display === unchanged)
                rule.onNodeWithContentDescription("清除搜索").performClick()
                waitFor(hasText("联系人 000"))
            } finally { model.viewModelScope.cancel() }
        } finally { runBlocking { peer.signOut(); account.signOut() } }
    }
}
