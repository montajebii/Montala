package ir.m0nt.montala.widgets

import android.content.Context
import org.json.JSONObject

/**
 * The widget-side half of the Dart bridge in
 * `lib/core/widgets/android_widgets.dart`.
 *
 * The Flutter app serialises one small JSON snapshot per widget and sends it
 * over a method channel; this object stores it in a SharedPreferences file of
 * its own (never the Flutter plugin's) and the AppWidgetProviders only read
 * and render it.
 */
object WidgetData {
    const val CHANNEL = "ir.m0nt.montala/widgets"

    const val KEY_PRICES = "prices"
    const val KEY_PORTFOLIO = "portfolio"
    const val KEY_QUICK = "quick"

    private const val PREFS = "montala_widgets"

    fun write(context: Context, key: String, payload: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString(key, payload).apply()
    }

    /** Raw payload for [key]; the app reads the quick-calc amount back from it. */
    fun readRaw(context: Context, key: String): String? =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(key, null)

    /**
     * Snapshot for [key], or null when the app has never published one or the
     * stored JSON is corrupt (the widget then renders its empty state instead
     * of crashing).
     */
    fun read(context: Context, key: String): JSONObject? = try {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(key, null)?.let(::JSONObject)
    } catch (e: Exception) {
        null
    }
}

/** Long value of [key], or null when absent or JSON null. */
fun JSONObject.longOrNull(key: String): Long? =
    if (!has(key) || isNull(key)) null else optLong(key, 0L)

/** Persian-digit number formatting for the widgets (Vazirmatn is not usable
 * inside RemoteViews, and the system font renders Persian digits fine). */
object WidgetFormat {
    private const val PERSIAN_DIGITS = "۰۱۲۳۴۵۶۷۸۹"

    fun faDigits(text: String): String = buildString {
        for (ch in text) {
            append(if (ch in '0'..'9') PERSIAN_DIGITS[ch - '0'] else ch)
        }
    }

    /** ۱۲۳۴۵۶۷ → "۱٬۲۳۴٬۵۶۷" (with a minus sign when negative). */
    fun grouped(value: Long): String {
        val negative = value < 0
        val digits = Math.abs(value).toString()
        val out = StringBuilder()
        for ((i, ch) in digits.withIndex()) {
            out.append(ch)
            val remaining = digits.length - i - 1
            if (remaining > 0 && remaining % 3 == 0) out.append('٬')
        }
        return (if (negative) "−" else "") + faDigits(out.toString())
    }

    /** Rial amount → grouped number in the user's unit plus its label. */
    fun money(rial: Long, inToman: Boolean): String =
        grouped(if (inToman) rial / 10 else rial) + unit(inToman)

    /** Rial amount → compact («۱۲٫۵ میلیارد تومان») for the small widgets. */
    fun compactMoney(rial: Long, inToman: Boolean): String {
        val value = (if (inToman) rial / 10.0 else rial.toDouble())
        val abs = Math.abs(value)
        val unit = unit(inToman).trim()
        return when {
            abs >= 1e9 -> faDigits(trimmed(value / 1e9)) + " میلیارد " + unit
            abs >= 1e6 -> faDigits(trimmed(value / 1e6)) + " میلیون " + unit
            else -> grouped(value.toLong()) + " " + unit
        }
    }

    /** Signed Rial amount as words, so RTL never reorders a leading sign. */
    fun pnlWords(rial: Long, inToman: Boolean): String = when {
        rial > 0 -> "سود امروز: " + money(rial, inToman)
        rial < 0 -> "زیان امروز: " + money(-rial, inToman)
        else -> "امروز بدون تغییر"
    }

    /** Epoch millis → «۱۴:۳۲» in the device's time zone. */
    fun clock(millis: Long): String {
        val cal = java.util.Calendar.getInstance().apply { timeInMillis = millis }
        val h = cal.get(java.util.Calendar.HOUR_OF_DAY)
        val m = cal.get(java.util.Calendar.MINUTE)
        return faDigits(String.format(java.util.Locale.US, "%02d:%02d", h, m))
    }

    private fun unit(inToman: Boolean) = if (inToman) " تومان" else " ریال"

    private fun trimmed(v: Double): String =
        if (v == v.toLong().toDouble()) {
            v.toLong().toString()
        } else {
            String.format(java.util.Locale.US, "%.1f", v).replace('.', '٫')
        }
}
