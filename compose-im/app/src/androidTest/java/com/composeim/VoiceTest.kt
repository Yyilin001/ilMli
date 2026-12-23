package com.composeim

import android.Manifest
import android.media.MediaExtractor
import android.media.MediaFormat
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.*
import androidx.lifecycle.Lifecycle
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeTrue
import org.junit.Test

class VoiceTest : NativeUiFixture() {
    @Test fun receivedAudio() = directChat {
        val tone = InstrumentationRegistry.getInstrumentation().context.assets.open("tone.m4a").use { it.readBytes() }
        val message = runBlocking {
            val source = VoiceClip(tone, 2000).source()
            val waveform = checkNotNull(com.composeim.media.audioWaveform(source, 2000))
            check(waveform.size == 32 && waveform.first() < waveform.last())
            check(com.composeim.media.audioWaveform(source, 70000) == null)
            source.close()
            val media = peer.resources(sender).upload(AttachmentUpload(room, "im-voice-sample.m4a",
                "audio/x-m4a", durationMillis = 2000), tone)
            val outbox = MessageOutbox(context, sender)
            val queued = outbox.enqueue(room, "", listOf(media))
            peer.withRealtime { (outbox.deliver(it, queued) as Delivery.Sent).message }
        }
        waitFor(hasText("未听"))
        tap("播放音频")
        waitFor(hasTestTag("voice-waveform"))
        rule.waitUntil(10000) { message in model.ui.value.heard }
        tap("关闭音频")
        rule.onNodeWithText("未听").assertDoesNotExist()
        runBlocking {
            check(message in VoiceHistory(context, owner).snapshot())
            check(message !in VoiceHistory(context, sender).snapshot())
        }
    }

    @Test fun recordAndPlay() {
        assumeTrue(InstrumentationRegistry.getArguments().getString("voiceEmulator") == "true")
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        instrumentation.uiAutomation.grantRuntimePermission(instrumentation.targetContext.packageName, Manifest.permission.RECORD_AUDIO)
        directChat {
            rule.onNodeWithTag("message").performTextInput("文字草稿")
            rule.onNodeWithContentDescription("录制语音").performClick()
            waitFor(hasTestTag("voice-hold"))
            val hold = rule.onNodeWithTag("voice-hold")
            hold.performTouchInput { click() }
            waitFor(hasText("录音不足 1 秒，请重试"))
            hold.performTouchInput { down(center) }
            waitFor(hasText("0:01 / 1:00"))
            hold.performTouchInput { moveBy(Offset(-width.toFloat(), 0f)); up() }
            waitFor(hasText("按住录音"))
            check(model.ui.value.messages.isEmpty())
            tap("免提录音")
            waitFor(hasText("0:01 / 1:00"))
            rule.activityRule.scenario.moveToState(Lifecycle.State.STARTED)
            rule.activityRule.scenario.moveToState(Lifecycle.State.RESUMED)
            waitFor(hasText("按住录音"))
            check(model.ui.value.messages.isEmpty())
            hold.performTouchInput { down(center); moveBy(Offset(0f, -height * 2f)); up() }
            waitFor(hasText("结束并试听"))
            waitFor(hasText("0:03 / 1:00"))
            tap("结束并试听")
            tap("试听")
            waitFor(hasContentDescription("音频进度"))
            waitFor(hasTestTag("voice-waveform"))
            waitFor(hasText("暂停"))
            tap("暂停")
            tap("继续播放")
            tap("关闭音频")
            tap("发送语音")
            waitFor(hasText("播放音频"))
            val row = model.ui.value.messages.single()
            val media = row.media.single()
            val info = row.attachments.getValue(media)
            check(row.text.isEmpty() && info.name.endsWith(".m4a") && info.type == "audio/mp4")
            check(checkNotNull(info.durationMillis) in 2000..60000)
            check(model.draft(room).text == "文字草稿")
            val bytes = runBlocking { peer.resources(sender).download(room, row.id, media) }
            val extractor = MediaExtractor()
            val input = java.io.File.createTempFile("voice-test", ".m4a", context.cacheDir)
            try {
                input.writeBytes(bytes)
                extractor.setDataSource(input.path)
                check(extractor.trackCount == 1)
                val format = extractor.getTrackFormat(0)
                check(format.getString(MediaFormat.KEY_MIME) == MediaFormat.MIMETYPE_AUDIO_AAC)
                check(format.getInteger(MediaFormat.KEY_SAMPLE_RATE) == 24000)
                check(format.getInteger(MediaFormat.KEY_CHANNEL_COUNT) == 1)
                check(kotlin.math.abs(format.getLong(MediaFormat.KEY_DURATION) / 1000 - checkNotNull(info.durationMillis)) < 100)
            } finally { extractor.release(); input.delete() }
            tap("播放音频")
            waitFor(hasText("暂停"))
            val slider = rule.onNodeWithContentDescription("音频进度")
            rule.waitUntil(10000) { slider.fetchSemanticsNode().config[androidx.compose.ui.semantics.SemanticsProperties.ProgressBarRangeInfo].current > 0 }
            tap("暂停")
            slider.performSemanticsAction(SemanticsActions.SetProgress) { it(1500f) }
            tap("继续播放")
            tap("重新播放")
            runBlocking {
                check(account.mutations(owner).submit(Mutation(owner.user, room, row.id, row.revision,
                    MessageChange.Withdraw)) is MutationResult.Committed)
            }
            waitFor(hasText("消息已撤回"))
            rule.onNodeWithText("关闭音频").assertDoesNotExist()
            rule.onNodeWithContentDescription("录制语音").performClick()
            waitFor(hasTestTag("voice-hold"))
            hold.performTouchInput { down(center) }
            waitFor(hasText("0:02 / 1:00"))
            hold.performTouchInput { up() }
            waitFor(hasText("播放音频"))
            check(model.ui.value.messages.size == 2)
            check(model.draft(room).text == "文字草稿")
            rule.onNodeWithContentDescription("录制语音").performClick()
            waitFor(hasText("录满 60 秒自动发送"))
            tap("免提录音")
            rule.waitUntil(85000) { model.ui.value.messages.size == 3 }
            val last = model.ui.value.messages.maxBy { it.sequence }
            check(last.attachments.values.single().durationMillis in 59000L..60200L)
            rule.onNodeWithText("取消录音").assertDoesNotExist()
            check(model.draft(room).text == "文字草稿")
        }
    }
}
