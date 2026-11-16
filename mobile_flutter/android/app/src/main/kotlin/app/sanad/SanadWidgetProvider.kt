package app.sanad

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/*
  أداة الشاشة الرئيسية: التاريخ الهجري والصلاة القادمة (lib/features/widget/home_widget_sync.dart).
  التطبيق يكتب بيانات ثلاثة أيام، وهنا نختار اليوم والصلاة القادمة بحسب الساعة.
  النص محايد دائماً، ولمسها يفتح التطبيق بالأيقونة المفعّلة (العادية أو «ملاحظاتي»).
*/
class SanadWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        val now = System.currentTimeMillis()
        val day = (0 until 3).firstOrNull { widgetData.getString("d${it}_date", null) == today }

        val hijri = day?.let { widgetData.getString("d${it}_hijri", null) }
        var next: Pair<String, String>? = null
        if (day != null) {
            for (d in day until 3) {
                val found = parse(widgetData.getString("d${d}_prayers", null)).firstOrNull { it.third > now }
                if (found != null) {
                    next = found.first to found.second
                    break
                }
            }
        }
        val empty = widgetData.getString("empty", null).orEmpty()

        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.sanad_widget)
            if (hijri != null) {
                views.setTextViewText(R.id.widget_hijri, hijri)
                views.setViewVisibility(R.id.widget_hijri, View.VISIBLE)
            } else {
                views.setViewVisibility(R.id.widget_hijri, View.GONE)
            }
            when {
                next != null -> views.setTextViewText(R.id.widget_prayer, "${next.first} · ${next.second}")
                empty.isNotEmpty() -> views.setTextViewText(R.id.widget_prayer, empty)
                else -> views.setTextViewText(R.id.widget_prayer, "افتح التطبيق لتحديث المواقيت")
            }
            launchIntent(context)?.let { views.setOnClickPendingIntent(R.id.widget_root, it) }
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    /** «اسم|وقت|epochMs» مفصولة بـ «;». */
    private fun parse(raw: String?): List<Triple<String, String, Long>> =
        raw.orEmpty().split(';').mapNotNull { item ->
            val parts = item.split('|')
            val at = parts.getOrNull(2)?.toLongOrNull() ?: return@mapNotNull null
            Triple(parts[0], parts[1], at)
        }

    private fun launchIntent(context: Context): PendingIntent? {
        val intent = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return null
        return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }
}
