package com.composeim.search

import android.icu.text.BreakIterator
import java.text.Normalizer
import java.util.Locale

enum class TextMode { LITERAL, ASCII_CASE_INSENSITIVE, COMPATIBILITY_CASE_INSENSITIVE }

data class TextRange(val location: Int, val length: Int)

private data class Token(val value: String, val start: Int, val end: Int)

private inline fun String.graphemes(visit: (Int, Int) -> Unit) {
    val iterator = BreakIterator.getCharacterInstance(Locale.ROOT)
    iterator.setText(this)
    var start = iterator.first()
    while (true) {
        val end = iterator.next()
        if (end == BreakIterator.DONE) break
        visit(start, end)
        start = end
    }
}

private fun tokenize(text: String, mode: TextMode, check: () -> Unit): List<Token> {
    val normalized = StringBuilder()
    val originalEnds = ArrayList<Int>()
    val normalizedEnds = ArrayList<Int>()
    text.graphemes { start, end ->
        if (originalEnds.size % 128 == 0) check()
        val source = text.substring(start, end)
        val piece = when {
            source.length == 1 && source[0].code < 128 ->
                if (mode == TextMode.LITERAL) source else source.lowercase(Locale.ROOT)
            mode == TextMode.COMPATIBILITY_CASE_INSENSITIVE ->
                Normalizer.normalize(source, Normalizer.Form.NFKC).lowercase(Locale.ROOT)
            else -> Normalizer.normalize(source, Normalizer.Form.NFC)
        }
        normalized.append(piece)
        originalEnds.add(end)
        normalizedEnds.add(normalized.length)
    }
    // A compatibility glyph can expand into several tokens, or adjacent glyphs can compose.
    val result = ArrayList<Token>(originalEnds.size)
    var cursor = 0
    val value = normalized.toString()
    value.graphemes { start, end ->
        if (result.size % 128 == 0) check()
        while (normalizedEnds[cursor] <= start) cursor++
        val first = if (cursor == 0) 0 else originalEnds[cursor - 1]
        while (normalizedEnds[cursor] < end) cursor++
        val piece = Normalizer.normalize(value.substring(start, end), Normalizer.Form.NFC)
        result.add(Token(piece, first, originalEnds[cursor]))
    }
    return result
}

private const val HEX = "0123456789abcdef"

private fun List<Token>.encoded() = buildString {
    for (token in this@encoded) {
        if (isNotEmpty()) append(' ')
        append('x')
        for (byte in token.value.encodeToByteArray()) {
            append(HEX[byte.toInt() shr 4 and 15])
            append(HEX[byte.toInt() and 15])
        }
    }
}

/** Literal, overlapping matches, reported in original UTF-16 offsets. */
class SubstringSearchText(
    query: String,
    private val mode: TextMode = TextMode.COMPATIBILITY_CASE_INSENSITIVE,
) {
    private val pattern = tokenize(query, mode) {}
    val encodedPhrase = pattern.encoded()
    private val prefix = IntArray(pattern.size).also { table ->
        var matched = 0
        for (i in 1 until pattern.size) {
            while (matched > 0 && pattern[matched].value != pattern[i].value) matched = table[matched - 1]
            if (pattern[matched].value == pattern[i].value) matched++
            table[i] = matched
        }
    }

    fun matchingRanges(text: String, check: () -> Unit = {}): List<TextRange> {
        if (pattern.isEmpty()) return emptyList()
        val tokens = tokenize(text, mode, check)
        val hits = ArrayList<TextRange>()
        var matched = 0
        for ((i, token) in tokens.withIndex()) {
            if (i % 128 == 0) check()
            while (matched > 0 && pattern[matched].value != token.value) matched = prefix[matched - 1]
            if (pattern[matched].value == token.value) matched++
            if (matched == pattern.size) {
                val start = tokens[i + 1 - matched].start
                val range = TextRange(start, token.end - start)
                if (hits.lastOrNull() != range) hits.add(range)
                if (hits.size == 100) break
                matched = prefix[matched - 1]
            }
        }
        return hits
    }

    fun previewRanges(text: String, characterCount: Int): List<TextRange> {
        if (characterCount <= 0) return emptyList()
        val ranges = matchingRanges(text)
        val start = ranges.firstOrNull()?.location ?: return emptyList()
        val iterator = BreakIterator.getCharacterInstance(Locale.ROOT)
        iterator.setText(text)
        var end = start
        repeat(characterCount) {
            end = iterator.following(end)
            if (end == BreakIterator.DONE) return ranges
        }
        return ranges.takeWhile { it.location < end }
    }

    companion object {
        fun encodeForIndex(
            text: String,
            mode: TextMode = TextMode.COMPATIBILITY_CASE_INSENSITIVE,
            check: () -> Unit = {},
        ) = tokenize(text, mode, check).encoded()
    }
}
