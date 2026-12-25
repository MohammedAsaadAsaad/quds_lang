package dev.quds.quds_player

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Bundle

/**
 * Universal Android Home Screen Widget provider for all Quds `.qapp` packages.
 *
 * - Displays cached Flutter-rendered PNGs immediately on update/reboot.
 * - Detects resizes via [onAppWidgetOptionsChanged] and triggers an offscreen
 *   Flutter re-render at the exact new cell dimensions (`widthDp × heightDp`).
 * - Dispatches interactive button/seek taps ([ACTION_WIDGET_ACTION]) directly
 *   to the `.qapp`'s `onHomeWidgetAction(...)` in background WITHOUT opening
 *   the app or flashing any Activity!
 */
class QudsHomeWidgetProvider : AppWidgetProvider() {
    companion object {
        const val ACTION_REFRESH_WIDGET = "dev.quds.quds_player.ACTION_REFRESH_HOME_WIDGET"
        const val ACTION_OPEN_WIDGET_APP = "dev.quds.quds_player.ACTION_OPEN_HOME_WIDGET_APP"
        const val ACTION_WIDGET_ACTION = "dev.quds.quds_player.ACTION_HOME_WIDGET_ACTION"
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        if (appWidgetIds.isEmpty()) return
        for (id in appWidgetIds) {
            val rec = QudsHomeWidgetStore.get(context, id)
            if (rec != null) {
                val opts = appWidgetManager.getAppWidgetOptions(id)
                val (w, h) = QudsHomeWidgetStore.resolveDimensionsDp(context, opts, rec.widthDp, rec.heightDp)
                if (kotlin.math.abs(w - rec.widthDp) > 2f || kotlin.math.abs(h - rec.heightDp) > 2f) {
                    QudsHomeWidgetStore.save(context, rec.copy(widthDp = w, heightDp = h))
                }
            }
            QudsHomeWidgetStore.applyToAppWidgetManager(context, id)
        }
        val pr = goAsync()
        QudsWidgetRenderManager.enqueueRender(context, appWidgetIds, pr)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        val rec = QudsHomeWidgetStore.get(context, appWidgetId)
        if (rec != null) {
            val (w, h) = QudsHomeWidgetStore.resolveDimensionsDp(context, newOptions, rec.widthDp, rec.heightDp)
            QudsHomeWidgetStore.save(context, rec.copy(widthDp = w, heightDp = h))
            val pr = goAsync()
            QudsWidgetRenderManager.enqueueRender(context, intArrayOf(appWidgetId), pr)
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        for (id in appWidgetIds) {
            QudsWidgetUpdateScheduler.cancel(context, id)
            QudsHomeWidgetStore.delete(context, id)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        when (action) {
            ACTION_WIDGET_ACTION -> {
                val widgetId = intent.getIntExtra(
                    AppWidgetManager.EXTRA_APPWIDGET_ID,
                    AppWidgetManager.INVALID_APPWIDGET_ID,
                )
                val widgetAction = intent.getStringExtra("widgetAction")?.trim().orEmpty()
                val payloadJson = intent.getStringExtra("widgetPayloadJson")?.trim().orEmpty()
                if (widgetId != AppWidgetManager.INVALID_APPWIDGET_ID && widgetAction.isNotEmpty()) {
                    val pr = goAsync()
                    QudsWidgetRenderManager.enqueueAction(
                        context = context,
                        widgetId = widgetId,
                        action = widgetAction,
                        payloadJson = payloadJson.ifEmpty { "{}" },
                        pendingResult = pr,
                    )
                }
                return
            }

            ACTION_REFRESH_WIDGET -> {
                val widgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
                val pr = goAsync()
                if (widgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                    QudsWidgetRenderManager.enqueueRender(context, intArrayOf(widgetId), pr)
                } else {
                    QudsWidgetRenderManager.enqueueRenderAll(context, pr)
                }
                return
            }

            ACTION_OPEN_WIDGET_APP -> {
                val pkgId = intent.getStringExtra("packageId")?.trim().orEmpty()
                val qappPath = intent.getStringExtra("qappPath")?.trim().orEmpty()
                val pkgName = intent.getStringExtra("packageName")?.trim().orEmpty()
                val launch = if (pkgId.isNotEmpty() || qappPath.isNotEmpty()) {
                    Intent(context, StandaloneHostActivity::class.java).apply {
                        putExtra("standalone_pkg_id", pkgId)
                        putExtra("standalone_qapp_path", qappPath)
                        putExtra("standalone_label", pkgName)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                    }
                } else {
                    Intent(context, MainActivity::class.java).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    }
                }
                try {
                    context.startActivity(launch)
                } catch (_: Throwable) {}
                return
            }

            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_DATE_CHANGED -> {
                val pr = goAsync()
                QudsWidgetRenderManager.enqueueRenderAll(context, pr)
                return
            }
        }
        super.onReceive(context, intent)
    }
}
