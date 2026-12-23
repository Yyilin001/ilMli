package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import java.util.UUID

internal fun SQLiteDatabase.installMediaColumn(table: String) {
    val latest = 4
    if (version >= latest) return
    beginTransaction()
    try {
        if (version == 0) {
            execSQL("ALTER TABLE $table ADD COLUMN media TEXT NOT NULL DEFAULT ''")
            version = 1
        }
        if (version == 1) {
            execSQL("ALTER TABLE $table ADD COLUMN reply TEXT")
            version = 2
        }
        if (version == 2) {
            execSQL("ALTER TABLE $table ADD COLUMN spans BLOB")
            if (table == "messages") execSQL("ALTER TABLE pending_edits ADD COLUMN spans BLOB")
            version = 3
        }
        if (version == 3 && table == "messages") {
            execSQL("ALTER TABLE messages ADD COLUMN timeline INTEGER")
            version = 4
        }
        if (version == 3 && table == "outgoing") {
            execSQL("ALTER TABLE outgoing ADD COLUMN mentions BLOB")
            version = 4
        }
        setTransactionSuccessful()
    } finally { endTransaction() }
}

internal fun String.mediaIds(): List<UUID> =
    if (isEmpty()) emptyList() else java.util.Collections.unmodifiableList(split(',').map(UUID::fromString))
