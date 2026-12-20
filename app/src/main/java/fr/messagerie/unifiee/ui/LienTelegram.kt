package fr.messagerie.unifiee.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import fr.messagerie.unifiee.LiensTelegram
import fr.messagerie.unifiee.Moteur
import kotlinx.coroutines.launch

/**
 * Lien Telegram en cours d'ouverture dans Messagerie : avancement, confirmation avant de rejoindre
 * un canal ou un groupe, ou repli sur l'appli Telegram. `ouvrir` reçoit la clé de la conversation trouvée.
 */
@Composable
fun DialogueLienTelegram(ouvrir: (String) -> Unit) {
    val d by LiensTelegram.demande.collectAsState()
    val demande = d ?: return
    val ctx = LocalContext.current
    val portee = rememberCoroutineScope()
    // null = recherche en cours
    var resultat by remember(demande) { mutableStateOf<Moteur.OuvertureTelegram?>(null) }
    var enCours by remember(demande) { mutableStateOf(true) }
    val fermer = { LiensTelegram.demande.value = null }
    val versTelegram = { fermer(); LiensTelegram.ouvrirDansTelegram(ctx, demande.url) }

    fun traiter(r: Moteur.OuvertureTelegram) {
        enCours = false
        if (r is Moteur.OuvertureTelegram.Ouverte) { fermer(); ouvrir(r.cle) } else resultat = r
    }
    LaunchedEffect(demande) {
        if (!Moteur.cfg.configure) { versTelegram(); return@LaunchedEffect }
        traiter(Moteur.ouvrirLienTelegram(demande.cible, rejoindre = false))
    }

    val titre = when (val c = demande.cible) {
        is LiensTelegram.Cible.Nom -> "@${c.nom}"
        is LiensTelegram.Cible.Invitation -> "Invitation Telegram"
    }
    val r = resultat
    AlertDialog(
        onDismissRequest = fermer,
        title = { Text(titre) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                when {
                    enCours -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.5.dp)
                        Text(if (r == null) "Ouverture dans Messagerie…" else "Inscription en cours…")
                    }
                    r is Moteur.OuvertureTelegram.ARejoindre -> Text(
                        if (demande.cible is LiensTelegram.Cible.Invitation) "Ce lien invite à rejoindre un groupe ou un canal Telegram. Le rejoindre ?"
                        else "C'est un canal ou un groupe Telegram. Le rejoindre pour le lire dans Messagerie ?")
                    r is Moteur.OuvertureTelegram.Echec -> Text(r.message)
                }
                if (r is Moteur.OuvertureTelegram.ARejoindre && !enCours) Text("Si vous en faites déjà partie, il s'ouvre simplement. Dans un groupe, les membres peuvent voir que vous l'avez rejoint.",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        },
        confirmButton = {
            if (r is Moteur.OuvertureTelegram.ARejoindre && !enCours) TextButton(onClick = {
                enCours = true
                portee.launch { traiter(Moteur.ouvrirLienTelegram(demande.cible, rejoindre = true)) }
            }) { Text("Rejoindre") }
            else TextButton(onClick = versTelegram) { Text("Ouvrir dans Telegram") }
        },
        dismissButton = {
            Row {
                if (r is Moteur.OuvertureTelegram.ARejoindre && !enCours) TextButton(onClick = versTelegram) { Text("Telegram") }
                TextButton(onClick = fermer) { Text(if (enCours) "Annuler" else "Fermer") }
            }
        }
    )
}
