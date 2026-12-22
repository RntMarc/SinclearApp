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
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import de.sinclear.beyond.MainActivity
import es.antonborri.home_widget.HomeWidgetGlanceWidgetReceiver
import es.antonborri.home_widget.actionStartActivity
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/// Nächste-Reise-Widget: Titel, Zeitraum und Countdown der nächsten
/// (laufenden oder bevorstehenden) Reise.
class TripWidget : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent { TripContent(context) }
    }
}

class TripWidgetReceiver : HomeWidgetGlanceWidgetReceiver<TripWidget>() {
    override val glanceAppWidget = TripWidget()
}

@Composable
private fun TripContent(context: Context) {
    val payload = readJsonPayload(context, KEY_TRIP)

    val colors = resolveColors(context)
    val compact = LocalSize.current.width < 180.dp

    val rawRoute = payload?.optNonNullString("route")
    val title = payload?.optNonNullString("title")
    val dateLabel = payload?.optNonNullString("dateLabel")
    val startDay = parseIsoLocalDate(payload?.optNonNullString("startDay"))
    val endDay = parseIsoLocalDate(payload?.optNonNullString("endDay"))
    val today = LocalDate.now()

    val isPast = (endDay ?: startDay)?.isBefore(today) == true
    val daysUntil: Int? = when {
        isPast -> null
        startDay != null -> ChronoUnit.DAYS.between(today, startDay).toInt()
        else -> payload?.optNullableInt("daysUntil")
    }
    val hasTrip = title != null && !isPast
    val targetRoute = if (hasTrip) rawRoute ?: "/reisen" else "/reisen"

    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(colors.background)
            .padding(16.dp)
            .clickable(
                onClick = actionStartActivity<MainActivity>(
                    context,
                    launchUri(targetRoute),
                ),
            ),
        verticalAlignment = Alignment.Vertical.Top,
    ) {
        Text(
            text = "Nächste Reise",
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
            title == null || isPast -> {
                Text(
                    text = "Keine Reise geplant",
                    style = TextStyle(
                        fontSize = 14.sp,
                        color = ColorProvider(colors.onSurfaceVariant),
                    ),
                )
            }
            else -> {
                Text(
                    text = title,
                    maxLines = 2,
                    style = TextStyle(
                        fontSize = if (compact) 16.sp else 18.sp,
                        fontWeight = FontWeight.Bold,
                        color = ColorProvider(colors.onSurface),
                    ),
                )
                if (dateLabel != null) {
                    Spacer(modifier = GlanceModifier.height(4.dp))
                    Text(
                        text = dateLabel,
                        maxLines = 1,
                        style = TextStyle(
                            fontSize = 13.sp,
                            color = ColorProvider(colors.onSurfaceVariant),
                        ),
                    )
                }
                if (daysUntil != null) {
                    Spacer(modifier = GlanceModifier.height(4.dp))
                    Text(
                        text = when {
                            daysUntil > 1 -> "in $daysUntil Tagen"
                            daysUntil == 1 -> "Morgen"
                            daysUntil == 0 -> "Heute"
                            else -> "läuft"
                        },
                        style = TextStyle(
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Bold,
                            color = ColorProvider(colors.secondary),
                        ),
                    )
                }
            }
        }
    }
}
