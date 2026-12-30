package dev.orbit.atlas

import android.app.*
import android.content.*
import android.graphics.*
import android.graphics.Matrix
import android.graphics.pdf.PdfDocument
import android.media.*
import android.net.Uri
import android.os.*
import android.provider.MediaStore
import android.view.*
import com.google.zxing.*
import com.google.zxing.common.HybridBinarizer
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import kotlin.concurrent.thread

class SleepReceiver:BroadcastReceiver(){
    override fun onReceive(c:Context,i:Intent){
        val audio=c.getSystemService(AudioManager::class.java)
        if(audio.isMusicActive)for(action in listOf(KeyEvent.ACTION_DOWN,KeyEvent.ACTION_UP))
            audio.dispatchMediaKeyEvent(KeyEvent(action,KeyEvent.KEYCODE_MEDIA_PAUSE))
    }
}

class FileActions(private val a:Activity){
    private val cr=a.contentResolver
    private val handler=Handler(Looper.getMainLooper())
    private val dim=Runnable{a.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)}
    fun screen(minutes:Int):String{
        require(minutes in 0..180)
        handler.removeCallbacks(dim)
        if(minutes==0){dim.run();return "Вернул обычный режим экрана."}
        a.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        handler.postDelayed(dim,minutes*60000L)
        return "Пока Атлас открыт, экран останется включённым до $minutes мин."
    }
    fun sleep(minutes:Int):String{
        require(minutes in 0..1440)
        val pending=PendingIntent.getBroadcast(a,724,Intent(a,SleepReceiver::class.java),PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val timer=a.getSystemService(AlarmManager::class.java)
        timer.cancel(pending)
        if(minutes==0)return "Таймер сна отменён."
        timer.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP,SystemClock.elapsedRealtime()+minutes*60000L,pending)
        return "Поставлю музыку на паузу примерно через $minutes мин. Android может задержать таймер."
    }
    private var reply:MethodChannel.Result?=null
    private var mode=""
    private var output:File?=null
    private fun finish(text:String){
        output?.delete()
        output=null
        val r=reply
        reply=null
        r?.success(text)
    }
    fun close(){handler.removeCallbacks(dim);finish("Операция прервана.")}
    fun pick(op:String,result:MethodChannel.Result){
        if(reply!=null){result.success("Сначала завершите выбор файла.");return}
        mode=op
        reply=result
        val page=Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
        page.type=when(op){"extract_audio"->"video/*";"apk_info"->"*/*";else->"image/*"}
        if(op=="make_pdf")page.putExtra(Intent.EXTRA_ALLOW_MULTIPLE,true)
        try{a.startActivityForResult(page,841)}catch(_:Exception){finish("Нет приложения для выбора файлов.")}
    }
    fun result(request:Int,code:Int,intent:Intent?){
        if(reply==null)return
        if(code!=Activity.RESULT_OK||intent==null){finish("Выбор отменён.");return}
        val uris=mutableListOf<Uri>()
        intent.clipData?.let{clip->for(i in 0 until clip.itemCount)clip.getItemAt(i).uri?.let{uris.add(it)}}
        if(uris.isEmpty())intent.data?.let{uris.add(it)}
        if(uris.isEmpty()||uris.any{it.scheme!="content"}||uris.size>20){finish("Выберите от 1 до 20 файлов.");return}
        val op=mode
        val uri=uris.first()
        thread(name="atlas-local-file"){
            var tmp:File?=null
            val response=try{
                when{
                    request==842->{
                        val src=requireNotNull(output)
                        requireNotNull(cr.openOutputStream(uri,"wt")).use{out->src.inputStream().use{it.copyTo(out)}}
                        if(op=="make_pdf")"PDF сохранён." else "Аудиодорожка M4A сохранена."
                    }
                    op=="read_qr"->decode(uri)
                    op=="apk_info"->apk(uri)
                    else->{
                        val ext=if(op=="make_pdf")"pdf" else "m4a"
                        val dest=File.createTempFile("atlas-","."+ext,a.cacheDir)
                        tmp=dest
                        if(op=="make_pdf")pdf(uris,dest) else extract(uri,dest)
                        val save=Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                            .setType(if(ext=="pdf")"application/pdf" else "audio/mp4")
                            .putExtra(Intent.EXTRA_TITLE,"Atlas-"+System.currentTimeMillis()+"."+ext)
                        a.runOnUiThread{
                            if(reply==null)dest.delete() else {
                                output=dest
                                try{a.startActivityForResult(save,842)}catch(_:Exception){finish("Не удалось открыть сохранение.")}
                            }
                        }
                        return@thread
                    }
                }
            }catch(_:NotFoundException){"QR-код не найден. Выберите более чёткое изображение."}
            catch(e:Exception){tmp?.delete();when(op){
                "extract_audio"->"Нужен доступный видеофайл с дорожкой AAC размером до 256 МБ."
                "apk_info"->"Не удалось прочитать APK. Выберите отдельный APK до 350 МБ."
                else->"Не удалось прочитать или сохранить файл. Проверьте формат и свободное место."
            }}
            a.runOnUiThread{finish(response)}
        }
    }
    private fun bitmap(uri:Uri):Bitmap{
        val opt=BitmapFactory.Options().apply{inJustDecodeBounds=true}
        requireNotNull(cr.openInputStream(uri)).use{BitmapFactory.decodeStream(it,null,opt)}
        require(opt.outWidth>0&&opt.outHeight>0)
        opt.inJustDecodeBounds=false
        while(maxOf(opt.outWidth,opt.outHeight)/opt.inSampleSize>(if(mode=="make_pdf")1280 else 2200))opt.inSampleSize*=2
        val src=requireNotNull(cr.openInputStream(uri)).use{requireNotNull(BitmapFactory.decodeStream(it,null,opt))}
        val angle=runCatching{cr.openInputStream(uri)?.use{android.media.ExifInterface(it).getAttributeInt("Orientation",1)}}.getOrNull()
        val degrees=when(angle){6->90f;3->180f;8->270f;else->return src}
        return Bitmap.createBitmap(src,0,0,src.width,src.height,Matrix().apply{postRotate(degrees)},true).also{if(it!==src)src.recycle()}
    }
    fun scan(bytes:ByteArray,reply:MethodChannel.Result){
        thread(name="atlas-qr"){
            val result=runCatching{
                val opt=BitmapFactory.Options().apply{inJustDecodeBounds=true}
                BitmapFactory.decodeByteArray(bytes,0,bytes.size,opt)
                require(opt.outWidth>0&&opt.outHeight>0)
                opt.inJustDecodeBounds=false
                while(maxOf(opt.outWidth,opt.outHeight)/opt.inSampleSize>2200)opt.inSampleSize*=2
                decodeImage(requireNotNull(BitmapFactory.decodeByteArray(bytes,0,bytes.size,opt)))
            }.getOrDefault("QR-код не найден. Попробуйте более чёткий снимок.")
            a.runOnUiThread{reply.success(result)}
        }
    }
    private fun decode(uri:Uri):String=decodeImage(bitmap(uri))
    private fun decodeImage(b:Bitmap):String{
        val w=b.width;val h=b.height
        val pixels=IntArray(w*h)
        try{b.getPixels(pixels,0,w,0,0,w,h)}finally{b.recycle()}
        val source=RGBLuminanceSource(w,h,pixels)
        val hints=mapOf(DecodeHintType.TRY_HARDER to true,DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.QR_CODE))
        val reader=MultiFormatReader()
        val value=try{reader.decode(BinaryBitmap(HybridBinarizer(source)),hints)}
            catch(_:NotFoundException){reader.decode(BinaryBitmap(HybridBinarizer(source.invert())),hints)}
        return "Содержимое QR-кода:\n"+value.text.take(4096)
    }
    private fun pdf(uris:List<Uri>,file:File){
        val doc=PdfDocument()
        try{
            for((i,uri) in uris.withIndex()){
                val b=bitmap(uri)
                try{
                    val w=if(b.width>b.height)842 else 595
                    val h=1437-w
                    val page=doc.startPage(PdfDocument.PageInfo.Builder(w,h,i+1).create())
                    val scale=minOf((w-32f)/b.width,(h-32f)/b.height)
                    val x=(w-b.width*scale)/2;val y=(h-b.height*scale)/2
                    page.canvas.drawColor(Color.WHITE)
                    page.canvas.drawBitmap(b,null,RectF(x,y,w-x,h-y),Paint(Paint.FILTER_BITMAP_FLAG))
                    doc.finishPage(page)
                }finally{b.recycle()}
            }
            file.outputStream().use{doc.writeTo(it)}
        }finally{doc.close()}
    }
    private fun extract(uri:Uri,out:File){
        val source=MediaExtractor()
        try{
            source.setDataSource(a,uri,null)
            val index=(0 until source.trackCount).first{source.getTrackFormat(it).getString(MediaFormat.KEY_MIME)=="audio/mp4a-latm"}
            source.selectTrack(index)
            val mux=MediaMuxer(out.absolutePath,MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            try{
                val track=mux.addTrack(source.getTrackFormat(index))
                mux.start()
                val buf=ByteBuffer.allocateDirect(1024*1024)
                val info=MediaCodec.BufferInfo()
                var size=0L
                val first=source.sampleTime
                while(true){
                    buf.clear()
                    val n=source.readSampleData(buf,0)
                    if(n<0)break
                    size+=n
                    require(size<=256L*1024*1024)
                    info.set(0,n,source.sampleTime-first,MediaCodec.BUFFER_FLAG_KEY_FRAME)
                    mux.writeSampleData(track,buf,info)
                    if(!source.advance())break
                }
                require(size>0)
                mux.stop()
            }finally{mux.release()}
        }finally{source.release()}
    }
    private fun apk(uri:Uri):String{
        val tmp=File.createTempFile("atlas-",".apk",a.cacheDir)
        try{
            requireNotNull(cr.openInputStream(uri)).use{input->
                tmp.outputStream().use{out->
                    val block=ByteArray(65536)
                    var size=0L
                    while(true){
                        val n=input.read(block);if(n<0)break
                        size+=n
                        require(size<=350L*1024*1024)
                        out.write(block,0,n)
                    }
                }
            }
            val pm=a.packageManager
            val info=requireNotNull(pm.getPackageArchiveInfo(tmp.path,android.content.pm.PackageManager.GET_PERMISSIONS))
            val permissions=info.requestedPermissions.orEmpty().distinct().sorted()
            return info.packageName+" · "+info.versionName.orEmpty()+"\nЗаявлено разрешений: "+permissions.size+"\n"+
                permissions.take(120).joinToString("\n"){p->
                    val label=runCatching{pm.getPermissionInfo(p,0).loadLabel(pm).toString()}.getOrDefault(p)
                    "• "+label+(if(label==p)"" else " ("+p.substringAfterLast('.')+")")
                }+"\nAPK не устанавливался. Список разрешений не определяет безопасность приложения."
        }finally{tmp.delete()}
    }
}
