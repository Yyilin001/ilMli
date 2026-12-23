package com.composeim

import android.os.Bundle
import androidx.test.platform.app.InstrumentationRegistry
import java.net.ConnectException
import java.net.InetSocketAddress
import java.net.Socket
import java.util.concurrent.CopyOnWriteArrayList

abstract class OfflineGatewayFixture : GatewayUiFixture() {
    private val sockets = CopyOnWriteArrayList<Socket>()
    @Volatile private var interruptHttp = false
    override fun trackAccountSocket(socket: Socket) {
        sockets.add(socket)
        if (interruptHttp) {
            socket.close()
            throw java.io.IOException("Account transport interrupted")
        }
    }

    protected fun interruptAccount() {
        interruptHttp = true
        sockets.forEach { it.close() }
    }

    // Close the app's live streams before removing their adb reverse listeners.
    // Still require an actual refused connection before proceeding to force-stop.
    internal fun disconnect(model: NativeModel, includeAccount: Boolean) {
        blockGateway = true
        if (includeAccount) sockets.forEach { it.close() }
        checkNotNull(gateway.get()).close()
        rule.waitUntil(10000) { !model.ui.value.online }
        InstrumentationRegistry.getInstrumentation().sendStatus(2, Bundle().apply { putString("boundary", "disconnect") })
        val ports = if (includeAccount) listOf("gatewayPort", "accountPort") else listOf("gatewayPort")
        for (key in ports) {
            val port = checkNotNull(InstrumentationRegistry.getArguments().getString(key)).toInt()
            rule.waitUntil(10000) {
                try {
                    Socket().use { it.connect(InetSocketAddress("127.0.0.1", port), 500) }
                    false
                } catch (_: ConnectException) { true }
            }
        }
    }
}
