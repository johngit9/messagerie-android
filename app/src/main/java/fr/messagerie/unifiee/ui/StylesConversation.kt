package fr.messagerie.unifiee.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.unit.dp
import fr.messagerie.unifiee.Affichage
import fr.messagerie.unifiee.Source

/** Façon d'afficher l'état de vos messages envoyés. */
enum class Accuses { COCHES, CERCLES, TEXTE, AUCUN }

/**
 * Apparence d'une conversation « comme l'appli d'origine » (Réglages > Apparence > Style des conversations,
 * un interrupteur par messagerie). On reprend les conventions (couleurs, formes, accusés, gestes),
 * jamais les logos ni les éléments de marque. `null` = apparence unifiée de l'appli.
 */
data class StyleConv(
    val origine: Boolean = false,
    val fond: Color? = null,                 // fond derrière les messages
    val degrade: List<Color>? = null,        // fond en dégradé (Telegram)
    val motif: Color? = null,                // petits points sur le fond (WhatsApp, Telegram)
    val enTete: Color? = null,               // barre du haut
    val enTeteTexte: Color? = null,
    val bulleMoi: Color? = null, val texteMoi: Color? = null,
    val bulleAutre: Color? = null, val texteAutre: Color? = null,
    val heure: Color? = null,                // heure dans les bulles
    val rayon: Int = 18,                     // arrondi des bulles (dp)
    val pointeHaut: Boolean = false,         // coin pointu en haut du premier message du bloc (WhatsApp)
    val pointeBas: Boolean = false,          // coin pointu en bas du dernier message du bloc (Telegram)
    val heureSous: Boolean = false,          // heure et accusé sous la bulle (Signal, SMS)
    val accuses: Accuses = Accuses.COCHES,
    val luCouleur: Color = Color(0xFF7FD4FF),
    val plat: Boolean = false,               // pas de bulles : fil plat avec photo, nom et heure (LinkedIn)
    val cartes: Boolean = false,             // nom et heure dans la carte des autres (Teams)
    val ombre: Boolean = false,              // légère ombre sous les bulles (WhatsApp)
    val puceJour: Color? = null, val puceJourTexte: Color? = null,   // date du jour dans une pastille
    val saisie: Color? = null,               // champ de saisie
    val glisser: Int = 1,                    // glisser pour répondre : 1 vers la droite, -1 vers la gauche
    val toucherOuvreMenu: Boolean = false,   // un simple appui ouvre réactions et actions (Telegram)
    val lecteurs: Boolean = false,           // pastilles des lecteurs sous le dernier message lu (Element)
    val vu: Boolean = false,                 // « Vu » avec la pastille du contact sous votre dernier message lu (LinkedIn)
    val barreActions: Boolean = false,       // appui long : réactions et actions dans une barre en bas (Signal)
)

/** Le style d'une conversation : celui de l'appli d'origine si l'interrupteur de la messagerie est activé. */
@Composable
fun styleConv(s: Source): StyleConv {
    if (Affichage.styleOrigine[s] == false) return StyleConv()
    val sombre = MaterialTheme.colorScheme.surface.luminance() < 0.5f
    return styleOrigine(s, sombre)
}

fun styleOrigine(s: Source, sombre: Boolean): StyleConv = when (s) {
    Source.WHATSAPP -> if (sombre) StyleConv(true, fond = Color(0xFF0B141A), motif = Color(0x0FFFFFFF), enTete = Color(0xFF1F2C34), enTeteTexte = Color(0xFFE9EDEF),
            bulleMoi = Color(0xFF005C4B), texteMoi = Color(0xFFE9EDEF), bulleAutre = Color(0xFF202C33), texteAutre = Color(0xFFE9EDEF),
            heure = Color(0xFF8696A0), rayon = 8, pointeHaut = true, luCouleur = Color(0xFF53BDEB), ombre = true,
            puceJour = Color(0xFF182229), puceJourTexte = Color(0xFF8696A0), saisie = Color(0xFF202C33))
        else StyleConv(true, fond = Color(0xFFEFEAE2), motif = Color(0x09000000), enTete = Color.White, enTeteTexte = Color(0xFF111B21),
            bulleMoi = Color(0xFFD9FDD3), texteMoi = Color(0xFF111B21), bulleAutre = Color.White, texteAutre = Color(0xFF111B21),
            heure = Color(0xFF667781), rayon = 8, pointeHaut = true, luCouleur = Color(0xFF53BDEB), ombre = true,
            puceJour = Color.White, puceJourTexte = Color(0xFF54656F), saisie = Color.White)
    Source.TELEGRAM -> if (sombre) StyleConv(true, fond = Color(0xFF0E1621), motif = Color(0x0AFFFFFF), enTete = Color(0xFF212D3B), enTeteTexte = Color.White,
            bulleMoi = Color(0xFF2B5278), texteMoi = Color.White, bulleAutre = Color(0xFF182533), texteAutre = Color.White,
            heure = Color(0xFF8BA3BC), rayon = 16, pointeBas = true, luCouleur = Color(0xFF6CC2FF),
            puceJour = Color(0x66000000), puceJourTexte = Color.White, saisie = Color(0xFF17212B), glisser = -1, toucherOuvreMenu = true)
        else StyleConv(true, degrade = listOf(Color(0xFFC9DCA8), Color(0xFF9FC3A9), Color(0xFF8DB7B5)), motif = Color(0x24FFFFFF),
            enTete = Color(0xFF517DA2), enTeteTexte = Color.White,
            bulleMoi = Color(0xFFEFFEDD), texteMoi = Color.Black, bulleAutre = Color.White, texteAutre = Color.Black,
            heure = Color(0xFF6E8A6E), rayon = 16, pointeBas = true, luCouleur = Color(0xFF4FAE4E),
            puceJour = Color(0x2E000000), puceJourTexte = Color.White, saisie = Color.White, glisser = -1, toucherOuvreMenu = true)
    Source.SIGNAL -> if (sombre) StyleConv(true, fond = Color(0xFF121212), enTete = Color(0xFF121212), enTeteTexte = Color(0xFFE9E9E9),
            bulleMoi = Color(0xFF2C6BED), texteMoi = Color.White, bulleAutre = Color(0xFF303133), texteAutre = Color(0xFFE9E9E9),
            heure = Color(0xFFA0A0A5), rayon = 18, heureSous = true, accuses = Accuses.CERCLES, luCouleur = Color(0xFFA0A0A5), saisie = Color(0xFF303133), barreActions = true)
        else StyleConv(true, fond = Color.White, enTete = Color.White, enTeteTexte = Color(0xFF1B1B1D),
            bulleMoi = Color(0xFF2C6BED), texteMoi = Color.White, bulleAutre = Color(0xFFE9E9EB), texteAutre = Color(0xFF1B1B1D),
            heure = Color(0xFF6B6B70), rayon = 18, heureSous = true, accuses = Accuses.CERCLES, luCouleur = Color(0xFF6B6B70), saisie = Color(0xFFF0F0F2), barreActions = true)
    Source.SMS -> if (sombre) StyleConv(true, fond = Color(0xFF131314), enTete = Color(0xFF131314), enTeteTexte = Color(0xFFE3E3E3),
            bulleMoi = Color(0xFF0842A0), texteMoi = Color(0xFFD3E3FD), bulleAutre = Color(0xFF303030), texteAutre = Color(0xFFE3E3E3),
            heure = Color(0xFFC4C7C5), rayon = 20, heureSous = true, accuses = Accuses.TEXTE, saisie = Color(0xFF303030))
        else StyleConv(true, fond = Color(0xFFF8FAFD), enTete = Color(0xFFF8FAFD), enTeteTexte = Color(0xFF1F1F1F),
            bulleMoi = Color(0xFFD3E3FD), texteMoi = Color(0xFF041E49), bulleAutre = Color(0xFFE9EEF6), texteAutre = Color(0xFF1F1F1F),
            heure = Color(0xFF444746), rayon = 20, heureSous = true, accuses = Accuses.TEXTE, saisie = Color(0xFFE9EEF6))
    Source.LINKEDIN -> if (sombre) StyleConv(true, fond = Color(0xFF1B1F23), enTete = Color(0xFF1B1F23), enTeteTexte = Color(0xFFE9E9E9),
            texteMoi = Color(0xFFE9E9E9), texteAutre = Color(0xFFE9E9E9), heure = Color(0xFFA0A0A0), plat = true, accuses = Accuses.AUCUN, saisie = Color(0xFF38434F), vu = true)
        else StyleConv(true, fond = Color.White, enTete = Color.White, enTeteTexte = Color(0xFF191919),
            texteMoi = Color(0xFF191919), texteAutre = Color(0xFF191919), heure = Color(0xFF666666), plat = true, accuses = Accuses.AUCUN, saisie = Color(0xFFF3F2EF), vu = true)
    Source.ELEMENT -> if (sombre) StyleConv(true, fond = Color(0xFF101317), enTete = Color(0xFF101317), enTeteTexte = Color(0xFFEBEEF2),
            bulleMoi = Color(0xFF1F3A32), texteMoi = Color(0xFFEBEEF2), bulleAutre = Color(0xFF26282D), texteAutre = Color(0xFFEBEEF2),
            heure = Color(0xFF9199A4), rayon = 12, luCouleur = Color(0xFF0DBD8C), saisie = Color(0xFF26282D), lecteurs = true)
        else StyleConv(true, fond = Color.White, enTete = Color.White, enTeteTexte = Color(0xFF1B1D22),
            bulleMoi = Color(0xFFE3F5EE), texteMoi = Color(0xFF1B1D22), bulleAutre = Color(0xFFF0F2F5), texteAutre = Color(0xFF1B1D22),
            heure = Color(0xFF656D77), rayon = 12, luCouleur = Color(0xFF0B6E4F), saisie = Color(0xFFF0F2F5), lecteurs = true)
    Source.TEAMS -> if (sombre) StyleConv(true, fond = Color(0xFF1F1F1F), enTete = Color(0xFF292929), enTeteTexte = Color.White,
            bulleMoi = Color(0xFF2F2F4A), texteMoi = Color.White, bulleAutre = Color(0xFF292929), texteAutre = Color.White,
            heure = Color(0xFFADADAD), rayon = 6, cartes = true, accuses = Accuses.AUCUN)
        else StyleConv(true, fond = Color(0xFFF5F5F5), enTete = Color.White, enTeteTexte = Color(0xFF242424),
            bulleMoi = Color(0xFFE8EBFA), texteMoi = Color(0xFF242424), bulleAutre = Color.White, texteAutre = Color(0xFF242424),
            heure = Color(0xFF616161), rayon = 6, cartes = true, accuses = Accuses.AUCUN, ombre = true)
}

/** Fond derrière les messages : couleur unie ou dégradé, et petits points façon papier peint. */
fun Modifier.fondConversation(st: StyleConv): Modifier = if (st.fond == null && st.degrade == null) this else drawBehind {
    st.degrade?.let { drawRect(Brush.linearGradient(it, start = Offset(0f, 0f), end = Offset(size.width * 0.4f, size.height))) }
        ?: drawRect(st.fond!!)
    st.motif?.let { c ->
        val pas = 18.dp.toPx(); val r = 1.3.dp.toPx()
        var y = pas / 2
        var ligne = 0
        while (y < size.height) {
            var x = if (ligne % 2 == 0) pas / 2 else pas
            while (x < size.width) { drawCircle(c, r, Offset(x, y)); x += pas }
            y += pas; ligne++
        }
    }
}

/* ---------- Lisibilité (contraste WCAG) ---------- */

/** Rapport de contraste WCAG 2 entre deux couleurs (1 à 21). */
fun contraste(a: Color, b: Color): Float {
    val la = a.luminance(); val lb = b.luminance()
    return (maxOf(la, lb) + 0.05f) / (minOf(la, lb) + 0.05f)
}

/**
 * La couleur, foncée (ou éclaircie sur fond sombre) juste assez pour atteindre le contraste [mini] sur [fond] :
 * 4,5 pour du texte (WCAG AA), 3 pour une icône. La teinte d'origine est gardée autant que possible.
 */
fun Color.lisibleSur(fond: Color, mini: Float = 4.5f): Color {
    val f = if (fond.alpha < 1f) fond.compositeOver(Color.White) else fond
    val depart = if (alpha < 1f) compositeOver(f) else this
    if (contraste(depart, f) >= mini) return depart
    val cible = if (contraste(Color.Black, f) >= contraste(Color.White, f)) Color.Black else Color.White
    var t = 0.05f
    while (t < 1f) {
        val c = lerp(depart, cible, t)
        if (contraste(c, f) >= mini) return c
        t += 0.05f
    }
    return cible
}

/** Bulle colorée qui porte du texte blanc : la teinte de la messagerie, foncée si besoin pour un contraste AA. */
fun Color.pourTexteBlanc(): Color {
    if (contraste(Color.White, this) >= 4.6f) return this
    var t = 0.04f
    while (t < 1f) {
        val c = lerp(this, Color.Black, t)
        if (contraste(Color.White, c) >= 4.6f) return c
        t += 0.04f
    }
    return Color.Black
}

/**
 * Texte des messages : un peu plus grand que le corps Material (17 sp au lieu de 16), interligne aéré
 * et espacement des lettres resserré (0,5 sp de Material gêne la lecture des longs messages).
 * Suit la police et la taille du texte choisies dans Réglages > Apparence.
 */
@Composable
fun styleMessage(): androidx.compose.ui.text.TextStyle = MaterialTheme.typography.bodyLarge.copy(
    fontSize = androidx.compose.ui.unit.TextUnit(17f, androidx.compose.ui.unit.TextUnitType.Sp),
    lineHeight = androidx.compose.ui.unit.TextUnit(24f, androidx.compose.ui.unit.TextUnitType.Sp),
    letterSpacing = androidx.compose.ui.unit.TextUnit(0.15f, androidx.compose.ui.unit.TextUnitType.Sp),
)
