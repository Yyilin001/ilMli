package com.composeim

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import com.composeim.client.Identity
import java.util.UUID

// ActivityResultRegistry may deliver the URI before the first message or file page is loaded.
// Retain only the original selection. The model checks current access at export time.
@Composable
internal fun rememberAttachmentExport(viewer: Identity?, model: NativeModel, selected: (DocumentSave) -> Unit):
    (UUID, UUID, UUID, String) -> Unit {
    var pending by rememberSaveable(viewer) { mutableStateOf<List<String>?>(null) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/octet-stream")) { uri: Uri? ->
        val ids = pending
        pending = null
        if (uri != null && viewer != null && viewer == model.ui.value.id && ids?.size == 5 &&
            ids[0] == viewer.user.toString() && ids[1] == viewer.device.toString()) {
            selected(DocumentSave(UUID.fromString(ids[2]), UUID.fromString(ids[3]), UUID.fromString(ids[4]), uri))
        }
    }
    return { room, message, media, name ->
        if (viewer != null && viewer == model.ui.value.id) {
            pending = arrayListOf(viewer.user.toString(), viewer.device.toString(), room.toString(), message.toString(), media.toString())
            picker.launch(name)
        }
    }
}
