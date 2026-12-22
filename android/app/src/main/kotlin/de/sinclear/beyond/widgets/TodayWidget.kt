package de.sinclear.beyond.widgets

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import de.sinclear.beyond.MainActivity
import es.antonborri.home_widget.HomeWidgetGlanceWidgetReceiver
import es.antonborri.home_widget.actionStartActivity
import java.time.LocalDate

/// Heute-Widget: die Termine des heutigen Tages (aus `/calendar/all`).
class TodayWidget : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent { TodayContent(context) }
    }
}

class TodayWidgetReceiver : HomeWidgetGlanceWidgetReceiver<TodayWidget>() {
    override val glanceAppWidget = TodayWidget()
}

@Composable
private fun TodayContent(context: Context) {
    val payload = readJsonPayload(context, KEY_TODAY)
    val items = payload?.optJSONArray("items")
    val payloadDate = parseIsoLocalDate(payload?.optNonNullString("date"))
    val isStaleDay = payloadDate != null && payloadDate != LocalDate.now()

    val colors = resolveColors(context)
    val compact = LocalSize.current.width < 180.dp

    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(colors.background)
            .padding(16.dp)
            .clickable(
                onClick = actionStartActivity<MainActivity>(
                    context,
                    launchUri("/kalender"),
                ),
            ),
        verticalAlignment = Alignment.Vertical.Top,
    ) {
        Text(
            text = "Heute",
            style = TextStyle(
                fontSize = 13.sp,
                fontWeight = FontWeight.Bold,
                color = ColorProvider(colors.primary),
            ),
        )
        Spacer(modifier = GlanceModifier.height(8.dp))

        when {
            payload == null -> {
                Text(
                    text = "Noch keine Daten",
                    style = TextStyle(
                        fontSize = 14.sp,
                        color = ColorProvider(colors.onSurfaceVariant),
                    ),
                )
            }
            isStaleDay -> {
                Text(
                    text = "Noch nicht aktualisiert",
                    style = TextStyle(
                        fontSize = 14.sp,
                        color = ColorProvider(colors.onSurfaceVariant),
                    ),
                )
            }
            items == null || items.length() == 0 -> {
                Text(
                    text = "Keine Termine",
                    style = TextStyle(
                        fontSize = 14.sp,
                        color = ColorProvider(colors.onSurfaceVariant),
                    ),
                )
            }
            else -> {
                val max = if (compact) 1 else 4
                val n = minOf(items.length(), max)
                for (i in 0 until n) {
                    val item = items.optJSONObject(i) ?: continue
                    val route = item.optNonNullString("route") ?: "/kalender"
                    val title = item.optNonNullString("title") ?: "Termin"
                    val time = item.optNonNullString("time")

                    Row(
                        verticalAlignment = Alignment.Vertical.CenterVertically,
                        modifier = GlanceModifier
                            .fillMaxWidth()
                            .padding(vertical = 4.dp)
                            .clickable(
                                onClick = actionStartActivity<MainActivity>(
                                    context,
                                    launchUri(route),
                                ),
                            ),
                    ) {
                        Text(
                            text = time ?: "•",
                            style = TextStyle(
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = ColorProvider(colors.secondary),
                            ),
                        )
                        Spacer(modifier = GlanceModifier.width(8.dp))
                        Text(
                            text = title,
                            maxLines = 1,
                            style = TextStyle(
                                fontSize = 14.sp,
                                color = ColorProvider(colors.onSurface),
                            ),
                        )
                    }
                }
            }
        }
    }
}
