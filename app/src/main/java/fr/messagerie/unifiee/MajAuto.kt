package fr.messagerie.unifiee

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import java.io.File
import java.util.concurrent.TimeUnit

/**
 * Mise à jour automatique (Réglages > Mise à jour, activée par défaut).
 *
 * Toutes les 6 h environ, appli fermée ou non : lit la dernière Release publique du dépôt (rien n'est envoyé),
 * télécharge l'APK et l'installe par PackageInstaller. Sur Android 12 et plus, une appli qui se met à jour
 * elle-même peut le faire sans confirmation (setRequireUserAction + UPDATE_PACKAGES_WITHOUT_USER_ACTION).
 * Si le téléphone exige quand même une confirmation (ancienne version d'Android, surcouche du fabricant),
 * une notification « Mise à jour prête » ouvre la fenêtre d'installation d'un seul appui.
 * On n'installe jamais pendant que l'appli est à l'écran : l'installation la ferme.
 */
class MajAuto(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        Moteur.init(ctx)
        val cfg = Moteur.cfg
        if (!cfg.majAuto) return Result.success()
        return try {
            val v = MiseAJour.derniere()
            if (v.numero <= MiseAJour.versionInstallee(ctx)) return Result.success()
            if (Moteur.auPremierPlan) return Result.success()           // ré-essai au prochain passage
            if (!MiseAJour.peutInstaller(ctx)) {
                if (cfg.majAutoPrevenue != v.numero) { notifierAutorisation(ctx, v); cfg.majAutoPrevenue = v.numero }
                return Result.success()
            }
            val f = MiseAJour.telecharger(ctx, v) {}
            installer(ctx, f, v)
            Result.success()
        } catch (e: Exception) {
            if (runAttemptCount < 3) Result.retry() else Result.success()
        }
    }

    companion object {
        private const val NOM = "maj.auto"
        private const val CANAL = "maj"
        private const val NOTIF = 4701
        private const val ACTION_RESULTAT = "fr.messagerie.unifiee.MAJ_RESULTAT"

        /** Programme ou annule la vérification selon le réglage. */
        fun programmer(ctx: Context) {
            val wm = WorkManager.getInstance(ctx)
            if (Moteur.cfg.majAuto) {
                val req = PeriodicWorkRequestBuilder<MajAuto>(6, TimeUnit.HOURS)
                    .setConstraints(Constraints.Builder()
                        .setRequiredNetworkType(NetworkType.CONNECTED)
                        .setRequiresBatteryNotLow(true)
                        .build())
                    .build()
                wm.enqueueUniquePeriodicWork(NOM, ExistingPeriodicWorkPolicy.KEEP, req)
            } else wm.cancelUniqueWork(NOM)
        }

        /** Installe l'APK par une session PackageInstaller (sans confirmation quand Android le permet). */
        fun installer(ctx: Context, f: File, v: MiseAJour.Version) {
            val pi = ctx.packageManager.packageInstaller
            val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
                setAppPackageName(ctx.packageName)
                setSize(f.length())
                if (Build.VERSION.SDK_INT >= 31) setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
                setInstallReason(PackageManager.INSTALL_REASON_USER)
            }
            val id = pi.createSession(params)
            pi.openSession(id).use { s ->
                s.openWrite("messagerie.apk", 0, f.length()).use { sortie ->
                    f.inputStream().use { it.copyTo(sortie) }
                    s.fsync(sortie)
                }
                val retour = Intent(ctx, Resultat::class.java).setAction(ACTION_RESULTAT).putExtra("version", v.nom)
                val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
                Moteur.cfg.majAutoEnCours = v.nom
                s.commit(PendingIntent.getBroadcast(ctx, id, retour, flags).intentSender)
            }
        }

        private fun peutNotifier(ctx: Context) = Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

        private fun canal(ctx: Context) {
            if (Build.VERSION.SDK_INT >= 26) ctx.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CANAL, "Mises à jour de l'appli", NotificationManager.IMPORTANCE_LOW).apply { setShowBadge(false) })
        }

        private fun notifier(ctx: Context, titre: String, texte: String, intention: PendingIntent) {
            if (!peutNotifier(ctx)) return
            canal(ctx)
            val n = NotificationCompat.Builder(ctx, CANAL)
                .setSmallIcon(R.drawable.ic_bulle)
                .setContentTitle(titre)
                .setContentText(texte)
                .setStyle(NotificationCompat.BigTextStyle().bigText(texte))
                .setContentIntent(intention)
                .setAutoCancel(true)
                .build()
            try { NotificationManagerCompat.from(ctx).notify(NOTIF, n) } catch (_: SecurityException) {}
        }

        private fun ouvrirAppli(ctx: Context) = PendingIntent.getActivity(ctx, NOTIF,
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

        private fun notifierAutorisation(ctx: Context, v: MiseAJour.Version) {
            val autoriser = PendingIntent.getActivity(ctx, NOTIF + 1,
                Intent(android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, android.net.Uri.parse("package:" + ctx.packageName)),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            notifier(ctx, "Messagerie ${v.nom} disponible",
                "Pour l'installer automatiquement, autorisez « Messagerie » à installer des applis (appuyez ici).", autoriser)
        }
    }

    /** Réponse de l'installeur d'Android. */
    class Resultat : BroadcastReceiver() {
        override fun onReceive(ctx: Context, intent: Intent) {
            val nom = intent.getStringExtra("version") ?: ""
            when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
                PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                    // Le téléphone demande une confirmation : on ne l'impose pas à l'écran, on prévient.
                    @Suppress("DEPRECATION")
                    val confirmer = (if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                        else intent.getParcelableExtra(Intent.EXTRA_INTENT)) ?: return
                    val pi = PendingIntent.getActivity(ctx, NOTIF + 2, confirmer.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
                    notifier(ctx, "Mise à jour $nom prête", "Appuyez pour l'installer. Vos réglages et messages sont conservés.", pi)
                }
                PackageInstaller.STATUS_SUCCESS -> {}   // l'appli redémarre : Remplacee prend le relais
                else -> {
                    Moteur.init(ctx)
                    Moteur.cfg.majAutoEnCours = ""
                    val raison = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: "raison inconnue"
                    Moteur.cfg.majAutoJournal = "Échec de l'installation de $nom : $raison"
                }
            }
        }
    }

    /** L'appli vient d'être remplacée par une nouvelle version : on relance ce qui tournait et on le dit. */
    class Remplacee : BroadcastReceiver() {
        override fun onReceive(ctx: Context, intent: Intent) {
            if (intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
            Moteur.init(ctx)
            val cfg = Moteur.cfg
            val nom = MiseAJour.nomInstalle(ctx)
            if (cfg.majAutoEnCours.isNotEmpty()) {
                cfg.majAutoEnCours = ""
                cfg.majAutoJournal = "Installée automatiquement : $nom"
                notifier(ctx, "Messagerie mise à jour", "Version $nom installée. Appuyez pour voir les nouveautés dans Réglages > Mise à jour.", ouvrirAppli(ctx))
            }
            runCatching { ServiceVeille.mettreAJour(ctx) }
        }
    }
}
