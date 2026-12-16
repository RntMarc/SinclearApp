package de.sinclear.beyond.widgets

import android.content.Context
import android.net.Uri
import androidx.compose.runtime.Composable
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
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.TimeUnit

/// Minecraft-Widget: Live-Status des gewählten Servers.
///
/// Die Serverwahl liegt pro Widget-Instanz in den Glance-Preferences; die
/// Liste selbst schreibt die Flutter-App in den Widget-Payload. Den Status
/// fragt das Widget selbst bei mcstatus.io ab (mit Cache als Fallback), damit
/// er nicht vom 15-Minuten-Sync der App abhängt.
class MinecraftWidget : GlanceAppWidget() {
    override val stateDefinition = PreferencesGlanceStateDefinition

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val payload = widgetData(context)
            .getString(KEY_MINECRAFT, null)
            ?.let { runCatching { JSONObject(it) }.getOrNull() }
        val servers = payload?.optJSONArray("servers")
        val fallbackStatuses = payload?.optJSONArray("statuses")

        val preferences: Preferences =
            getAppWidgetState(context, PreferencesGlanceStateDefinition, id)
        val selectedId = preferences[MINECRAFT_SERVER_KEY]
        val server = findServer(servers, selectedId)
        val serverId = selectedId ?: server?.optString("serverId")?.takeUnless { it.isBlank() }
        val address = server?.optString("address")?.takeUnless { it.isBlank() }

        val status = readCachedStatus(context, address)
            ?: findStatus(fallbackStatuses, serverId)

        provideContent {
            MinecraftContent(
                context = context,
                serverId = serverId,
                hasAddress = address != null,
                status = status,
            )
        }

        refreshInBackground(context, id, address)
    }

    /// Rendert sofort aus dem Cache und aktualisiert danach still im Hintergrund.
    private fun refreshInBackground(context: Context, id: GlanceId, address: String?) {
        if (address == null) return
        val cached = readCachedStatus(context, address)
        if (cached != null && System.currentTimeMillis() - cached.fetchedAt < CACHE_FRESH_MS) {
            return
        }

        CoroutineScope(Dispatchers.IO).launch {
            val status = fetchStatus(address) ?: return@launch
            writeCachedStatus(context, address, status)
            MinecraftWidget().update(context, id)
        }
    }
}

class MinecraftWidgetReceiver : HomeWidgetGlanceWidgetReceiver<MinecraftWidget>() {
    override val glanceAppWidget = MinecraftWidget()
}

internal data class MinecraftStatus(
    val online: Boolean,
    val playersOnline: Int,
    val playersMax: Int,
    val fetchedAt: Long,
)

private const val CACHE_PREFS = "beyond.minecraft_widget"
private const val CACHE_FRESH_MS = 30_000L
private const val NULL_UUID = "00000000000000000000000000000000"

private val httpClient: OkHttpClient = OkHttpClient.Builder()
    .connectTimeout(4, TimeUnit.SECONDS)
    .readTimeout(4, TimeUnit.SECONDS)
    .build()

private fun findServer(servers: JSONArray?, serverId: String?): JSONObject? {
    if (servers == null) return null
    var first: JSONObject? = null
    for (i in 0 until servers.length()) {
        val server = servers.optJSONObject(i) ?: continue
        if (first == null) first = server
        if (serverId != null && server.optString("serverId") == serverId) return server
    }
    return first
}

private fun findStatus(statuses: JSONArray?, serverId: String?): MinecraftStatus? {
    if (statuses == null || serverId == null) return null
    for (i in 0 until statuses.length()) {
        val entry = statuses.optJSONObject(i) ?: continue
        if (entry.optString("serverId") != serverId) continue
        return MinecraftStatus(
            online = entry.optBoolean("online", false),
            playersOnline = entry.optInt("playersOnline", 0),
            playersMax = entry.optInt("playersMax", 0),
            fetchedAt = entry.optLong("fetchedAt", 0),
        )
    }
    return null
}

private fun readCachedStatus(context: Context, address: String?): MinecraftStatus? {
    if (address == null) return null
    val raw = context
        .getSharedPreferences(CACHE_PREFS, Context.MODE_PRIVATE)
        .getString(address, null)
        ?: return null

    return runCatching {
        val json = JSONObject(raw)
        MinecraftStatus(
            online = json.optBoolean("online", false),
            playersOnline = json.optInt("playersOnline", 0),
            playersMax = json.optInt("playersMax", 0),
            fetchedAt = json.optLong("fetchedAt", 0),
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
        .putString(address, json.toString())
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
            val online = json.optBoolean("online", false)
            val players = json.optJSONObject("players")
            val rawOnline = players?.optInt("online", 0) ?: 0
            val list = players?.optJSONArray("list")
            var realListCount = 0
            if (list != null) {
                for (i in 0 until list.length()) {
                    val entry = list.optJSONObject(i) ?: continue
                    val uuid = entry.optString("uuid", "").trim().lowercase().replace("-", "")
                    val hasRealUuid = uuid.isNotEmpty() && uuid != NULL_UUID
                    val name = entry.optString("name_clean", entry.optString("name_raw", "")).trim()
                    if (hasRealUuid || (uuid.isEmpty() && name.isNotEmpty())) {
                        realListCount++
                    }
                }
            }
            val effectiveOnline = if (!online) 0 else maxOf(rawOnline, realListCount)
            MinecraftStatus(
                online = online,
                playersOnline = effectiveOnline,
                playersMax = players?.optInt("max", 0) ?: 0,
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
    serverId: String?,
    hasAddress: Boolean,
    status: MinecraftStatus?,
) {
    val colors = resolveColors(context)
    val compact = LocalSize.current.width < 180.dp

    val label = when {
        serverId == null -> "Kein Server gewählt"
        !hasAddress -> "Keine Adresse hinterlegt"
        status == null -> "Status nicht verfügbar"
        !status.online -> "Offline"
        else -> "${status.playersOnline}/${status.playersMax} Spieler online"
    }
    val labelColor = if (status?.online == true) colors.secondary else colors.onSurfaceVariant

    val route = serverId?.let { "/karriere/minecraft/server/$it" }
    var modifier = GlanceModifier
        .fillMaxSize()
        .background(colors.background)
        .padding(16.dp)
    if (route != null) {
        modifier = modifier.clickable(
            onClick = actionStartActivity<MainActivity>(context, launchUri(route)),
        )
    }

    Column(
        modifier = modifier,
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
            text = serverId ?: "Server",
            style = TextStyle(
                fontSize = if (compact) 15.sp else 17.sp,
                fontWeight = FontWeight.Bold,
                color = ColorProvider(colors.onSurface),
            ),
        )
        Spacer(modifier = GlanceModifier.height(4.dp))
        Text(
            text = label,
            style = TextStyle(fontSize = 13.sp, color = ColorProvider(labelColor)),
        )
    }
}
