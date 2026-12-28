package dev.orbit.jarvis

import android.app.*
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.*
import android.os.*
import java.io.ByteArrayOutputStream

/** A single frame, only after Android's one-time projection permission. */
class ScreenFrame : Service() {
    companion object { var deliver: ((ByteArray?) -> Unit)? = null }
    private var display: VirtualDisplay? = null
    private var reader: ImageReader? = null
    private var projection: MediaProjection? = null
    private val handler=Handler(Looper.getMainLooper())
    private var closed=false
    private val callback=object:MediaProjection.Callback(){
        override fun onStop(){finish(null)}
    }
    private fun finish(bytes:ByteArray?) {
        if(closed)return
        closed=true
        handler.removeCallbacksAndMessages(null)
        display?.release()
        reader?.close()
        projection?.unregisterCallback(callback)
        projection?.stop()
        val done=deliver
        deliver=null
        done?.invoke(bytes)
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }
    override fun onBind(intent:Intent?)=null
    override fun onDestroy(){finish(null);super.onDestroy()}
    @Suppress("DEPRECATION")
    override fun onStartCommand(intent:Intent?,flags:Int,id:Int):Int{
        try{
            val channel="screen_once"
            val builder=if(Build.VERSION.SDK_INT>=26){
                getSystemService(NotificationManager::class.java).createNotificationChannel(
                    NotificationChannel(channel,"Снимок экрана",NotificationManager.IMPORTANCE_LOW))
                Notification.Builder(this,channel)
            }else Notification.Builder(this)
            startForeground(620,builder.setSmallIcon(android.R.drawable.ic_menu_camera)
                .setContentTitle("Атлас · Снимок экрана").setContentText("Получение одного кадра").build())
            val data=requireNotNull(intent?.getParcelableExtra<Intent>("grant"))
            val manager=getSystemService(MediaProjectionManager::class.java)
            val mp=requireNotNull(manager.getMediaProjection(Activity.RESULT_OK,data))
            projection=mp
            mp.registerCallback(callback,handler)
            val m=resources.displayMetrics
            val scale=minOf(1.0,1700.0/maxOf(m.widthPixels,m.heightPixels))
            val w=(m.widthPixels*scale).toInt()
            val h=(m.heightPixels*scale).toInt()
            val images=ImageReader.newInstance(w,h,PixelFormat.RGBA_8888,2)
            reader=images
            handler.postDelayed({finish(null)},6500)
            images.setOnImageAvailableListener({source->
                if(!closed){
                    val result=runCatching {
                        val image=source.acquireLatestImage()?:return@setOnImageAvailableListener
                        image.use {
                            val plane=it.planes[0]
                            val wide=Bitmap.createBitmap(plane.rowStride/plane.pixelStride,h,Bitmap.Config.ARGB_8888)
                            wide.copyPixelsFromBuffer(plane.buffer)
                            val frame=Bitmap.createBitmap(wide,0,0,w,h)
                            val bytes=ByteArrayOutputStream()
                            frame.compress(Bitmap.CompressFormat.JPEG,88,bytes)
                            frame.recycle()
                            if(frame!==wide)wide.recycle()
                            bytes.toByteArray()
                        }
                    }
                    finish(result.getOrNull())
                }
            },handler)
            handler.postDelayed({
                if(!closed)try{
                    display=mp.createVirtualDisplay("AtlasFrame",w,h,m.densityDpi,
                        DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,images.surface,null,handler)
                }catch(_:Exception){finish(null)}
            },400)
        }catch(_:Exception){finish(null)}
        return START_NOT_STICKY
    }
}