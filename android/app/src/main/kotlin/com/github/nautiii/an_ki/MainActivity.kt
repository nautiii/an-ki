package com.github.nautiii.an_ki

import android.Manifest
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    /** Numéro choisi pour une personne, appel et SMS (`PhoneContactService`). */
    private var phoneContact: PhoneContactChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // quick_actions rend le raccourci du lanceur qui a ouvert l'app tant
        // que son extra reste sur l'intent : recréée, ou rouverte depuis les
        // apps récentes après la mort du processus, l'activité le rejouerait
        // (la feuille d'ajout se rouvrirait seule).
        if (savedInstanceState != null ||
            (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        ) {
            intent.removeExtra(QUICK_ACTION_EXTRA)
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        phoneContact = PhoneContactChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        // flutter_local_notifications ne dit pas si Android peut encore
        // afficher sa boîte de permission après un refus : sans elle, seuls
        // les réglages de l'app accordent les notifications
        // (NotificationService.requestAccess).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NOTIFICATION_PERMISSION_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canAskAgain" -> result.success(canAskAgainForNotifications())
                    else -> result.notImplemented()
                }
            }
        // Écrans sensibles (Finances) : ni capture, ni enregistrement, ni
        // aperçu dans les apps récentes tant qu'ils sont affichés
        // (ScreenPrivacyService).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SCREEN_PRIVACY_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setSecure" -> {
                        if (call.argument<Boolean>("secure") == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        // Le scanner garde l'écran allumé tant qu'il est ouvert
        // (ScreenAwakeService) ; Android ne l'applique qu'au premier plan.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SCREEN_AWAKE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setAwake" -> {
                        if (call.argument<Boolean>("awake") == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        phoneContact?.dispose()
        phoneContact = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Deprecated("Le sélecteur de contacts répond par startActivityForResult.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (phoneContact?.onActivityResult(requestCode, resultCode, data) == true) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    /**
     * Vrai quand Android reproposera sa boîte de permission : un seul refus
     * jusqu'ici. Faux après deux refus, et avant Android 13, où les
     * notifications ne se demandent pas (elles se coupent dans les réglages).
     */
    private fun canAskAgainForNotifications(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)

    private companion object {
        const val NOTIFICATION_PERMISSION_CHANNEL = "an_ki/notification_permission"
        const val SCREEN_PRIVACY_CHANNEL = "an_ki/screen_privacy"
        const val SCREEN_AWAKE_CHANNEL = "an_ki/screen_awake"

        // Clé interne du plugin (QuickActions.EXTRA_ACTION, quick_actions_android
        // 1.0.34) : à revérifier à chaque montée de version.
        const val QUICK_ACTION_EXTRA = "some unique action key"
    }
}
