package dev.orbit.atlas

import android.app.Activity
import android.content.*
import android.net.Uri
import android.provider.CalendarContract
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.text.SimpleDateFormat
import java.util.*

class AtlasTransfer(private val a:Activity){
 private var reply:MethodChannel.Result?=null
 private var data:ByteArray?=null
 fun choose(call:MethodCall,result:MethodChannel.Result){
   if(reply!=null){result.error("busy","Завершите передачу",null);return}
   val save=call.method=="linkSave"
   val picker=Intent(if(save)Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT).apply{
    type="*/*";addCategory(Intent.CATEGORY_OPENABLE)
    if(save){type="application/octet-stream";putExtra(Intent.EXTRA_TITLE,call.argument<String>("name")?.substringAfterLast('/')?.substringAfterLast('\\')?.take(180))}
   }
   data=call.argument<ByteArray>("data")
   try{a.startActivityForResult(picker,if(save)873 else 872);reply=result}catch(e:Exception){data=null;result.error("picker",e.message,null)}
 }
 fun finish(code:Int,uri:Uri?){
  val r=reply?:return
  val out=data;reply=null;data=null
  if(uri?.scheme!="content"){r.success(null);return}
  Thread{
   try{
    val cr=a.contentResolver
    if(code==873){
     requireNotNull(cr.openOutputStream(uri,"wt")).use{it.write(requireNotNull(out))}
     a.runOnUiThread{r.success(true)}
    }else{
     val name=cr.query(uri,arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)?.use{if(it.moveToFirst())it.getString(0) else null}?:"Atlas.bin"
     val buffer=java.io.ByteArrayOutputStream()
     requireNotNull(cr.openInputStream(uri)).use{input->
      val chunk=ByteArray(65536)
      while(true){val n=input.read(chunk);if(n<0)break;require(buffer.size()+n<=12000000);buffer.write(chunk,0,n)}
     }
     val value=mapOf("name" to name,"data" to buffer.toByteArray())
     a.runOnUiThread{r.success(value)}
    }
   }catch(e:Exception){a.runOnUiThread{r.error("file","Проверьте доступ и размер файла до 12 МБ",null)}}
  }.start()
 }
 fun week():String{
   val now=System.currentTimeMillis()
   val uri=CalendarContract.Instances.CONTENT_URI.buildUpon()
   ContentUris.appendId(uri,now);ContentUris.appendId(uri,Calendar.getInstance().apply{add(Calendar.DATE,7)}.timeInMillis)
   val format=SimpleDateFormat("EEE, d MMM · HH:mm",Locale.getDefault())
   val allDay=SimpleDateFormat("EEE, d MMM · весь день".replace("весь день","'весь день'"),Locale.getDefault()).apply{timeZone=TimeZone.getTimeZone("UTC")}
   val lines=mutableListOf<String>()
   a.contentResolver.query(uri.build(),arrayOf("title","begin","allDay"),"visible=1 AND end>?",arrayOf(now.toString()),"begin ASC")?.use{
    while(it.moveToNext()&&lines.size<50){
     val f=if(it.getInt(2)==1)allDay else format
     lines.add(f.format(Date(it.getLong(1)))+"\n"+it.getString(0).orEmpty().take(140))
    }
   }
   return lines.joinToString("\n\n").ifBlank{"На ближайшие семь дней событий нет."}
 }
}
