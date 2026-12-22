package com.omarzarifa.life_hub

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import java.util.UUID

class CaptureWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", 0)
        val key = prefs.getString("flutter.captureKey", null) ?: UUID.randomUUID().toString()
        prefs.edit().putString("flutter.captureKey", key).apply()
        val open = Intent(context, MainActivity::class.java).apply {
            action = MainActivity.ACTION_WIDGET_CAPTURE
            putExtra(MainActivity.EXTRA_WIDGET_CAPTURE, key)
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
            )
        }
        val click = PendingIntent.getActivity(
            context, 1001, open,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val views = RemoteViews(context.packageName, R.layout.lifehub_capture)
        views.setOnClickPendingIntent(R.id.widget_root, click)
        views.setOnClickPendingIntent(android.R.id.text1, click)
        manager.updateAppWidget(ids, views)
    }
}
