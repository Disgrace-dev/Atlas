package dev.orbit.atlas

import android.app.*
import android.appwidget.*
import android.content.*
import android.graphics.*
import android.media.*
import android.os.*
import android.view.*
import android.widget.*
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import org.json.JSONObject

class QuickWidget:AppWidgetProvider(){
    override fun onUpdate(c:Context,m:AppWidgetManager,ids:IntArray){Windows.refresh(c)}
}
class BriefWidget:AppWidgetProvider(){
    override fun onUpdate(c:Context,m:AppWidgetManager,ids:IntArray){Windows.refresh(c)}
}
object Windows {
    private fun prefs(c:Context)=c.getSharedPreferences("window50",0)
    @Synchronized private fun token(c:Context):String{
        val p=prefs(c)
        return p.getString("id",null)?:java.util.UUID.randomUUID().toString().also{p.edit().putString("id",it).apply()}
    }
    fun readShortcut(c:Context,i:Intent):Int=if(i.getStringExtra("widgetKey")==token(c))i.getIntExtra("shortcut",-1) else -1
    private fun intent(c:Context,i:Int)=Intent(c,MainActivity::class.java).setAction(if(i<0)Intent.ACTION_ASSIST else Intent.ACTION_MAIN).putExtra("widgetKey",token(c)).putExtra("shortcut",i).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
    fun configure(c:Activity,m:MethodCall):Int{
        val value=if(Build.VERSION.SDK_INT>=27&&m.argument<Boolean>("auto")==true)runCatching{WallpaperManager.getInstance(c).getWallpaperColors(WallpaperManager.FLAG_SYSTEM)?.primaryColor?.toArgb()}.getOrNull()?:0 else 0
        val blur=m.argument<Int>("blur")?:0
        if(Build.VERSION.SDK_INT>=31){
            if(blur>0)c.window.addFlags(WindowManager.LayoutParams.FLAG_BLUR_BEHIND) else c.window.clearFlags(WindowManager.LayoutParams.FLAG_BLUR_BEHIND)
            c.window.attributes=c.window.attributes.apply{blurBehindRadius=blur}
        }
        prefs(c).edit().putFloat("widget",m.argument<Double>("widget")!!.toFloat()).putInt("sound",m.argument<Int>("sound")?:0).putBoolean("soundOn",m.argument<Boolean>("soundOn")==true).putFloat("gain",m.argument<Double>("gain")!!.toFloat()).putString("shortcuts",m.argument<List<Int>>("shortcuts")!!.joinToString(",")).apply()
        refresh(c.applicationContext)
        return value
    }
    fun job(c:Context){
        val prefs=prefs(c)
        if(!prefs.getBoolean("soundOn",false)||c.getSystemService(AudioManager::class.java).ringerMode!=AudioManager.RINGER_MODE_NORMAL)return
        runCatching{
            val path="flutter_assets/assets/tones/"+prefs.getInt("sound",0)+"-job.wav"
            val file=java.io.File(c.cacheDir,"atlas-job.wav")
            c.assets.open(path).use{input->file.outputStream().use{input.copyTo(it)}}
            Handler(Looper.getMainLooper()).post{
                runCatching{MediaPlayer().apply{
                    setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build())
                    setDataSource(file.path)
                    val vol=prefs.getFloat("gain",.55f)
                    setVolume(vol,vol)
                    setOnCompletionListener{it.release()}
                    setOnErrorListener{p,_,_->p.release();true}
                    setOnPreparedListener{it.start()}
                    prepareAsync()
                }}
            }
        }
    }
    fun refresh(c:Context){Desk.queue.execute{runCatching{update(c,Desk.load(c))}}}
    fun update(c:Context,s:JSONObject){runCatching{
        val wm=AppWidgetManager.getInstance(c)
        val p=prefs(c)
        val color=Color.argb((p.getFloat("widget",.84f)*255).toInt(),16,30,46)
        val list=p.getString("shortcuts","0,1,2,3")!!.split(",").map{it.toInt()}
        val labels=listOf("Голос","Планы","Память","Камера","Галерея","Файл","Агент")
        for((type,layout)in listOf(QuickWidget::class.java to R.layout.quick50,BriefWidget::class.java to R.layout.brief50)){
            val ids=wm.getAppWidgetIds(ComponentName(c,type))
            if(ids.isEmpty())continue
            val v=RemoteViews(c.packageName,layout)
            v.setInt(R.id.widget50,"setBackgroundColor",color)
            if(layout==R.layout.quick50){
                listOf(R.id.cmd0,R.id.cmd1,R.id.cmd2,R.id.cmd3).forEachIndexed{i,id->
                    val n=list[i]
                    v.setTextViewText(id,labels[n])
                    v.setOnClickPendingIntent(id,PendingIntent.getActivity(c,501+n,intent(c,n),PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
                }
            }else{
                v.setTextViewText(R.id.weather50,if(System.currentTimeMillis()-p.getLong("forecastTime",0)<21600000)p.getString("forecast","Атлас") else "Спросите Атлас о прогнозе")
                v.setTextViewText(R.id.tasks50,Desk.items(s).filter{it.optString("kind")=="Задача"&&!it.optBoolean("done")}.take(3).joinToString("\n"){"• "+it.optString("text").take(52)}.ifEmpty{"Все задачи выполнены"})
                v.setOnClickPendingIntent(R.id.widget50,PendingIntent.getActivity(c,502,intent(c,1),PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            }
            wm.updateAppWidget(ids,v)
        }
    }}
}
