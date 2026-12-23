package com.composeim

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.filled.PersonAdd
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.composeim.client.ContactAction
import com.composeim.client.RelationshipStatus
import java.util.UUID
import kotlinx.collections.immutable.ImmutableList

@Composable
internal fun ContactShortcuts(people: ImmutableList<ContactRow>, requests: () -> Unit, groups: () -> Unit) {
    val incoming = remember(people) { people.count { it.status == RelationshipStatus.INCOMING } }
    val outgoing = remember(people) { people.count { it.status == RelationshipStatus.OUTGOING } }
    @Composable fun buttons(modifier: Modifier) {
        Shortcut("新的朋友", Icons.Default.PersonAdd, Color(0xFFE87919), requests,
            modifier.testTag("friend-requests").semantics {
                stateDescription = "收到 $incoming 条申请，已发出 $outgoing 条申请"
            }, incoming)
        Shortcut("我的群组", Icons.Default.Groups, Color(0xFF2876CF), groups, modifier.testTag("my-groups"))
    }
    BoxWithConstraints(Modifier.fillMaxWidth().padding(horizontal = 16.dp)) {
        if (LocalDensity.current.fontScale > 1.4f || maxWidth < 328.dp) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { buttons(Modifier.fillMaxWidth()) }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { buttons(Modifier.weight(1f)) }
        }
    }
}

@Composable
private fun Shortcut(title: String, icon: ImageVector, tint: Color, open: () -> Unit, modifier: Modifier, count: Int = 0) {
    val palette = currentImPalette()
    Surface(
        onClick = open,
        modifier = modifier,
        shape = androidx.compose.foundation.shape.RoundedCornerShape(18.dp),
        color = palette.cardSurface,
        border = androidx.compose.foundation.BorderStroke(0.75.dp, palette.hairline),
    ) {
        Row(
            Modifier.heightIn(min = 64.dp).padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            BadgedBox(badge = {
                if (count > 0) ImUnreadBadge(count, Modifier.clearAndSetSemantics {})
            }) {
                ImSettingsIconBadge(icon, tint, size = 36.dp)
            }
            Text(
                title,
                style = MaterialTheme.typography.titleSmall,
                fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
                color = palette.ink,
            )
        }
    }
}

@Composable
internal fun FriendRequests(state: ClientState, model: NativeModel, scroll: LazyListState, add: () -> Unit) {
    val palette = currentImPalette()
    ObserveContacts(state, scroll, model)
    val incoming = remember(state.people) { state.people.filter { it.status == RelationshipStatus.INCOMING } }
    val outgoing = remember(state.people) { state.people.filter { it.status == RelationshipStatus.OUTGOING } }
    var withdrawing by rememberSaveable { mutableStateOf<UUID?>(null) }
    var inspecting by rememberSaveable { mutableStateOf<UUID?>(null) }
    withdrawing?.let { target ->
        val name = outgoing.find { it.id == target }?.display?.name ?: target.toString().take(8)
        ConfirmDialog("撤销好友申请", "撤销发给 $name 的好友申请？", { withdrawing = null }) {
            model.manage(target, ContactAction.REMOVE, withdraw = true)
        }
    }
    inspecting?.let { target ->
        val row = state.people.find { it.id == target && it.status != RelationshipStatus.ACCEPTED }
        if (row == null) LaunchedEffect(target) { inspecting = null }
        else AlertDialog(onDismissRequest = { inspecting = null }, title = { Text("好友资料") },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    ContactIdentity(row, model, Modifier.fillMaxWidth())
                    Text(
                        if (row.status == RelationshipStatus.INCOMING) "请求添加你为好友" else "等待对方验证",
                        color = palette.muted,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            }, confirmButton = { TextButton({ inspecting = null }) { Text("关闭") } })
    }
    LazyColumn(
        Modifier.fillMaxSize().testTag("requests-list"),
        state = scroll,
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (state.loadingContacts) item("loading") { LinearProgressIndicator(Modifier.fillMaxWidth(), color = palette.ink) }
        if (state.incompleteContacts) item("retry") {
            ImGroupedCard {
                ListItem(
                    headlineContent = { Text("部分联系人资料加载失败") },
                    trailingContent = { TextButton(model::people) { Text("重试") } },
                    colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                )
            }
        }
        if (incoming.isEmpty() && outgoing.isEmpty() && !state.loadingContacts) item("empty") {
            Column(
                Modifier.fillMaxWidth().padding(vertical = 24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                ImEmptyState(
                    icon = Icons.Default.PersonAdd,
                    title = "暂无好友申请",
                    subtitle = "收到和发出的好友申请都会显示在这里。",
                )
                Button(
                    onClick = add,
                    shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = palette.primaryButtonBg, contentColor = palette.primaryButtonFg),
                ) { Text("添加好友") }
            }
        }
        fun section(title: String, rows: List<ContactRow>) {
            if (rows.isEmpty()) return
            item(title, "section") {
                ImSectionHeader("$title · ${rows.size}", Modifier.semantics { heading() })
            }
            items(rows, key = { it.id.toString() }, contentType = { it.status }) { row ->
                ImGroupedCard(Modifier.testTag("request-${row.id}")) {
                    ContactIdentity(row, model, Modifier.clickable(onClickLabel = "查看好友资料") { inspecting = row.id })
                    if (row.status == RelationshipStatus.OUTGOING) {
                        Text(
                            "等待对方验证",
                            Modifier.padding(horizontal = 16.dp, vertical = 2.dp),
                            style = MaterialTheme.typography.bodySmall,
                            color = palette.muted,
                        )
                    }
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp),
                        horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.End),
                    ) {
                        if (row.status == RelationshipStatus.INCOMING) {
                            TextButton(
                                onClick = { model.respond(row.id, false) },
                                enabled = state.online,
                                colors = ButtonDefaults.textButtonColors(contentColor = palette.dangerTint),
                            ) { Text("拒绝") }
                            Button(
                                onClick = { model.respond(row.id, true) },
                                enabled = state.online,
                                shape = androidx.compose.foundation.shape.RoundedCornerShape(12.dp),
                                colors = ButtonDefaults.buttonColors(
                                    containerColor = palette.primaryButtonBg,
                                    contentColor = palette.primaryButtonFg,
                                ),
                            ) { Text("接受") }
                        } else {
                            TextButton(
                                onClick = { withdrawing = row.id },
                                enabled = state.online,
                                colors = ButtonDefaults.textButtonColors(contentColor = palette.dangerTint),
                            ) { Text("撤销申请") }
                        }
                    }
                }
            }
        }
        section("收到的申请", incoming)
        section("已发出的申请", outgoing)
    }
}
