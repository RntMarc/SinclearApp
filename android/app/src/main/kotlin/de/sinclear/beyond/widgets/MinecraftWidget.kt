package de.sinclear.beyond.widgets

import android.content.Context
import android.net.Uri
import android.util.Log
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.state.getAppWidgetState
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.state.PreferencesGlanceStateDefinition
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import de.sinclear.beyond.MainActivity
import es.antonborri.home_widget.HomeWidgetGlanceWidgetReceiver
import es.antonborri.home_widget.actionStartActivity
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.TimeUnit

/// Minecraft-Widget: Live-Status des gewählten Servers.
///
/// Die Serverwahl liegt pro Widget-Instanz in den Glance-Preferences; die
/// Liste selbst schreibt die Flutter-App in den Widget-Payload. Den Status
/// fragt das Widget selbst bei mcstatus.io ab (mit Cache und Flutter-Fallback),
/// damit er nicht vom Sync-Intervall der App abhängt.
class MinecraftWidget : GlanceAppWidget() {
    override val stateDefinition = PreferencesGlanceStateDefinition

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val payload = readJsonPayload(context, KEY_MINECRAFT)
        val servers = payload?.optJSONArray("servers")
        val fallbackStatuses = payload?.optJSONArray("statuses")

        val preferences: Preferences =
            getAppWidgetState(context, PreferencesGlanceStateDefinition, id)
        val selectedId = preferences[MINECRAFT_SERVER_KEY]?.trim()?.takeUnless {
            it.isEmpty() || it == "null"
        }

        val lookup = resolveServer(servers, selectedId)
        val resolvedServer = (lookup as? ServerLookup.Found)?.server

        // Auto-Migration für Widgets, die durch den früheren Konfigurations-Bug
        // die Server-Adresse (IP) statt der serverId gespeichert haben.
        if (resolvedServer != null && resolvedServer.migratedFromAddress) {
            runCatching {
                updateAppWidgetState(context, id) { prefs ->
                    prefs[MINECRAFT_SERVER_KEY] = resolvedServer.serverId
                }
            }.onFailure {
                Log.w(TAG, "Failed to migrate minecraft server key", it)
            }
        }

        val initialStatus = if (resolvedServer != null) {
            pickFreshestStatus(
                readCachedStatus(context, resolvedServer.address),
                findStatus(fallbackStatuses, resolvedServer.serverId),
            )
        } else {
            null
        }

        provideContent {
            var status by remember(resolvedServer?.address, initialStatus?.fetchedAt) {
                mutableStateOf(initialStatus)
            }

            // `provideContent` suspendiert bis zum Ende der Glance-Session; ein
            // Refresh nach `provideContent(...)` wäre daher nicht erreichbar.
            // `LaunchedEffect` läuft in der Session und bricht sauber ab, falls
            // Android das Widget beendet.
            val address = resolvedServer?.address
            LaunchedEffect(address) {
                if (address == null) return@LaunchedEffect
                val cached = readCachedStatus(context, address)
                if (cached != null && System.currentTimeMillis() - cached.fetchedAt < CACHE_FRESH_MS) {
                    val current = status
                    if (current == null || cached.fetchedAt > current.fetchedAt) {
                        status = cached
                    }
                    return@LaunchedEffect
                }
                val fresh = withContext(Dispatchers.IO) { fetchStatus(address) } ?: return@LaunchedEffect
                writeCachedStatus(context, address, fresh)
                status = fresh
            }

            MinecraftContent(
                context = context,
                lookup = lookup,
                status = status,
            )
        }
    }
}

class MinecraftWidgetReceiver : HomeWidgetGlanceWidgetReceiver<MinecraftWidget>() {
    override val glanceAppWidget = MinecraftWidget()
}

private data class ResolvedServer(
    val serverId: String,
    val address: String,
    val migratedFromAddress: Boolean,
)

private sealed interface ServerLookup {
    data object NoServers : ServerLookup
    data object NotFound : ServerLookup
    data class Found(val server: ResolvedServer) : ServerLookup
}

internal data class MinecraftStatus(
    val online: Boolean,
    val playersOnline: Int,
    val playersMax: Int,
    val fetchedAt: Long,
)

private const val TAG = "MinecraftWidget"
private const val CACHE_PREFS = "beyond.minecraft_widget"
private const val CACHE_FRESH_MS = 30_000L
private const val NULL_UUID = "00000000000000000000000000000000"

private val httpClient: OkHttpClient = OkHttpClient.Builder()
    .connectTimeout(4, TimeUnit.SECONDS)
    .readTimeout(4, TimeUnit.SECONDS)
    .build()

private fun cacheKey(address: String): String = address.trim().lowercase()

private fun resolveServer(servers: JSONArray?, selectedId: String?): ServerLookup {
    if (servers == null || servers.length() == 0) {
        return ServerLookup.NoServers
    }

    var firstValid: ResolvedServer? = null
    var addressMatch: ResolvedServer? = null

    for (i in 0 until servers.length()) {
        val entry = servers.optJSONObject(i) ?: continue
        val serverId = entry.optNonNullString("serverId") ?: continue
        val address = entry.optNonNullString("address") ?: continue

        if (firstValid == null) {
            firstValid = ResolvedServer(serverId, address, migratedFromAddress = false)
        }
        if (selectedId != null) {
            if (serverId == selectedId) {
                return ServerLookup.Found(
                    ResolvedServer(serverId, address, migratedFromAddress = false),
                )
            }
            if (addressMatch == null && address.equals(selectedId, ignoreCase = true)) {
                addressMatch = ResolvedServer(serverId, address, migratedFromAddress = true)
            }
        }
    }

    if (selectedId == null) {
        return if (firstValid != null) ServerLookup.Found(firstValid) else ServerLookup.NoServers
    }
    if (addressMatch != null) {
        return ServerLookup.Found(addressMatch)
    }
    return if (firstValid == null) ServerLookup.NoServers else ServerLookup.NotFound
}

private fun pickFreshestStatus(
    cached: MinecraftStatus?,
    fallback: MinecraftStatus?,
): MinecraftStatus? = when {
    cached == null -> fallback
    fallback == null -> cached
    fallback.fetchedAt > cached.fetchedAt -> fallback
    else -> cached
}

private fun findStatus(statuses: JSONArray?, serverId: String): MinecraftStatus? {
    if (statuses == null) return null
    for (i in 0 until statuses.length()) {
        val entry = statuses.optJSONObject(i) ?: continue
        if (entry.optNonNullString("serverId") != serverId) continue
        if (!entry.has("online") || entry.isNull("online")) continue
        return MinecraftStatus(
            online = entry.optBoolean("online", false),
            playersOnline = maxOf(0, entry.optNullableInt("playersOnline") ?: 0),
            playersMax = maxOf(0, entry.optNullableInt("playersMax") ?: 0),
            fetchedAt = entry.optNullableLong("fetchedAt") ?: 0L,
        )
    }
    return null
}

private fun readCachedStatus(context: Context, address: String?): MinecraftStatus? {
    if (address.isNullOrBlank()) return null
    val raw = context
        .getSharedPreferences(CACHE_PREFS, Context.MODE_PRIVATE)
        .getString(cacheKey(address), null)
        ?: return null

    return runCatching {
        val json = JSONObject(raw)
        if (!json.has("online") || json.isNull("online")) return null
        MinecraftStatus(
            online = json.optBoolean("online", false),
            playersOnline = maxOf(0, json.optNullableInt("playersOnline") ?: 0),
            playersMax = maxOf(0, json.optNullableInt("playersMax") ?: 0),
            fetchedAt = json.optNullableLong("fetchedAt") ?: 0L,
        )
    }.getOrNull()
}

private fun writeCachedStatus(context: Context, address: String, status: MinecraftStatus) {
    val json = JSONObject()
        .put("online", status.online)
        .put("playersOnline", status.playersOnline)
        .put("playersMax", status.playersMax)
        .put("fetchedAt", status.fetchedAt)

    context
        .getSharedPreferences(CACHE_PREFS, Context.MODE_PRIVATE)
        .edit()
        .putString(cacheKey(address), json.toString())
        .apply()
}

private fun fetchStatus(address: String): MinecraftStatus? {
    return try {
        val url = "https://api.mcstatus.io/v2/status/java/${Uri.encode(address)}"
        val request = Request.Builder()
            .url(url)
            .header("User-Agent", "SinclearBeyond/1.0 (+https://sinclear.de)")
            .build()

        httpClient.newCall(request).execute().use { response ->
            if (!response.isSuccessful) return null
            val body = response.body?.string() ?: return null
            val json = JSONObject(body)
            if (!json.has("online") || json.isNull("online")) return null
            val online = json.optBoolean("online", false)
            val players = json.optJSONObject("players")
            val rawOnline = maxOf(0, players?.optNullableInt("online") ?: 0)
            val list = players?.optJSONArray("list")
            var realListCount = 0
            if (list != null) {
                for (i in 0 until list.length()) {
                    val entry = list.optJSONObject(i) ?: continue
                    val rawUuid = entry.optNonNullString("uuid") ?: ""
                    val uuid = rawUuid.lowercase().replace("-", "")
                    val hasRealUuid = uuid.isNotEmpty() && uuid != NULL_UUID
                    val name = entry.optNonNullString("name_clean")
                        ?: entry.optNonNullString("name_raw")
                        ?: ""
                    if (hasRealUuid || (uuid.isEmpty() && name.isNotEmpty())) {
                        realListCount++
                    }
                }
            }
            val effectiveOnline = if (!online) 0 else maxOf(rawOnline, realListCount)
            MinecraftStatus(
                online = online,
                playersOnline = effectiveOnline,
                playersMax = maxOf(0, players?.optNullableInt("max") ?: 0),
                fetchedAt = System.currentTimeMillis(),
            )
        }
    } catch (_: Exception) {
        null
    }
}

@Composable
private fun MinecraftContent(
    context: Context,
    lookup: ServerLookup,
    status: MinecraftStatus?,
) {
    val colors = resolveColors(context)
    val compact = LocalSize.current.width < 180.dp

    val title: String
    val label: String
    val route: String
    val isOnline = status?.online == true

    when (lookup) {
        ServerLookup.NoServers -> {
            title = "Kein Server geladen"
            label = "Tippen, um die App zu öffnen"
            route = "/karriere/minecraft"
        }
        ServerLookup.NotFound -> {
            title = "Server nicht gefunden"
            label = "Tippen, um zu wählen"
            route = "/karriere/minecraft"
        }
        is ServerLookup.Found -> {
            title = lookup.server.serverId
            label = when {
                status == null -> "Status nicht verfügbar"
                !status.online -> "Offline"
                else -> "${status.playersOnline}/${status.playersMax} Spieler online"
            }
            route = "/karriere/minecraft/server/${Uri.encode(lookup.server.serverId)}"
        }
    }

    val labelColor = if (lookup is ServerLookup.Found && isOnline) {
        colors.secondary
    } else {
        colors.onSurfaceVariant
    }
    val staleAge = if (lookup is ServerLookup.Found && status != null) {
        formatStaleAge(status.fetchedAt)
    } else {
        null
    }

    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(colors.background)
            .padding(16.dp)
            .clickable(
                onClick = actionStartActivity<MainActivity>(context, launchUri(route)),
            ),
        verticalAlignment = Alignment.Vertical.Top,
    ) {
        Text(
            text = "Minecraft",
            style = TextStyle(
                fontSize = 13.sp,
                fontWeight = FontWeight.Bold,
                color = ColorProvider(colors.primary),
            ),
        )
        Spacer(modifier = GlanceModifier.height(8.dp))
        Text(
            text = title,
            maxLines = 1,
            style = TextStyle(
                fontSize = if (compact) 15.sp else 17.sp,
                fontWeight = FontWeight.Bold,
                color = ColorProvider(colors.onSurface),
            ),
        )
        Spacer(modifier = GlanceModifier.height(4.dp))
        Text(
            text = label,
            maxLines = 2,
            style = TextStyle(fontSize = 13.sp, color = ColorProvider(labelColor)),
        )
        if (staleAge != null) {
            Spacer(modifier = GlanceModifier.height(2.dp))
            Text(
                text = "Stand: $staleAge",
                maxLines = 1,
                style = TextStyle(
                    fontSize = 11.sp,
                    color = ColorProvider(colors.onSurfaceVariant),
                ),
            )
        }
    }
}
