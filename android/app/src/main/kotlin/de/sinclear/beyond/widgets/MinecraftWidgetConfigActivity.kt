package de.sinclear.beyond.widgets

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.ListView
import android.widget.TextView
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.state.updateAppWidgetState
import de.sinclear.beyond.MainActivity
import de.sinclear.beyond.R
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/// Serverauswahl beim Platzieren des Minecraft-Widgets.
///
/// Die Serverliste kommt aus dem Widget-Payload, den die Flutter-App beim
/// Sync schreibt (kein eigener API-Zugriff nativ). Die Auswahl wird pro
/// Widget-Instanz in den Glance-Preferences gespeichert.
class MinecraftWidgetConfigActivity : Activity() {
    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    private data class ServerOption(
        val serverId: String,
        val address: String,
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)

        appWidgetId = intent?.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        setContentView(R.layout.widget_minecraft_config)

        val servers = readServers()
        val list = findViewById<ListView>(R.id.minecraftServerList)
        val empty = findViewById<TextView>(R.id.minecraftServerEmpty)

        if (servers.isEmpty()) {
            empty.visibility = View.VISIBLE
            list.visibility = View.GONE
        } else {
            empty.visibility = View.GONE
            list.adapter = ArrayAdapter(
                this,
                android.R.layout.simple_list_item_1,
                servers.map { it.serverId },
            )
            list.setOnItemClickListener { _, _, position, _ ->
                select(servers[position].serverId)
            }
        }

        findViewById<Button>(R.id.minecraftServerOpenApp).setOnClickListener {
            startActivity(Intent(this, MainActivity::class.java))
            finish()
        }
        findViewById<Button>(R.id.minecraftServerCancel).setOnClickListener {
            finish()
        }
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    private fun readServers(): List<ServerOption> {
        val payload = readJsonPayload(this, KEY_MINECRAFT) ?: return emptyList()
        val servers = payload.optJSONArray("servers") ?: return emptyList()

        return (0 until servers.length()).mapNotNull { index ->
            val entry = servers.optJSONObject(index) ?: return@mapNotNull null
            val serverId = entry.optNonNullString("serverId") ?: return@mapNotNull null
            val address = entry.optNonNullString("address") ?: return@mapNotNull null
            ServerOption(serverId = serverId, address = address)
        }
    }

    private fun select(serverId: String) {
        val context = this
        scope.launch {
            try {
                val glanceId = GlanceAppWidgetManager(context).getGlanceIdBy(appWidgetId)
                updateAppWidgetState(
                    context,
                    glanceId,
                ) { preferences ->
                    preferences[MINECRAFT_SERVER_KEY] = serverId
                }
                MinecraftWidget().update(context, glanceId)

                setResult(
                    RESULT_OK,
                    Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId),
                )
            } catch (e: Exception) {
                Log.w("MinecraftWidgetConfig", "Failed to save selected server", e)
            } finally {
                finish()
            }
        }
    }
}
