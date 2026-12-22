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

class ZenitTasksWidgetProvider : HomeWidgetProvider() {
    companion object {
        private const val TITLE_KEY = "tasks_widget_title"
        private const val COUNT_KEY = "tasks_widget_count"
        private const val TASK1_KEY = "tasks_widget_item_1"
        private const val TASK2_KEY = "tasks_widget_item_2"
        private const val TASK3_KEY = "tasks_widget_item_3"
        private const val BODY_KEY = "tasks_widget_body"
        private const val ROUTE_KEY = "tasks_widget_route"
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val route = widgetData.getString(ROUTE_KEY, "/tasks") ?: "/tasks"

        val uri = Uri.parse("zenit://app$route")
        val pendingIntent = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, uri)

        for (widgetId in appWidgetIds) {
            val compact = buildViews(context, widgetData, pendingIntent, expanded = false)
            val views = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val expanded = buildViews(context, widgetData, pendingIntent, expanded = true)
                val tallCompact = buildViews(context, widgetData, pendingIntent, expanded = false).apply {
                    setInt(R.id.zenit_task_text_1, "setMaxLines", 2)
                    setInt(R.id.zenit_task_text_2, "setMaxLines", 2)
                }
                val tallExpanded = buildViews(context, widgetData, pendingIntent, expanded = true).apply {
                    setInt(R.id.zenit_task_text_1, "setMaxLines", 3)
                    setInt(R.id.zenit_task_text_2, "setMaxLines", 3)
                    setInt(R.id.zenit_task_text_3, "setMaxLines", 3)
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
        widgetData: SharedPreferences,
        pendingIntent: android.app.PendingIntent,
        expanded: Boolean,
    ): RemoteViews {
        val title = widgetData.getString(TITLE_KEY, "Today") ?: "Today"
        val count = widgetData.getString(COUNT_KEY, "0 left") ?: "0 left"
        val task1 = widgetData.getString(TASK1_KEY, "") ?: ""
        val task2 = widgetData.getString(TASK2_KEY, "") ?: ""
        val task3 = widgetData.getString(TASK3_KEY, "") ?: ""
        val body = widgetData.getString(BODY_KEY, "") ?: ""
        val views = RemoteViews(
            context.packageName,
            if (expanded) R.layout.zenit_tasks_widget else R.layout.zenit_tasks_widget_compact,
        )
        views.setTextViewText(R.id.zenit_tasks_widget_title, title)
        views.setTextViewText(R.id.zenit_tasks_widget_count, count)

            if (body.isNotEmpty()) {
                views.setViewVisibility(R.id.zenit_tasks_widget_items_container, View.GONE)
                views.setViewVisibility(R.id.zenit_tasks_widget_locked_container, View.VISIBLE)
                views.setTextViewText(R.id.zenit_tasks_widget_body, body)
                views.setTextViewText(R.id.zenit_tasks_widget_action, "View Pro")
            } else {
                views.setViewVisibility(R.id.zenit_tasks_widget_locked_container, View.GONE)
                views.setViewVisibility(R.id.zenit_tasks_widget_items_container, View.VISIBLE)
                views.setTextViewText(R.id.zenit_tasks_widget_action, "Open tasks")

                var hasAnyTask = false

                if (task1.isNotEmpty()) {
                    views.setViewVisibility(R.id.zenit_task_row_1, View.VISIBLE)
                    views.setTextViewText(R.id.zenit_task_text_1, task1)
                    hasAnyTask = true
                } else {
                    views.setViewVisibility(R.id.zenit_task_row_1, View.GONE)
                }

                if (task2.isNotEmpty()) {
                    views.setViewVisibility(R.id.zenit_task_row_2, View.VISIBLE)
                    views.setTextViewText(R.id.zenit_task_text_2, task2)
                    hasAnyTask = true
                } else {
                    views.setViewVisibility(R.id.zenit_task_row_2, View.GONE)
                }

                if (task3.isNotEmpty()) {
                    views.setViewVisibility(
                        R.id.zenit_task_row_3,
                        if (expanded) View.VISIBLE else View.GONE,
                    )
                    if (expanded) {
                        views.setTextViewText(R.id.zenit_task_text_3, task3)
                    }
                } else {
                    views.setViewVisibility(R.id.zenit_task_row_3, View.GONE)
                }

                if (!hasAnyTask) {
                    views.setViewVisibility(R.id.zenit_tasks_empty_text, View.VISIBLE)
                } else {
                    views.setViewVisibility(R.id.zenit_tasks_empty_text, View.GONE)
                }
            }

        views.setOnClickPendingIntent(R.id.zenit_tasks_widget_root, pendingIntent)
        return views
    }
}
