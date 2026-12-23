package com.composeim

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.*
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.semantics.Role
import kotlinx.collections.immutable.PersistentSet
import kotlinx.collections.immutable.toPersistentSet
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.composeim.client.*
import java.util.UUID

private fun MemberRole.title() = when (this) {
    MemberRole.OWNER -> "群主"
    MemberRole.ADMIN -> "管理员"
    MemberRole.MEMBER -> "成员"
}

private fun GroupPermission.title() = when (this) {
    GroupPermission.SEND_MESSAGES -> "发送消息"
    GroupPermission.INVITE_MEMBERS -> "邀请成员"
    GroupPermission.REMOVE_MEMBERS -> "移除成员"
    GroupPermission.CHANGE_MEMBER_ROLES -> "管理成员角色"
    GroupPermission.PIN_MESSAGES -> "置顶消息"
    GroupPermission.MANAGE_ANNOUNCEMENTS -> "管理公告"
    GroupPermission.MODERATE_MESSAGES -> "管理消息"
    GroupPermission.MUTE_MEMBERS -> "禁言成员"
}

private fun GroupEdit.Policy.summary() = "允许的操作为 " +
    GroupPermission.entries.filter { it.name.lowercase() in values }.joinToString("、") { it.title() }.ifEmpty { "无" }

private fun ClientState.member(id: UUID) = if (id == this.id?.user) "我"
    else people.find { it.id == id }?.display?.name ?: id.toString().take(8)

@Composable
internal fun GroupConfirmation(command: GroupCommand, state: ClientState, dismiss: () -> Unit, save: (GroupCommand) -> Unit) {
    val group = state.rooms.find { it.entry.room == command.room }?.title() ?: "当前群聊"
    val (title, detail) = when (val edit = command.edit) {
        is GroupEdit.Redact -> "移除群消息" to ("将从群聊中移除这条消息，所有成员都将无法查看。\n" +
            (state.messages.find { it.id == edit.message }?.quotation()?.take(100) ?: edit.message.toString()))
        is GroupEdit.Pin -> (if (edit.pinned) "置顶消息" else "取消置顶") to
            (state.messages.find { it.id == edit.message }?.quotation()?.take(100) ?: edit.message.toString())
        is GroupEdit.Announcement -> if (edit.body.isEmpty()) "清空公告" to "所有成员都将看不到原公告"
            else "发布公告" to edit.body
        is GroupEdit.Policy -> "更新${edit.role.title()}权限" to edit.summary()
        is GroupEdit.Role -> "修改成员角色" to "将 ${state.member(edit.target)}（${edit.target}）设为${edit.role.title()}"
        is GroupEdit.Membership -> if (edit.add) "添加成员" to "邀请 ${state.member(edit.target)}（${edit.target}）加入群聊"
            else "退出群聊" to "退出后将无法再接收此群的消息。"
        is GroupEdit.Moderate -> (edit.until?.let { "禁言至 " + clockTime(it) } ?: "移出群聊") to
            "${state.member(edit.target)}（${edit.target}）"
        is GroupEdit.Transfer -> "转让群主" to "将群主转让给 ${state.member(edit.target)}（${edit.target}），你将失去群主权限。"
        is GroupEdit.Dissolve -> "解散群聊" to "所有成员将失去此群聊的访问权限，操作无法撤销。"
    }
    val pending = command.operation == state.pendingGroup?.operation
    ConfirmDialog(if (pending) "继续确认 · $title" else title,
        "$group\n$detail" + if (pending) "\n将核对原操作，尚未执行且仍有效时会继续提交。" else "", dismiss) { save(command) }
}

@Composable
internal fun GroupPanel(room: UUID, state: ClientState, model: NativeModel) {
    // Keep the text and its original baseline across transient roster reloads.
    // The confirmation itself must be recreated under the new permissions.
    var revision by rememberSaveable { mutableStateOf<Long?>(null) }
    var draft by rememberSaveable(stateSaver = announcementSaver) { mutableStateOf("") }
    fun loadAnnouncement() {
        revision = state.board.revision
        draft = state.board.body
    }
    fun discard() {
        revision = null
        draft = ""
    }
    val roster = state.roster ?: return
    val policy = state.policy ?: return
    if (state.memberPanel != MemberPanel.READY || roster.room != room) return
    val access = state.groupAccess(room)
    val allowed = roster.actorRole == MemberRole.OWNER ||
        GroupPermission.MANAGE_ANNOUNCEMENTS in policy.permissions[roster.actorRole].orEmpty()
    key(roster.revision, policy.revision) {
        GroupMemberDialog(roster, state, model, ::loadAnnouncement)
        val baseline = revision
        if (baseline != null && (!allowed || state.pendingGroup != null)) {
            SideEffect { discard() }
        } else if (baseline != null && access != null && roster.revision >= access.membership &&
            policy.revision >= access.policyRevision) {
            AnnouncementEditor(room, state, baseline, draft, { draft = it }, ::loadAnnouncement, ::discard) {
                discard()
                model.saveGroup(it, access)
            }
        }
    }
}

@Composable
private fun GroupMemberDialog(roster: GroupRoster, state: ClientState, model: NativeModel, editAnnouncement: () -> Unit) {
    var confirm by remember(roster.room) { mutableStateOf<GroupCommand?>(null) }
    val nickname = state.nickname?.takeIf { it.room == roster.room && it.user == state.id?.user }
    var inviting by remember(roster.room) { mutableStateOf(false) }
    var selectedRole by rememberSaveable { mutableStateOf<MemberRole?>(null) }
    val scroll = rememberLazyListState()
    val names = memberNames(roster.room, model, state, scroll, remember(roster, state.id) {
        roster.roles.keys.filterNot { it == state.id?.user }.associateBy { it.toString() }
    }, roster.revision)
    val owner = roster.actorRole == MemberRole.OWNER
    val pending = state.pendingGroup
    fun allowed(permission: GroupPermission) = owner || permission in state.policy?.permissions?.get(roster.actorRole).orEmpty()
    fun ask(edit: GroupEdit) { confirm = GroupCommand(roster.room, edit) }
    val palette = currentImPalette()
    AlertDialog(
        onDismissRequest = { model.members(null) },
        containerColor = palette.elevatedSurface,
        titleContentColor = palette.ink,
        textContentColor = palette.ink,
        title = {
            Text(
                "群成员（${roster.roles.size}）",
                fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
            )
        },
        text = {
            LazyColumn(
                Modifier.testTag("group-members"),
                state = scroll,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                state.rooms.find { it.entry.room == roster.room }?.let { conversation ->
                    item { GroupPhotoView(conversation, state, model, manage = true) }
                }
                item {
                    Surface(
                        shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
                        color = palette.fieldSurface,
                        border = androidx.compose.foundation.BorderStroke(0.75.dp, palette.hairline),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(Modifier.padding(horizontal = 8.dp, vertical = 4.dp)) {
                            TextButton({ model.names?.open(NameTarget(NameKind.NICKNAME, roster.room)) }, enabled = nickname != null) {
                                Text("我的群昵称")
                                nickname?.name?.let { Text(" · $it", maxLines = 1, color = palette.muted) }
                            }
                            if (pending != null) {
                                TextButton({ confirm = pending }) { Text("核对未确认的群操作", color = palette.accentOrange) }
                            }
                        }
                    }
                }
                item {
                    Surface(
                        shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
                        color = palette.fieldSurface,
                        border = androidx.compose.foundation.BorderStroke(0.75.dp, palette.hairline),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text("群公告", style = MaterialTheme.typography.titleSmall, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold, color = palette.ink)
                            Text(state.board.body.ifEmpty { "暂无公告" }, style = MaterialTheme.typography.bodySmall, color = palette.muted)
                            if (allowed(GroupPermission.MANAGE_ANNOUNCEMENTS)) {
                                TextButton(editAnnouncement, enabled = pending == null, contentPadding = PaddingValues(horizontal = 0.dp)) { Text("编辑公告") }
                            }
                        }
                    }
                }
                items(state.board.pinned.toList()) { message ->
                    Surface(
                        shape = androidx.compose.foundation.shape.RoundedCornerShape(12.dp),
                        color = palette.fieldSurface,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        TextButton({ model.members(null); model.locate(roster.room, message) }, Modifier.fillMaxWidth()) {
                            Text("置顶 · " + (state.messages.find { it.id == message }?.quotation()
                                ?: message.toString().take(8)), maxLines = 2, modifier = Modifier.fillMaxWidth())
                        }
                    }
                }
                if (allowed(GroupPermission.INVITE_MEMBERS)) item {
                    TextButton({
                        model.members(null)
                        model.invitations?.open(InviteScreen.Manage(roster.room))
                    }) { Text("群邀请与审批") }
                }
                if (pending == null && allowed(GroupPermission.INVITE_MEMBERS)) {
                    item { TextButton({ inviting = !inviting }) { Text(if (inviting) "收起联系人" else "添加成员") } }
                    if (inviting) {
                        val candidates = state.people.filter { it.status == RelationshipStatus.ACCEPTED && it.id !in roster.roles }
                        if (candidates.isEmpty()) item { Text("暂无可添加的好友", color = palette.muted, style = MaterialTheme.typography.bodySmall) }
                        items(candidates, key = { "invite-" + it.id }) { contact ->
                            TextButton({ ask(GroupEdit.Membership(contact.id, roster.revision, true)) }) {
                                Text(state.member(contact.id))
                            }
                        }
                    }
                }
                items(roster.roles.keys.toList(), key = { it.toString() }) { member ->
                    val role = roster.roles.getValue(member)
                    val memberName = if (member == state.id?.user) "我" else names[member]?.name ?: member.toString().take(8)
                    val roleColor = when (role) {
                        MemberRole.OWNER -> palette.accentAmber
                        MemberRole.ADMIN -> palette.accentBlue
                        MemberRole.MEMBER -> palette.muted
                    }
                    Column {
                        ListItem(
                            headlineContent = { Text(memberName, fontWeight = androidx.compose.ui.text.font.FontWeight.Medium, color = palette.ink) },
                            leadingContent = { Avatar(memberName, null, size = 36.dp) },
                            trailingContent = {
                                Surface(
                                    shape = androidx.compose.foundation.shape.RoundedCornerShape(8.dp),
                                    color = roleColor.copy(alpha = 0.14f),
                                ) {
                                    Text(
                                        role.title(),
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                                        style = MaterialTheme.typography.labelSmall,
                                        color = roleColor,
                                    )
                                }
                            },
                            colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        )
                        if (member != state.id?.user && role != MemberRole.OWNER && pending == null) {
                            Row {
                                if (allowed(GroupPermission.CHANGE_MEMBER_ROLES)) {
                                    val target = if (role == MemberRole.ADMIN) MemberRole.MEMBER else MemberRole.ADMIN
                                    TextButton({ ask(GroupEdit.Role(member, target, roster.revision)) }) { Text("设为" + target.title()) }
                                }
                                if (owner) TextButton({ ask(GroupEdit.Transfer(member, roster.revision)) }) { Text("转让群主") }
                            }
                            Row {
                                if (allowed(GroupPermission.MUTE_MEMBERS)) TextButton({
                                    ask(GroupEdit.Moderate(member, roster.revision, System.currentTimeMillis() + 3_600_000))
                                }) { Text("禁言一小时") }
                                if (allowed(GroupPermission.REMOVE_MEMBERS)) TextButton({
                                    ask(GroupEdit.Moderate(member, roster.revision))
                                }) { Text("移出群聊", color = palette.dangerTint) }
                            }
                        }
                        HorizontalDivider(thickness = 0.5.dp, color = palette.hairline)
                    }
                }
                val policy = state.policy
                if (policy != null && pending == null) {
                    for (role in listOf(MemberRole.ADMIN, MemberRole.MEMBER)) {
                        item("policy-${role.name}") {
                            TextButton({ selectedRole = role }) { Text(role.title() + "权限") }
                        }
                    }
                }
                if (!owner && pending == null) item {
                    TextButton({ state.id?.let { ask(GroupEdit.Membership(it.user, roster.revision, false)) } }) {
                        Text("退出群聊", color = palette.dangerTint)
                    }
                }
                if (owner && pending == null) item {
                    TextButton({ ask(GroupEdit.Dissolve(roster.revision)) }, Modifier.padding(top = 4.dp)) {
                        Text("解散群聊", color = palette.dangerTint)
                    }
                }
            }
        },
        confirmButton = { TextButton({ model.members(null) }) { Text("关闭") } },
        dismissButton = { TextButton({ model.members(roster.room) }) { Text("刷新") } },
    )
    selectedRole?.let { role ->
        val policy = state.policy
        if (policy != null && pending == null) {
            val group = state.rooms.find { it.entry.room == roster.room }?.title() ?: "当前群聊"
            val access = state.groupAccess(roster.room)
            RolePermissions(group, role, policy, owner, { selectedRole = null }) { edit ->
                selectedRole = null
                model.saveGroup(GroupCommand(roster.room, edit), access)
            }
        }
    }
    confirm?.let { command ->
        val access = state.groupAccess(roster.room)
        GroupConfirmation(command, state, { confirm = null }) {
            selectedRole = null
            model.saveGroup(it, access)
        }
    }
}

// An oversized paste must not fill the Activity saved-state Bundle.
private val announcementSaver = Saver<String, String>(
    save = { value ->
        val limit = GroupEdit.Announcement.MAX_UTF8_BYTES
        if (value.length <= limit) value else value.trim().takeIf { it.length <= limit }.orEmpty()
    },
    restore = { it }
)

private enum class AnnouncementStep { EDIT, PUBLISH, CLEAR }

@Composable
private fun AnnouncementEditor(room: UUID, state: ClientState, revision: Long, draft: String,
                               change: (String) -> Unit, reload: () -> Unit,
                               dismiss: () -> Unit, submit: (GroupCommand) -> Unit) {
    val board = state.board
    var step by rememberSaveable { mutableStateOf(AnnouncementStep.EDIT) }
    val stale = board.revision != revision
    val body = remember(draft) { draft.trim() }
    val limit = GroupEdit.Announcement.MAX_UTF8_BYTES
    val bytes = remember(body) {
        try {
            body.encodeToByteArray(throwOnInvalidSequence = true).size
        } catch (_: java.nio.charset.CharacterCodingException) {
            null
        }
    }
    val invalid = bytes == null || bytes > limit
    if (stale) LaunchedEffect(Unit) { step = AnnouncementStep.EDIT }
    if (step != AnnouncementStep.EDIT && !stale) {
        val command = remember(room, revision, step, body) {
            GroupCommand(room, GroupEdit.Announcement(if (step == AnnouncementStep.CLEAR) "" else body, revision))
        }
        GroupConfirmation(command, state, { step = AnnouncementStep.EDIT }, submit)
        return
    }
    AlertDialog(onDismissRequest = dismiss, title = { Text("编辑公告") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                if (stale) Text("公告已更新，请先复制需要保留的草稿。", color = MaterialTheme.colorScheme.error)
                OutlinedTextField(draft, change, Modifier.testTag("edit-value"),
                    label = { Text("公告内容") }, maxLines = 6, isError = invalid,
                    supportingText = { Text(if (bytes == null) "包含无效字符" else "$bytes / $limit 字节") })
                if (!stale && board.body.isNotEmpty()) {
                    TextButton({ step = AnnouncementStep.CLEAR }) {
                        Text("清除群公告", color = MaterialTheme.colorScheme.error)
                    }
                }
            }
        },
        confirmButton = {
            if (stale) {
                TextButton({
                    reload()
                    step = AnnouncementStep.EDIT
                }) { Text("放弃草稿并刷新") }
            } else {
                TextButton({ step = AnnouncementStep.PUBLISH }, enabled = body.isNotEmpty() && !invalid) {
                    Text("保存")
                }
            }
        },
        dismissButton = { TextButton(dismiss) { Text("取消") } })
}

private val permissionSaver = Saver<PersistentSet<GroupPermission>, ArrayList<String>>(
    save = { it.mapTo(arrayListOf(), GroupPermission::name) },
    restore = { names -> names.map(GroupPermission::valueOf).toPersistentSet() }
)

// GroupPanel keys this list by membership and policy revision. Never rebase an old draft onto a new grant.
@Composable
private fun RolePermissions(group: String, role: MemberRole, policy: GroupPolicy, canEdit: Boolean,
                            dismiss: () -> Unit, submit: (GroupEdit.Policy) -> Unit) {
    val baseline = policy.permissions.getValue(role)
    var reviewing by rememberSaveable(role) { mutableStateOf(false) }
    var draft by rememberSaveable(role, stateSaver = permissionSaver) { mutableStateOf(baseline.toPersistentSet()) }
    AlertDialog(onDismissRequest = dismiss,
        title = { Text((if (canEdit) "编辑" else "查看") + role.title() + "权限") },
        text = {
            LazyColumn(Modifier.testTag("role-permissions")) {
                item("revision") {
                    if (!canEdit) Text("只有群主可以修改权限。")
                    Text("当前策略版本 ${policy.revision}", Modifier.padding(bottom = 8.dp), style = MaterialTheme.typography.bodySmall)
                }
                items(GroupPermission.entries, key = { it.name }, contentType = { "grant" }) { permission ->
                    if (!canEdit) {
                        val status = if (permission in baseline) "允许" else "不允许"
                        ListItem({ Text(permission.title()) }, trailingContent = { Text(status) },
                            colors = ListItemDefaults.colors(containerColor = Color.Transparent))
                        return@items
                    }
                    val granted = permission in draft
                    ListItem({ Text(permission.title()) },
                        Modifier.toggleable(granted, role = Role.Switch) { enable ->
                            draft = if (enable) draft.add(permission) else draft.remove(permission)
                        },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        trailingContent = { Switch(granted, onCheckedChange = null) })
                }
            }
        },
        confirmButton = {
            if (canEdit) {
                TextButton({ reviewing = true }, enabled = draft != baseline) { Text("保存") }
            } else {
                TextButton(dismiss) { Text("知道了") }
            }
        },
        dismissButton = { if (canEdit) TextButton(dismiss) { Text("放弃修改") } })
    // Preserve the review step without creating or replaying an operation on restoration.
    if (canEdit && reviewing && draft != baseline) {
        val edit = remember(role, draft, policy.revision) { GroupEdit.Policy(role, draft, policy.revision) }
        ConfirmDialog("更新${role.title()}权限", "$group\n${edit.summary()}", { reviewing = false }) { submit(edit) }
    }
}
