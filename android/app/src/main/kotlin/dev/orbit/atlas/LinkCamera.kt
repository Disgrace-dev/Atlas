@file:Suppress("DEPRECATION")
package dev.orbit.atlas

import android.app.Activity
import android.content.Context
import android.graphics.ImageFormat
import android.graphics.SurfaceTexture
import android.hardware.Camera
import android.os.Handler
import android.os.Looper
import android.view.Surface
import android.view.TextureView
import android.view.View
import android.widget.FrameLayout
import com.google.zxing.BinaryBitmap
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.util.concurrent.Executors

class LinkCameraFactory(private val activity:Activity,private val messenger:BinaryMessenger):PlatformViewFactory(StandardMessageCodec.INSTANCE){
 override fun create(context:Context,id:Int,args:Any?)=LinkCamera(activity,context,MethodChannel(messenger,"atlas/qr/$id"))
}

// This view owns its camera. Only a decoded Atlas pairing string leaves the view.
class LinkCamera(private val activity:Activity,context:Context,private val channel:MethodChannel):PlatformView,TextureView.SurfaceTextureListener{
 private val worker=Executors.newSingleThreadExecutor()
 private val main=Handler(Looper.getMainLooper())
 private var camera:Camera?=null
 private val texture=TextureView(context)
 private val frame=FrameLayout(context).apply{addView(texture)}
 private var active=false
 private var disposed=false
 init{
  texture.surfaceTextureListener=this
  channel.setMethodCallHandler{call,result->
   when(call.method){
    "start"->{active=true;open()}
    "stop"->{active=false;close()}
    else->{result.notImplemented();return@setMethodCallHandler}
   }
   result.success(null)
  }
 }
 override fun getView():View=frame
 private fun open(){
  val target=texture.surfaceTexture?:return
  if(disposed||!active||camera!=null||texture.width==0||texture.height==0)return
  try{
   val info=Camera.CameraInfo()
   val id=(0 until Camera.getNumberOfCameras()).first{Camera.getCameraInfo(it,info);info.facing==Camera.CameraInfo.CAMERA_FACING_BACK}
   val device=Camera.open(id)
   camera=device
   val p=device.parameters
   val size=p.supportedPreviewSizes.minByOrNull{kotlin.math.abs(it.width-1280)+kotlin.math.abs(it.height-720)}!!
   p.setPreviewSize(size.width,size.height)
   p.previewFormat=ImageFormat.NV21
   if(p.supportedFocusModes?.contains(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE)==true)p.focusMode=Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE
   device.parameters=p
   val rotation=when(activity.windowManager.defaultDisplay.rotation){Surface.ROTATION_90->90;Surface.ROTATION_180->180;Surface.ROTATION_270->270;else->0}
   val angle=(info.orientation-rotation+360)%360
   device.setDisplayOrientation(angle)
   val aspect=if(angle%180==0)size.width.toFloat()/size.height else size.height.toFloat()/size.width
   val ratio=aspect*texture.height/texture.width
   texture.scaleX=maxOf(1f,ratio);texture.scaleY=maxOf(1f,1f/ratio)
   device.setPreviewTexture(target)
   device.startPreview()
   scan(device,size.width,size.height)
  }catch(_:Exception){fail()}
 }
 private fun fail(){close();active=false;if(!disposed)channel.invokeMethod("error",null)}
 private fun scan(device:Camera,w:Int,h:Int){
  if(device!==camera||disposed)return
  try{
   device.setOneShotPreviewCallback{bytes,source->
    if(source===camera&&!disposed){
     worker.execute{
      val code=runCatching{
       val lum=PlanarYUVLuminanceSource(bytes,w,h,0,0,w,h,false)
       QRCodeReader().decode(BinaryBitmap(HybridBinarizer(lum))).text
      }.getOrNull()
      main.post{
       if(device===camera&&!disposed){
        if(code!=null&&(code.startsWith("atlas-link:1:")||code.startsWith("https://disgrace-dev.github.io/Atlas/pair/#atlas-link:1:"))&&code.length<220){
         active=false;close();channel.invokeMethod("scan",code)
        }else main.postDelayed({scan(device,w,h)},100)
       }
      }
     }
    }
   }
  }catch(_:Exception){fail()}
 }
 private fun close(){
  val c=camera?:return
  camera=null
  runCatching{c.setOneShotPreviewCallback(null);c.stopPreview()}
  c.release()
 }
 override fun onSurfaceTextureAvailable(t:SurfaceTexture,w:Int,h:Int)=open()
 override fun onSurfaceTextureSizeChanged(t:SurfaceTexture,w:Int,h:Int){close();open()}
 override fun onSurfaceTextureDestroyed(t:SurfaceTexture):Boolean{close();return true}
 override fun onSurfaceTextureUpdated(t:SurfaceTexture){}
 override fun dispose(){
  disposed=true;active=false;close();texture.surfaceTextureListener=null
  channel.setMethodCallHandler(null);worker.shutdownNow();main.removeCallbacksAndMessages(null)
 }
}
