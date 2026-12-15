package com.github.nautiii.an_ki

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel

/**
 * État du réseau pour Dart (`NetworkStatusService`) : vrai quand Android a
 * validé l'accès à Internet du réseau par défaut (`NET_CAPABILITY_VALIDATED` :
 * ni Wi-Fi sans Internet, ni portail captif), faux sinon. L'état part à
 * l'écoute, puis à chaque changement : aucune requête, rien de facturé.
 */
class NetworkStatusChannel(
    context: Context,
    messenger: BinaryMessenger,
) : EventChannel.StreamHandler {
    private val connectivity = context.getSystemService(ConnectivityManager::class.java)
    private val channel = EventChannel(messenger, CHANNEL).also {
        it.setStreamHandler(this)
    }

    /** Les rappels d'Android arrivent sur leur propre fil ; Dart écoute sur le principal. */
    private val main = Handler(Looper.getMainLooper())

    /** L'écoute en cours ; un rappel d'une écoute arrêtée ne compte plus. */
    private var callback: ConnectivityManager.NetworkCallback? = null

    /** Dernier état envoyé : un changement de capacités sans effet ne repart pas. */
    private var sent: Boolean? = null

    /** Le réseau par défaut en cours : la perte d'un ancien ne dit rien. */
    private var current: Network? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        stop()
        val listener = object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(network: Network, capabilities: NetworkCapabilities) =
                send(this, events, capabilities.isOnline(), network)

            override fun onLost(network: Network) = send(this, events, false, lost = network)
        }
        try {
            // L'état de départ, posté avant tout rappel : sans réseau par
            // défaut, Android ne rappelle pas.
            val active = connectivity.activeNetwork
            send(listener, events, connectivity.getNetworkCapabilities(active)?.isOnline() == true, active)
            connectivity.registerDefaultNetworkCallback(listener)
            callback = listener
        } catch (error: SecurityException) {
            // Certains Android 11 refusent l'accès : Dart n'aura pas d'état.
            events.error("unavailable", error.message, null)
        }
    }

    override fun onCancel(arguments: Any?) = stop()

    fun dispose() {
        stop()
        channel.setStreamHandler(null)
    }

    private fun stop() {
        callback?.let { connectivity.unregisterNetworkCallback(it) }
        callback = null
        sent = null
        current = null
    }

    private fun send(
        listener: ConnectivityManager.NetworkCallback,
        events: EventChannel.EventSink,
        online: Boolean,
        network: Network? = null,
        lost: Network? = null,
    ) {
        main.post {
            if (callback !== listener) return@post
            if (lost != null && lost != current) return@post
            if (network != null) current = network
            if (sent == online) return@post
            sent = online
            events.success(online)
        }
    }

    private fun NetworkCapabilities.isOnline() =
        hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)

    private companion object {
        const val CHANNEL = "an_ki/network_status"
    }
}
