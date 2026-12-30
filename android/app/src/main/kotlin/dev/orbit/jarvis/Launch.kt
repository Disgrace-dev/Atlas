package dev.orbit.jarvis

import android.app.PendingIntent
import android.appwidget.*
import android.content.*
import android.os.Build
import android.service.quicksettings.TileService
import android.widget.RemoteViews

private fun launch(c:Context, mini:Boolean)=PendingIntent.getActivity(c,if(mini) 51 else 52,
    Intent(c,MainActivity::class.java).setAction(if(mini)Intent.ACTION_ASSIST else Intent.ACTION_MAIN)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

class AtlasWidget:AppWidgetProvider(){
    override fun onUpdate(c:Context,manager:AppWidgetManager,ids:IntArray){
        for(id in ids)manager.updateAppWidget(id,RemoteViews(c.packageName,R.layout.atlas_widget).apply{
            setOnClickPendingIntent(R.id.openAtlas,launch(c,false))
            setOnClickPendingIntent(R.id.askAtlas,launch(c,true))
        })
    }
}
class AtlasTile:TileService(){
    @Suppress("DEPRECATION")
    override fun onClick(){
        super.onClick()
        unlockAndRun{
            if(Build.VERSION.SDK_INT>=34)startActivityAndCollapse(launch(this,true))
            else startActivityAndCollapse(Intent(this,MainActivity::class.java).setAction(Intent.ACTION_ASSIST).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }
}
class OrbWidget:AppWidgetProvider(){
    override fun onUpdate(c:Context,manager:AppWidgetManager,ids:IntArray){
        for(id in ids)manager.updateAppWidget(id,RemoteViews(c.packageName,R.layout.atlas_orb).apply{
            setOnClickPendingIntent(R.id.askAtlas,launch(c,true))
        })
    }
}
