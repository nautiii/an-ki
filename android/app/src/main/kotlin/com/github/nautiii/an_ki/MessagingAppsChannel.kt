package com.github.nautiii.an_ki

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/**
 * Apps de messagerie installées, et envoi d'un texte à l'une d'elles.
 * `share_plus` n'ouvre que la feuille du système, qui montre toutes les apps
 * acceptant du texte (notes, navigateurs, réseaux…) sans moyen de la filtrer.
 * AnKi donne les apps voulues, ce canal rend celles qui sont là, plus les
 * apps de SMS, dont le paquet change d'une marque à l'autre.
 */
class MessagingAppsChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, CHANNEL).also {
        it.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "installed" -> {
                val wanted = call.argument<List<String>>("packages").orEmpty()
                // Les icônes se dessinent hors du fil de l'interface.
                Thread {
                    val apps = runCatching { installed(wanted) }
                    activity.runOnUiThread {
                        apps.fold(
                            { result.success(it) },
                            { result.error("unavailable", "Installed apps can't be read", null) },
                        )
                    }
                }.start()
            }
            "send" -> {
                val target = call.argument<String>("target")
                    ?.let(ComponentName::unflattenFromString)
                    ?: return result.error("bad_args", "target is required", null)
                val intent = textIntent()
                    .setComponent(target)
                    .putExtra(Intent.EXTRA_TEXT, call.argument<String>("text") ?: "")
                result.success(
                    try {
                        activity.startActivity(intent)
                        true
                    } catch (e: Exception) {
                        // Désinstallée entre-temps, ou une activité qui refuse.
                        false
                    },
                )
            }
            else -> result.notImplemented()
        }
    }

    /** Les apps de [wanted] présentes, dans cet ordre, puis celles de SMS. */
    private fun installed(wanted: List<String>): List<Map<String, Any>> {
        val packages = activity.packageManager
        val targets = query(textIntent())
            .filter { it.activityInfo.exported && it.activityInfo.permission == null }
            .groupBy { it.activityInfo.packageName }
        val sms = query(Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:")))
            .map { it.activityInfo.packageName }
        return (wanted + sms).distinct().mapNotNull { name ->
            val target = targets[name]?.first()?.activityInfo ?: return@mapNotNull null
            describe(target, packages)
        }
    }

    private fun describe(target: ActivityInfo, packages: PackageManager): Map<String, Any> =
        mapOf(
            "target" to ComponentName(target.packageName, target.name).flattenToString(),
            "name" to target.applicationInfo.loadLabel(packages).toString(),
            "icon" to icon(target, packages),
        )

    private fun icon(target: ActivityInfo, packages: PackageManager): ByteArray {
        val bitmap = Bitmap.createBitmap(ICON_PX, ICON_PX, Bitmap.Config.ARGB_8888)
        target.applicationInfo.loadIcon(packages).apply {
            setBounds(0, 0, ICON_PX, ICON_PX)
            draw(Canvas(bitmap))
        }
        return ByteArrayOutputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
            it.toByteArray()
        }
    }

    private fun query(intent: Intent): List<ResolveInfo> =
        activity.packageManager.queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY)

    private fun textIntent() = Intent(Intent.ACTION_SEND).setType("text/plain")

    fun dispose() = channel.setMethodCallHandler(null)

    private companion object {
        const val CHANNEL = "an_ki/messaging_apps"
        const val ICON_PX = 144
    }
}
