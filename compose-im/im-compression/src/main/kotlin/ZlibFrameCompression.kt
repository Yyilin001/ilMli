package com.composeim.compression

import java.io.ByteArrayOutputStream
import java.util.zip.DataFormatException
import java.util.zip.Deflater
import java.util.zip.Inflater

enum class FrameError { INPUT_LIMIT, OUTPUT_LIMIT, EXPANSION_LIMIT, INVALID_PAYLOAD }

class FrameCompressionException(val reason: FrameError, cause: Throwable? = null) :
    IllegalArgumentException(reason.name, cause)

/** One zlib member per frame, with no shared connection state. */
object ZlibFrameCompression {
    const val DEFAULT_MAXIMUM_EXPANSION_RATIO = 64

    fun compress(input: ByteArray, maximumInputBytes: Int, level: Int = 1): ByteArray {
        require(maximumInputBytes > 0 && level in 0..9)
        if (input.size > maximumInputBytes) throw FrameCompressionException(FrameError.INPUT_LIMIT)
        val compressor = Deflater(level)
        try {
            compressor.setInput(input)
            compressor.finish()
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (!compressor.finished()) {
                val count = compressor.deflate(buffer)
                check(count > 0 || compressor.finished())
                output.write(buffer, 0, count)
            }
            return output.toByteArray()
        } finally {
            compressor.end()
        }
    }

    fun decompress(
        input: ByteArray,
        maximumOutputBytes: Int,
        maximumExpansionRatio: Int = DEFAULT_MAXIMUM_EXPANSION_RATIO,
    ): ByteArray {
        require(maximumOutputBytes > 0 && maximumExpansionRatio > 0)
        val ratioBudget = input.size.toLong() * maximumExpansionRatio
        val decoder = Inflater()
        try {
            decoder.setInput(input)
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(minOf(maximumOutputBytes, 8192))
            while (!decoder.finished()) {
                val count = decoder.inflate(buffer)
                if (count == 0 && !decoder.finished()) throw FrameCompressionException(FrameError.INVALID_PAYLOAD)
                val size = output.size().toLong() + count
                if (size > maximumOutputBytes) throw FrameCompressionException(FrameError.OUTPUT_LIMIT)
                if (size > ratioBudget) throw FrameCompressionException(FrameError.EXPANSION_LIMIT)
                output.write(buffer, 0, count)
            }
            return output.toByteArray()
        } catch (e: DataFormatException) {
            throw FrameCompressionException(FrameError.INVALID_PAYLOAD, e)
        } finally {
            decoder.end()
        }
    }
}
