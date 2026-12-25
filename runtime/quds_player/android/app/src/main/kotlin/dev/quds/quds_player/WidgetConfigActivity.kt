package dev.quds.quds_player

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.net.Uri
import android.os.Bundle

/**
 * Configuration Activity launched automatically by Android whenever the user
 * adds a Quds Home Screen Widget or taps "Reconfigure" on an existing widget.
 *
 * Routes directly into Quds Player's Flutter `QudsWidgetConfigPage` where the
 * user chooses which installed `.qapp` package to display and configures its
 * clear visual & update settings with a live preview.
 */
class WidgetConfigActivity : MainActivity() {
    var configuringWidgetId: Int = AppWidgetManager.INVALID_APPWIDGET_ID
        private set

    override fun onCreate(savedInstanceState: Bundle?) {
        configuringWidgetId = intent?.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID

        // Default to RESULT_CANCELED if user backs out before tapping Save.
        setResult(
            Activity.RESULT_CANCELED,
            Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, configuringWidgetId),
        )
        super.onCreate(savedInstanceState)
    }

    override fun getInitialRoute(): String {
        val wid = intent?.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID
        val prePkg = intent?.getStringExtra("preselect_pkg_id")?.trim().orEmpty()
        val mgr = AppWidgetManager.getInstance(this)
        val opts = if (wid != AppWidgetManager.INVALID_APPWIDGET_ID) {
            mgr.getAppWidgetOptions(wid)
        } else {
            null
        }
        val existing = QudsHomeWidgetStore.get(this, wid)
        val (w, h) = QudsHomeWidgetStore.resolveDimensionsDp(
            this,
            opts,
            existing?.widthDp ?: 320f,
            existing?.heightDp ?: 160f,
        )
        return "/widget-config?widgetId=$wid&widthDp=${w.toInt()}&heightDp=${h.toInt()}&pkg=${Uri.encode(prePkg)}"
    }

    fun finishWithWidgetResult(ok: Boolean, widgetId: Int) {
        val effId = if (widgetId > 0) widgetId else configuringWidgetId
        val data = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, effId)
        setResult(if (ok) Activity.RESULT_OK else Activity.RESULT_CANCELED, data)
        finish()
    }
}
