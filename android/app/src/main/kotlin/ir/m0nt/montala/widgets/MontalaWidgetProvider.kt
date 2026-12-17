package ir.m0nt.montala.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import ir.m0nt.montala.MainActivity
import ir.m0nt.montala.R

/**
 * Shared plumbing for the three home-screen widgets.
 *
 * Each widget is one [RemoteViews] render of the snapshot the Flutter app
 * published (see [WidgetData]); nothing here runs Dart, and nothing here may
 * throw into the launcher. Taps open the matching app screen through the
 * `route` intent extra FlutterActivity already understands.
 */
abstract class MontalaWidgetProvider : AppWidgetProvider() {

    protected abstract val layoutId: Int

    /** Fills [views] from the stored snapshot. Bad data must not throw. */
    protected abstract fun bind(context: Context, views: RemoteViews)

    final override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, render(context))
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action != ACTION_REFRESH) return
        val manager = AppWidgetManager.getInstance(context)
        onUpdate(
            context,
            manager,
            manager.getAppWidgetIds(ComponentName(context, javaClass)),
        )
    }

    private fun render(context: Context): RemoteViews {
        val views = RemoteViews(context.packageName, layoutId)
        try {
            bind(context, views)
        } catch (e: Exception) {
            // Whatever bound before the failure stays; the widget lives on.
        }
        return views
    }

    /** Opens the app, optionally on [route] (e.g. "/net-worth"). */
    protected fun openApp(context: Context, route: String?): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            if (route != null) putExtra("route", route)
        }
        return PendingIntent.getActivity(
            context,
            route?.hashCode() ?: 0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /** Re-reads the snapshot: used by the refresh button of «نرخ امروز». */
    protected fun refresh(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            1,
            Intent(context, javaClass).setAction(ACTION_REFRESH),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    companion object {
        private const val ACTION_REFRESH = "ir.m0nt.montala.widgets.REFRESH"
    }
}

/** «نرخ امروز» 4×2: gold 18k, Emami coin, USD + last update + refresh. */
class PriceWidgetProvider : MontalaWidgetProvider() {
    override val layoutId = R.layout.widget_prices

    override fun bind(context: Context, views: RemoteViews) {
        val data = WidgetData.read(context, WidgetData.KEY_PRICES)
        val inToman = data?.optBoolean("inToman", true) ?: true
        val values = data?.optJSONObject("values")
        bindPrice(views, R.id.widget_price_gold18, values?.longOrNull("gold18"), inToman)
        bindPrice(views, R.id.widget_price_sekee, values?.longOrNull("sekee"), inToman)
        bindPrice(views, R.id.widget_price_dollar, values?.longOrNull("dollar"), inToman)

        val updatedAt = data?.optLong("updatedAt", 0L) ?: 0L
        views.setTextViewText(
            R.id.widget_price_updated,
            if (updatedAt > 0) {
                WidgetFormat.clock(updatedAt) + " · " + if (inToman) "تومان" else "ریال"
            } else {
                "داده‌ای نیست"
            },
        )
        views.setOnClickPendingIntent(R.id.widget_price_refresh, refresh(context))
        views.setOnClickPendingIntent(R.id.widget_price_root, openApp(context, null))
    }

    private fun bindPrice(views: RemoteViews, id: Int, rial: Long?, inToman: Boolean) {
        views.setTextViewText(
            id,
            if (rial == null) "—" else WidgetFormat.grouped(if (inToman) rial / 10 else rial),
        )
    }
}

/** «ارزش دارایی من» 4×2: total value + today's P/L; tap opens the details. */
class PortfolioWidgetProvider : MontalaWidgetProvider() {
    override val layoutId = R.layout.widget_portfolio

    override fun bind(context: Context, views: RemoteViews) {
        val data = WidgetData.read(context, WidgetData.KEY_PORTFOLIO)
        val inToman = data?.optBoolean("inToman", true) ?: true
        val total = data?.longOrNull("totalRial")
        val pnl = data?.longOrNull("todayPnlRial")

        if (total == null) {
            views.setTextViewText(R.id.widget_portfolio_total, "داده‌ای نیست")
            views.setTextViewText(
                R.id.widget_portfolio_note,
                "برای ثبت دارایی، برنامه را باز کنید",
            )
            views.setTextColor(R.id.widget_portfolio_note, context.getColor(R.color.widget_ink_muted))
        } else {
            views.setTextViewText(
                R.id.widget_portfolio_total,
                WidgetFormat.compactMoney(total, inToman),
            )
            if (pnl == null) {
                views.setTextViewText(
                    R.id.widget_portfolio_note,
                    "سود/زیان امروز در دسترس نیست",
                )
                views.setTextColor(R.id.widget_portfolio_note, context.getColor(R.color.widget_ink_muted))
            } else {
                views.setTextViewText(R.id.widget_portfolio_note, WidgetFormat.pnlWords(pnl, inToman))
                views.setTextColor(
                    R.id.widget_portfolio_note,
                    context.getColor(if (pnl >= 0) R.color.widget_gain else R.color.widget_loss),
                )
            }
        }
        views.setOnClickPendingIntent(
            R.id.widget_portfolio_root,
            openApp(context, "/net-worth"),
        )
    }
}

/** «محاسبهٔ سریع» 2×2: shortcut to the what-if tool with the last amount. */
class QuickWidgetProvider : MontalaWidgetProvider() {
    override val layoutId = R.layout.widget_quick

    override fun bind(context: Context, views: RemoteViews) {
        val data = WidgetData.read(context, WidgetData.KEY_QUICK)
        val inToman = data?.optBoolean("inToman", true) ?: true
        val amount = data?.longOrNull("amountRial")
        if (amount == null) {
            views.setTextViewText(R.id.widget_quick_amount, "—")
            views.setTextViewText(R.id.widget_quick_hint, "مبلغی ذخیره نشده")
        } else {
            views.setTextViewText(
                R.id.widget_quick_amount,
                WidgetFormat.compactMoney(amount, inToman),
            )
            views.setTextViewText(R.id.widget_quick_hint, "آخرین مبلغ · لمس برای محاسبه")
        }
        views.setOnClickPendingIntent(
            R.id.widget_quick_root,
            openApp(context, "/profit-loss"),
        )
    }
}

/** Redraws every widget after the app publishes a new snapshot. */
fun refreshAllWidgets(context: Context) {
    val manager = AppWidgetManager.getInstance(context)
    val providers = listOf(
        PriceWidgetProvider::class.java,
        PortfolioWidgetProvider::class.java,
        QuickWidgetProvider::class.java,
    )
    for (provider in providers) {
        val ids = manager.getAppWidgetIds(ComponentName(context, provider))
        if (ids.isEmpty()) continue
        context.sendBroadcast(
            Intent(context, provider)
                .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids),
        )
    }
}
