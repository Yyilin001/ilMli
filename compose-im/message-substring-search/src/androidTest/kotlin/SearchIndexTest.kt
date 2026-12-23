package com.composeim.search

import androidx.test.platform.app.InstrumentationRegistry
import java.util.UUID
import kotlinx.coroutines.*
import org.junit.Assert.*
import org.junit.Test

class SearchIndexTest {
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private val account = UUID.randomUUID().toString()
    private fun doc(id: Int, text: String, version: Long = 1, group: String = "room") =
        Change.Upsert(Document(id.toString(), group, version, id.toLong(), mapOf("body" to text, "title" to "单独字段")))

    @Test fun swiftTokensAndHighlightRanges() {
        val vectors = mapOf(
            "Ａﬃß" to "x61 x66 x66 x69 xc39f",
            "\r\n\u0000" to "x0d0a x00",
            "e\u0301㍻" to "xc3a9 xe5b9b3 xe68890",
            "ㅂㅏ" to "xebb094",
            "🇨🇳" to "xf09f87a8f09f87b3",
        )
        for ((text, encoded) in vectors) assertEquals(encoded, SubstringSearchText.encodeForIndex(text))
        val source = "👩🏽‍💻ＡﬃＢ㍻Ｃㅂㅏ"
        for ((query, part) in listOf("af" to "Ａﬃ", "ffi" to "ﬃ", "ib平" to "ﬃＢ㍻", "成c" to "㍻Ｃ", "바" to "ㅂㅏ")) {
            assertEquals(listOf(TextRange(source.indexOf(part), part.length)), SubstringSearchText(query).matchingRanges(source))
        }
        assertTrue(SubstringSearchText("\n").matchingRanges("a\r\nb").isEmpty())
        assertEquals(listOf(TextRange(0, 2), TextRange(1, 2)), SubstringSearchText("aa").previewRanges("aaaa", 2))
        assertEquals(100, SubstringSearchText("a").matchingRanges("a".repeat(500)).size)
    }

    @Test fun explicitModeMigrationRequestsReplayAndRetainsTombstones() = runBlocking {
        val mode = TextMode.COMPATIBILITY_CASE_INSENSITIVE
        val request = SearchRequest("abc")
        val generation = SearchIndex.open(context, account).use {
            it.apply(listOf(doc(1, "原文ＡＢＣ"), doc(2, "ＡＢＣ"), Change.Delete("2", 2)))
            assertTrue(it.search(request).hits.isEmpty())
            it.generation
        }
        assertTrue(runCatching { SearchIndex.open(context, account, mode).close() }.isFailure)
        SearchIndex.open(context, account, mode, reimportFrom = TextMode.ASCII_CASE_INSENSITIVE).use {
            assertNotEquals(generation, it.generation)
            assertTrue(it.search(request).hits.isEmpty())
            it.apply(listOf(doc(1, "原文ＡＢＣ"), doc(2, "abc")))
            assertEquals(listOf(TextRange(2, 3)), it.search(request).hits.single().matches["body"])
        }
        SearchIndex.open(context, account, mode).use {
            assertEquals("1", it.search(request).hits.single().document.id)
        }
    }

    @Test fun literalOperatorsAndGraphemes() = runBlocking {
        SearchIndex.open(context, account).use { index ->
            index.apply(listOf(doc(1, "北京欢迎你 helloWorld 13812345678 foo-bar \"OR\"* x\u0000y"),
                doc(2, "Cafe\u0301 HELLO Straße 👨‍👩‍👧‍👦 👋🏽 🇨🇳")))
            for (query in listOf("京欢", "loWo", "3456", "o-b", "\"OR\"*", "x\u0000y", "\u0000")) {
                assertEquals(query, "1", index.search(SearchRequest(query)).hits.single().document.id)
            }
            for (query in listOf("北你", "STRASSE", "👨", "👋", "🏽", "🇨", "cafe", "ＨＥＬＬＯ", "y单")) {
                assertTrue(query, index.search(SearchRequest(query)).hits.isEmpty())
            }
            val hit = index.search(SearchRequest("fé")).hits.single()
            assertEquals(listOf(TextRange(2, 3)), hit.matches["body"])
        }
    }

    @Test fun authorizedReimportAfterEvictionPreservesDeletesAndOtherGroups() = runBlocking {
        SearchIndex.open(context, account).use { index ->
            index.apply(listOf(doc(1, "旧消息"), doc(2, "另一群", group = "other"), doc(3, "已撤回"), Change.Delete("3", 2)))
            index.evictGroup("room")
            index.evictGroup("room")
            assertTrue(index.search(SearchRequest("旧消息")).hits.isEmpty())
            assertEquals("2", index.search(SearchRequest("另一群")).hits.single().document.id)
        }
        SearchIndex.open(context, account).use { index ->
            index.apply(listOf(doc(1, "重获授权"), doc(3, "已撤回")))
            assertEquals("1", index.search(SearchRequest("重获授权")).hits.single().document.id)
            assertTrue(index.search(SearchRequest("已撤回")).hits.isEmpty())
        }
    }

    @Test fun recoveryAndAccountIsolation() = runBlocking {
        SearchIndex.open(context, account).use {
            it.apply(listOf(doc(1, "old"), doc(2, "keep", 9), doc(3, "old", group = "other")))
            it.apply(listOf(Change.ClearGroup("room", 5), doc(4, "old", 4), Change.Delete("3", 2), doc(3, "old")))
            assertTrue(runCatching { it.apply(listOf(doc(5, "rollback", 6), doc(6, "x".repeat(1048577), 6))) }.isFailure)
        }
        SearchIndex.open(context, account).use {
            it.rebuild()
            for (q in listOf("old", "rollback")) assertTrue(it.search(SearchRequest(q)).hits.isEmpty())
            assertEquals("2", it.search(SearchRequest("keep")).hits.single().document.id)
        }
        SearchIndex.open(context, account + "b").use { assertTrue(it.search(SearchRequest("keep")).hits.isEmpty()) }
    }

    @Test fun missingTermsRestoresFieldsWithoutResettingBarriers() = runBlocking {
        val generation = SearchIndex.open(context, account).use {
            it.apply(listOf(doc(1, "old"), Change.ClearGroup("room", 3), doc(2, "keep", 4)))
            it.generation
        }
        val digest = java.security.MessageDigest.getInstance("SHA-256").digest(account.encodeToByteArray())
            .joinToString("") { "%02x".format(it) }
        val file = context.noBackupFilesDir.resolve("search-$digest.db")
        android.database.sqlite.SQLiteDatabase.openDatabase(file.path, null, 0).use { it.execSQL("DROP TABLE terms") }
        SearchIndex.open(context, account).use {
            assertEquals(generation, it.generation)
            it.apply(listOf(doc(3, "old", 2)))
            assertTrue(it.search(SearchRequest("old")).hits.isEmpty())
            assertEquals("2", it.search(SearchRequest("keep")).hits.single().document.id)
        }
        check(android.database.sqlite.SQLiteDatabase.deleteDatabase(file))
        SearchIndex.open(context, account).use { assertNotEquals(generation, it.generation) }
    }

    @Test fun pagedResultsExcludeLateInsertAndEdits() = runBlocking {
        SearchIndex.open(context, account, maximumResults = 6).use { index ->
            index.apply((1..7).map { doc(it, "match") })
            val query = SearchRequest("at", pageSize = 3)
            val first = index.search(query)
            assertTrue(first.truncated)
            assertEquals(listOf("7", "6", "5"), first.hits.map { it.document.id })
            index.apply(listOf(doc(8, "match"), doc(4, "different", 2)))
            val second = index.search(query, first.next)
            assertEquals(listOf("3", "2"), second.hits.map { it.document.id })
            assertNull(second.next)
            assertTrue(runCatching { index.search(SearchRequest("ma"), first.next) }.isFailure)
        }
    }

    @Test fun cancellationRollsBack() = runBlocking {
        SearchIndex.open(context, account).use { index ->
            val started = CompletableDeferred<Unit>()
            val bulk = object : AbstractList<Change>() {
                override val size = 500
                override fun get(index: Int): Change {
                    if (index == 10) started.complete(Unit)
                    return doc(index, "cancel".repeat(100))
                }
            }
            val writer = launch { index.apply(bulk) }
            started.await()
            writer.cancelAndJoin()
            assertTrue(index.search(SearchRequest("cancel")).hits.isEmpty())
        }
    }
}
