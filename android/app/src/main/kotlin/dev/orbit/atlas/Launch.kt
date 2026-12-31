package dev.orbit.atlas

import android.app.PendingIntent
import android.content.*
import android.os.Build
import android.service.quicksettings.TileService

private fun launch(c:Context, mini:Boolean)=PendingIntent.getActivity(c,if(mini) 51 else 52,
    Intent(c,MainActivity::class.java).setAction(if(mini)Intent.ACTION_ASSIST else Intent.ACTION_MAIN)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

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
