package com.zenit.app.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.net.Uri
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import com.zenit.app.MainActivity
import com.zenit.app.R
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class ZenitFocusWidgetProvider : HomeWidgetProvider() {
    companion object {
        private const val TITLE_KEY = "focus_widget_title"
        private const val TIME_KEY = "focus_widget_time"
        private const val TASK_KEY = "focus_widget_task"
        private const val STATUS_KEY = "focus_widget_status"
        private const val BODY_KEY = "focus_widget_body"
        private const val ROUTE_KEY = "focus_widget_route"
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val title = widgetData.getString(TITLE_KEY, "ZENiT Focus") ?: "ZENiT Focus"
        val time = widgetData.getString(TIME_KEY, "25:00") ?: "25:00"
        val task = widgetData.getString(TASK_KEY, "Tap to start focus sprint") ?: "Tap to start focus sprint"
        val status = widgetData.getString(STATUS_KEY, "Ready") ?: "Ready"
        val body = widgetData.getString(BODY_KEY, "") ?: ""
        val route = widgetData.getString(ROUTE_KEY, "/focus") ?: "/focus"

        val uri = Uri.parse("zenit://app$route")
        val pendingIntent = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, uri)

        for (widgetId in appWidgetIds) {
            val compact = buildViews(context, title, time, task, status, body, pendingIntent, false)
            val views = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val expanded = buildViews(context, title, time, task, status, body, pendingIntent, true)
                val tallCompact = buildViews(context, title, time, task, status, body, pendingIntent, false).apply {
                    setInt(R.id.zenit_focus_widget_task, "setMaxLines", 3)
                }
                val tallExpanded = buildViews(context, title, time, task, status, body, pendingIntent, true).apply {
                    setInt(R.id.zenit_focus_widget_task, "setMaxLines", 5)
                }

                RemoteViews(
                    mapOf(
                        SizeF(180f, 110f) to compact,
                        SizeF(180f, 168f) to tallCompact,
                        SizeF(250f, 184f) to expanded,
                        SizeF(250f, 288f) to tallExpanded,
                    ),
                )
            } else {
                compact
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun buildViews(
        context: Context,
        title: String,
        time: String,
        task: String,
        status: String,
        body: String,
        pendingIntent: android.app.PendingIntent,
        expanded: Boolean,
    ): RemoteViews {
            val views = RemoteViews(
                context.packageName,
                if (expanded) R.layout.zenit_focus_widget else R.layout.zenit_focus_widget_compact,
            )
            views.setTextViewText(R.id.zenit_focus_widget_title, title)
            views.setTextViewText(R.id.zenit_focus_widget_status, status)

            if (body.isNotEmpty()) {
                views.setViewVisibility(R.id.zenit_focus_widget_content_container, View.GONE)
                views.setViewVisibility(R.id.zenit_focus_widget_locked_container, View.VISIBLE)
                views.setTextViewText(R.id.zenit_focus_widget_body, body)
                views.setTextViewText(R.id.zenit_focus_widget_action, "View Pro")
            } else {
                views.setViewVisibility(R.id.zenit_focus_widget_locked_container, View.GONE)
                views.setViewVisibility(R.id.zenit_focus_widget_content_container, View.VISIBLE)
                views.setTextViewText(R.id.zenit_focus_widget_time, time)
                views.setTextViewText(R.id.zenit_focus_widget_task, task)
                views.setTextViewText(R.id.zenit_focus_widget_action, "Open focus")
            }

            views.setOnClickPendingIntent(R.id.zenit_focus_widget_root, pendingIntent)
            return views
    }
}
