package com.composeim.client

import java.io.ByteArrayOutputStream
import java.io.DataOutputStream
import java.security.MessageDigest

/** IMCore OperationFingerprint v1. Exact UTF-8 lengths and big-endian values, independent of JSON. */
internal fun operationDigest(kind: String, fields: Map<String, Any?>): ByteArray {
    val bytes = ByteArrayOutputStream()
    DataOutputStream(bytes).use { output ->
        fun string(s: String) {
            val data = s.encodeToByteArray()
            output.writeLong(data.size.toLong())
            output.write(data)
        }
        string("im.operation")
        output.writeLong(1)
        string(kind)
        for ((key, value) in fields.toSortedMap()) {
            string(key)
            when (value) {
                null -> output.writeByte(0)
                is String -> { output.writeByte(1); string(value) }
                is Long -> { require(value >= 0); output.writeByte(2); output.writeLong(value) }
                is ByteArray -> { output.writeByte(4); output.writeLong(value.size.toLong()); output.write(value) }
                is Boolean -> { output.writeByte(5); output.writeByte(if (value) 1 else 0) }
                is List<*> -> {
                    output.writeByte(6)
                    output.writeLong(value.size.toLong())
                    value.forEach { string(it as String) }
                }
                else -> error("Unsupported operation field")
            }
        }
    }
    return MessageDigest.getInstance("SHA-256").digest(bytes.toByteArray())
}
