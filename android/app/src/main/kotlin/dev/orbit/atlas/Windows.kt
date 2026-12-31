package dev.orbit.atlas

import android.app.*
import android.content.*
import android.media.*
import android.os.*
import io.flutter.plugin.common.MethodCall

object Windows {
    private fun prefs(c:Context)=c.getSharedPreferences("window50",0)
    fun configure(c:Activity,m:MethodCall):Int{
        val value=if(Build.VERSION.SDK_INT>=27&&m.argument<Boolean>("auto")==true)runCatching{WallpaperManager.getInstance(c).getWallpaperColors(WallpaperManager.FLAG_SYSTEM)?.primaryColor?.toArgb()}.getOrNull()?:0 else 0
        prefs(c).edit().putInt("sound",m.argument<Int>("sound")?:0).putBoolean("soundOn",m.argument<Boolean>("soundOn")==true).putFloat("gain",m.argument<Double>("gain")!!.toFloat()).apply()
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
}
