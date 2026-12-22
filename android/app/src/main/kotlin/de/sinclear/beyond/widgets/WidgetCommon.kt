package de.sinclear.beyond.widgets

import android.content.Context
import android.content.res.Configuration
import android.net.Uri
import androidx.compose.ui.graphics.Color
import androidx.datastore.preferences.core.stringPreferencesKey
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONObject
import java.time.LocalDate

// Data-Keys (müssen mit lib/features/widgets/widget_data_sync.dart übereinstimmen).
internal const val KEY_ACTIVITY = "activity"
internal const val KEY_TODAY = "today"
internal const val KEY_TRIP = "trip"
internal const val KEY_MINECRAFT = "minecraft"
internal const val KEY_THEME = "theme"

/// Gewählter Minecraft-Server je Widget-Instanz (Glance-Preferences).
internal val MINECRAFT_SERVER_KEY = stringPreferencesKey("minecraft_server_id")

// Click-URI-Schema: `beyond://app<route>` → Flutter übernimmt den Pfad als
// go_router-Route (siehe WidgetLaunchHandler).
private const val SCHEME = "beyond"

internal fun widgetData(context: Context) = HomeWidgetPlugin.getData(context)

/// Liest und parst einen JSON-Payload aus den Widget-Daten (`null` bei fehlenden
/// oder defekten Daten).
internal fun readJsonPayload(context: Context, key: String): JSONObject? =
    widgetData(context)
        .getString(key, null)
        ?.let { runCatching { JSONObject(it) }.getOrNull() }

/// Liefert einen nicht-leeren String oder `null`, auch wenn JSON explizit `null`
/// enthält (Androids `JSONObject.optString` gibt dann sonst `"null"` zurück).
internal fun JSONObject.optNonNullString(key: String): String? {
    if (!has(key) || isNull(key)) return null
    val value = optString(key, "").trim()
    return value.takeUnless { it.isEmpty() || it == "null" }
}

/// Liefert ein `Int` oder `null`, auch wenn JSON explizit `null` enthält
/// (Androids `JSONObject.optInt` liefert sonst den Fallback-Wert statt `null`).
internal fun JSONObject.optNullableInt(key: String): Int? {
    if (!has(key) || isNull(key)) return null
    return when (val value = opt(key)) {
        is Number -> value.toInt()
        is String -> value.trim().toIntOrNull()
        else -> null
    }
}

/// Liefert ein `Long` oder `null`, auch wenn JSON explizit `null` enthält.
internal fun JSONObject.optNullableLong(key: String): Long? {
    if (!has(key) || isNull(key)) return null
    return when (val value = opt(key)) {
        is Number -> value.toLong()
        is String -> value.trim().toLongOrNull()
        else -> null
    }
}

/// Parst ein ziviles ISO-Datum (`YYYY-MM-DD`) oder liefert `null`.
internal fun parseIsoLocalDate(raw: String?): LocalDate? {
    if (raw.isNullOrBlank()) return null
    return runCatching { LocalDate.parse(raw.trim().take(10)) }.getOrNull()
}

/// Formatiert das Alter eines gecachten Zeitstempels für Stale-Hinweise.
/// Liefert `null`, wenn die Daten frisch genug sind (< 15 Min.) oder ungültig.
internal fun formatStaleAge(fetchedAtMs: Long, nowMs: Long = System.currentTimeMillis()): String? {
    if (fetchedAtMs <= 0L) return null
    val ageMinutes = (nowMs - fetchedAtMs) / 60_000L
    if (ageMinutes < 15L) return null
    return when {
        ageMinutes < 60L -> "vor $ageMinutes Min."
        ageMinutes < 24L * 60L -> "vor ${ageMinutes / 60L} Std."
        else -> {
            val days = ageMinutes / (24L * 60L)
            if (days == 1L) "vor 1 Tag" else "vor $days Tagen"
        }
    }
}

/// Baut eine sichere Click-URI (`beyond://app/<route>`). Ungültige, leere oder
/// `"null"`-Routen fallen sauber auf `/` zurück.
internal fun launchUri(route: String?): Uri {
    val safeRoute = route
        ?.trim()
        ?.takeUnless { it.isEmpty() || it == "null" }
        ?.let { if (it.startsWith("/")) it else "/$it" }
        ?: "/"
    return Uri.parse("$SCHEME://app$safeRoute")
}

internal fun parseColor(hex: String?, fallback: Color): Color {
    if (hex.isNullOrBlank()) return fallback
    return try {
        Color(android.graphics.Color.parseColor(hex))
    } catch (_: Exception) {
        fallback
    }
}

/// Die für die Widgets nötigen Farben. Look & Feel bleibt Material 3
/// (Systemschrift, keine Shapes), nur die Farben kommen aus den DesignTokens
/// der aktiven App-Variante (Light/Dark im Theme-Payload).
internal data class WidgetColors(
    val primary: Color,
    val secondary: Color,
    val background: Color,
    val onSurface: Color,
    val onSurfaceVariant: Color,
)

private fun isDark(context: Context): Boolean =
    (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
        Configuration.UI_MODE_NIGHT_YES

/// Löst die Token-Farben für die aktuelle Helligkeit auf; fällt vor dem
/// ersten Sync auf die Materia-Pop-Fallback-Palette zurück.
internal fun resolveColors(context: Context): WidgetColors {
    val section = readJsonPayload(context, KEY_THEME)
        ?.optJSONObject(if (isDark(context)) "dark" else "light")

    fun c(key: String, fb: Long): Color =
        parseColor(section?.optNonNullString(key), Color(fb))

    return if (isDark(context)) {
        WidgetColors(
            primary = c("primary", 0xFFA78BFA),
            secondary = c("secondary", 0xFFF0A6D4),
            background = c("background", 0xFF1A0F2E),
            onSurface = c("onSurface", 0xFFF3EEFF),
            onSurfaceVariant = c("onSurfaceVariant", 0xFFB6A8D6),
        )
    } else {
        WidgetColors(
            primary = c("primary", 0xFF7C3AED),
            secondary = c("secondary", 0xFFF472B6),
            background = c("background", 0xFFFDF2F8),
            onSurface = c("onSurface", 0xFF1F1147),
            onSurfaceVariant = c("onSurfaceVariant", 0xFF6B6380),
        )
    }
}
