package com.composeim

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class ChatBottomDockUiTest {

    @get:Rule
    val rule = createComposeRule()

    @Test
    fun unifiedDockOpensOptionsAndStickersAlignedAboveBottomWithoutClippingLatestMessage() {
        var latestDockState: ChatBottomDockState? = null
        rule.setContent {
            MaterialTheme {
                val palette = currentImPalette()
                val dockState = rememberChatBottomDockState("test-room")
                latestDockState = dockState
                val density = LocalDensity.current
                val focusRequester = remember { FocusRequester() }
                val focusManager = LocalFocusManager.current
                val keyboardController = LocalSoftwareKeyboardController.current
                var draft by remember { mutableStateOf("") }
                val listState = rememberLazyListState()

                val tiles = buildComposerOptionTiles(
                    palette = palette,
                    canAttach = true,
                    canRecord = true,
                    groupChat = false,
                    canCompose = true,
                    canStartCall = true,
                    hasFormat = true,
                    onAttach = {},
                    onVoice = {},
                    onMentions = {},
                    onFormat = {},
                    onAudioCall = {},
                    onVideoCall = {},
                )
                val optionsHeight = ChatBottomDockMath.optionsTrayHeightDp(tiles.size)

                Scaffold(
                    contentWindowInsets = WindowInsets.statusBars,
                    containerColor = palette.canvas,
                    bottomBar = {
                        Column(Modifier.fillMaxWidth()) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 10.dp, vertical = 8.dp)
                                    .testTag("composer-row"),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                ComposerPlusToggleButton(
                                    expanded = dockState.activeTray == ComposerBottomTray.OPTIONS,
                                    enabled = true,
                                    transferring = false,
                                    progress = 0f,
                                    onCancelTransfer = {},
                                    onToggle = {
                                        dockState.toggleTray(
                                            tray = ComposerBottomTray.OPTIONS,
                                            optionsHeightDp = optionsHeight,
                                            density = density.density,
                                            onHideKeyboard = {
                                                focusManager.clearFocus()
                                                keyboardController?.hide()
                                            },
                                            onRequestKeyboard = {
                                                focusRequester.requestFocus()
                                                keyboardController?.show()
                                            },
                                        )
                                    },
                                )
                                OutlinedTextField(
                                    value = draft,
                                    onValueChange = { draft = it },
                                    modifier = Modifier
                                        .weight(1f)
                                        .focusRequester(focusRequester)
                                        .onFocusChanged { dockState.onInputFocusChanged(it.isFocused) }
                                        .testTag("message"),
                                )
                            }
                            UnifiedChatBottomDock(
                                dockState = dockState,
                                optionsHeightDp = optionsHeight,
                                enabled = true,
                                optionsContent = { ComposerOptionsTrayGrid(tiles = tiles) },
                                stickersContent = { bottomSafe ->
                                    Box(
                                        Modifier
                                            .fillMaxSize()
                                            .padding(bottom = bottomSafe)
                                            .testTag("inline-stickers-body"),
                                    ) {
                                        Text("我的表情")
                                    }
                                },
                            )
                        }
                    },
                ) { padding ->
                    LazyColumn(
                        modifier = Modifier
                            .padding(padding)
                            .fillMaxSize()
                            .testTag("chat-history"),
                        state = listState,
                        reverseLayout = true,
                        contentPadding = PaddingValues(12.dp),
                    ) {
                        items(25, key = { it }) { idx ->
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(72.dp)
                                    .testTag("msg-$idx"),
                                contentAlignment = Alignment.CenterStart,
                            ) {
                                Text("Message #$idx")
                            }
                        }
                    }
                }
            }
        }

        rule.waitForIdle()

        // 1. Initially closed: latest message (msg-0) sits strictly above composer-row
        val closedMsg0 = rule.onNodeWithTag("msg-0").getUnclippedBoundsInRoot()
        val closedComposer = rule.onNodeWithTag("composer-row").getUnclippedBoundsInRoot()
        assertTrue(
            "Initial latest message bottom (${closedMsg0.bottom}) must sit above composer top (${closedComposer.top})",
            closedMsg0.bottom <= closedComposer.top + 1.dp,
        )

        // 2. Tap '+' button -> options tray expands to fixed compact height, latest message shifts up cleanly
        rule.onNodeWithTag("composer-options-toggle").performClick()
        rule.waitForIdle()
        rule.onNodeWithTag("tray-options").assertIsDisplayed()
        rule.onNodeWithTag("option-attach").assertIsDisplayed()
        val optionsComposer = rule.onNodeWithTag("composer-row").getUnclippedBoundsInRoot()
        val optionsMsg0 = rule.onNodeWithTag("msg-0").getUnclippedBoundsInRoot()
        assertTrue(
            "Composer should lift by ~212dp when 5-tile options tray opens (was ${closedComposer.top}, now ${optionsComposer.top})",
            (closedComposer.top - optionsComposer.top) >= 190.dp,
        )
        assertTrue(
            "Latest message bottom (${optionsMsg0.bottom}) must stay above composer top (${optionsComposer.top})",
            optionsMsg0.bottom <= optionsComposer.top + 1.dp,
        )

        // 3. Switch directly from options -> stickers tray
        rule.runOnIdle {
            latestDockState?.toggleTray(
                tray = ComposerBottomTray.STICKERS,
                optionsHeightDp = 212.dp,
                density = 3f,
                onHideKeyboard = {},
                onRequestKeyboard = {},
            )
        }
        rule.waitForIdle()
        rule.onNodeWithTag("tray-stickers").assertIsDisplayed()
        rule.onNodeWithTag("inline-stickers-body").assertIsDisplayed()
        val stickersComposer = rule.onNodeWithTag("composer-row").getUnclippedBoundsInRoot()
        val stickersMsg0 = rule.onNodeWithTag("msg-0").getUnclippedBoundsInRoot()
        assertTrue(
            "Sticker tray should lift composer further than 212dp options tray (options=${optionsComposer.top}, stickers=${stickersComposer.top})",
            stickersComposer.top < optionsComposer.top - 50.dp,
        )
        assertTrue(
            "Latest message bottom (${stickersMsg0.bottom}) must stay above composer top (${stickersComposer.top})",
            stickersMsg0.bottom <= stickersComposer.top + 1.dp,
        )

        // 4. Dismiss tray -> returns to exact closed position
        rule.runOnIdle { latestDockState?.dismissTray() }
        rule.waitForIdle()
        val finalComposer = rule.onNodeWithTag("composer-row").getUnclippedBoundsInRoot()
        assertEquals(closedComposer.top.value, finalComposer.top.value, 2.0f)
    }

    @Test
    fun readingHistoryPreservesScrollPositionWhenTrayTogglesAndBackPressDismissesTray() {
        var latestDockState: ChatBottomDockState? = null
        var capturedListState: androidx.compose.foundation.lazy.LazyListState? = null
        var backDispatcher: androidx.activity.OnBackPressedDispatcher? = null
        var outerBackHandled = false
        rule.setContent {
            MaterialTheme {
                backDispatcher = androidx.activity.compose.LocalOnBackPressedDispatcherOwner.current?.onBackPressedDispatcher
                androidx.activity.compose.BackHandler { outerBackHandled = true }
                val palette = currentImPalette()
                val dockState = rememberChatBottomDockState("history-room")
                latestDockState = dockState
                val density = LocalDensity.current
                val listState = rememberLazyListState()
                capturedListState = listState
                val tiles = buildComposerOptionTiles(
                    palette = palette,
                    canAttach = true,
                    canRecord = true,
                    groupChat = true,
                    canCompose = true,
                    canStartCall = false,
                    hasFormat = true,
                    onAttach = {},
                    onVoice = {},
                    onMentions = {},
                    onFormat = {},
                    onAudioCall = {},
                    onVideoCall = {},
                )
                val optionsHeight = ChatBottomDockMath.optionsTrayHeightDp(tiles.size)
                Scaffold(
                    contentWindowInsets = WindowInsets.statusBars,
                    containerColor = palette.canvas,
                    bottomBar = {
                        Column(Modifier.fillMaxWidth()) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 10.dp, vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                ComposerPlusToggleButton(
                                    expanded = dockState.activeTray == ComposerBottomTray.OPTIONS,
                                    enabled = true,
                                    transferring = false,
                                    progress = 0f,
                                    onCancelTransfer = {},
                                    onToggle = {
                                        dockState.toggleTray(
                                            tray = ComposerBottomTray.OPTIONS,
                                            optionsHeightDp = optionsHeight,
                                            density = density.density,
                                            onHideKeyboard = {},
                                            onRequestKeyboard = {},
                                        )
                                    },
                                )
                            }
                            UnifiedChatBottomDock(
                                dockState = dockState,
                                optionsHeightDp = optionsHeight,
                                enabled = true,
                                optionsContent = { ComposerOptionsTrayGrid(tiles = tiles) },
                                stickersContent = { Box(Modifier.fillMaxSize()) },
                            )
                        }
                    },
                ) { padding ->
                    LazyColumn(
                        modifier = Modifier.padding(padding).fillMaxSize(),
                        state = listState,
                        reverseLayout = true,
                    ) {
                        items(40, key = { it }) { idx ->
                            Box(Modifier.fillMaxWidth().height(84.dp)) { Text("History #$idx") }
                        }
                    }
                }
            }
        }

        rule.waitForIdle()
        // Scroll far up into message history
        rule.runOnIdle {
            capturedListState?.requestScrollToItem(20)
        }
        rule.waitForIdle()
        val beforeIndex = capturedListState!!.firstVisibleItemIndex
        assertTrue("Expected scrolled into history (got $beforeIndex)", beforeIndex >= 18)

        // Open options tray while reading history -> must NOT snap back to latest (index 0)
        rule.onNodeWithTag("composer-options-toggle").performClick()
        rule.waitForIdle()
        rule.onNodeWithTag("tray-options").assertIsDisplayed()
        assertTrue(
            "Opening tray while reading history must preserve reading index (was $beforeIndex, now ${capturedListState!!.firstVisibleItemIndex})",
            capturedListState!!.firstVisibleItemIndex >= 15,
        )

        // System Back press must dismiss the open tray first without invoking outer BackHandler
        rule.runOnIdle { backDispatcher?.onBackPressed() }
        rule.waitForIdle()
        assertEquals(null, latestDockState?.activeTray)
        assertEquals(false, outerBackHandled)
    }
}
