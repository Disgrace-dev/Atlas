package dev.orbit.atlas

import android.content.Intent
import android.media.AudioManager
import android.provider.CalendarContract
import kotlin.math.roundToInt
import android.speech.SpeechRecognizer
import android.speech.RecognitionListener
import android.os.Bundle
import android.app.role.RoleManager
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import android.net.Uri
import android.os.BatteryManager
import android.provider.AlarmClock
import android.provider.Settings
import android.speech.RecognizerIntent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val transfer by lazy { AtlasTransfer(this) }
    private fun entry():String?{
        val value=when(intent.action){
            Intent.ACTION_VIEW -> intent.data?.takeIf{it.scheme=="atlas-link" && it.host=="pair" && it.path=="/connect"}?.getQueryParameter("code")?.takeIf{it.length<180 && it.startsWith("atlas-link:1:")}
            Intent.ACTION_PROCESS_TEXT->"text:"+intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)?.toString().orEmpty().take(5000)
            "dev.orbit.atlas.PLANS"->"plans"
            "dev.orbit.atlas.COMPUTER"->"computer"
            "dev.orbit.atlas.AGENT"->"agent"
            else->return null
        }
        intent.action=Intent.ACTION_MAIN
        intent.removeExtra(Intent.EXTRA_PROCESS_TEXT)
        return value
    }
    private var inboxVoice:android.speech.tts.TextToSpeech?=null
    private fun inbox(reply:MethodChannel.Result){
        if(inboxVoice!=null){reply.success("Дождитесь окончания чтения.");return}
        val text=Messages.summary(this)
        if(text.isBlank()){reply.success("Нет доступных сообщений.");return}
        inboxVoice=android.speech.tts.TextToSpeech(this){status->
            val voice=inboxVoice
            if(voice==null||status!=0){inboxVoice?.shutdown();inboxVoice=null;reply.success("Синтез речи Android недоступен.")}
            else{
                val ru=voice.voices?.firstOrNull{!it.isNetworkConnectionRequired&&it.locale.language=="ru"}
                if(ru==null){voice.shutdown();inboxVoice=null;reply.success("Установите русский голос офлайн в настройках синтеза речи Android.")}
                else{
                    voice.voice=ru
                    voice.setOnUtteranceProgressListener(object:android.speech.tts.UtteranceProgressListener(){
                        override fun onStart(id:String?){}
                        override fun onDone(id:String?){runOnUiThread{voice.shutdown();inboxVoice=null}}
                        override fun onError(id:String?){onDone(id)}
                    })
                    if(voice.speak(text.take(3200),0,null,"inbox")==0)reply.success("Читаю сводку уведомлений.") else {voice.shutdown();inboxVoice=null;reply.success("Не удалось запустить чтение.")}
                }
            }
        }
    }
    private val fileActions by lazy { FileActions(this,localSpeech) }
    private val chatApps=mapOf("Telegram" to "org.telegram.messenger","WhatsApp" to "com.whatsapp","VK" to "com.vkontakte.android","MAX" to "ru.oneme.app")
    private var sharing:Pair<String,MethodChannel.Result>?=null
    private var searching:Pair<String,MethodChannel.Result>?=null
    private fun searchResult(data:Intent?){
        val (query,reply)=searching?:return
        searching=null
        val uris=mutableSetOf<Uri>()
        data?.data?.let{uris.add(it)}
        data?.clipData?.let{clip->for(i in 0 until minOf(clip.itemCount,20))clip.getItemAt(i).uri?.let{uris.add(it)}}
        if(uris.isEmpty()){reply.success("Файлы не выбраны.");return}
        kotlin.concurrent.thread{
            val matches=mutableListOf<String>()
            var checked=0
            for(uri in uris.take(20))runCatching{
                if(uri.scheme!="content")return@runCatching
                val name=contentResolver.query(uri,arrayOf("_display_name"),null,null,null)?.use{if(it.moveToFirst())it.getString(0) else null}?:return@runCatching
                val input=contentResolver.openInputStream(uri)?:return@runCatching
                val buf=CharArray(512*1024)
                val count=input.bufferedReader().use{reader->
                    var n=0
                    while(n<buf.size){val part=reader.read(buf,n,buf.size-n);if(part<1)break;n+=part}
                    n
                }
                checked++
                if(String(buf,0,count).contains(query,true))matches.add(name.take(100))
            }
            runOnUiThread{reply.success("Проверено файлов: $checked (до 512 тыс. символов в каждом). Совпадения: "+matches.joinToString(", ").ifEmpty{"нет"})}
        }
    }
    private var captureReply:MethodChannel.Result?=null
    private var picking: MethodChannel.Result? = null
    override fun onActivityResult(requestCode:Int,resultCode:Int,data:Intent?){
        if(requestCode==872||requestCode==873){transfer.finish(requestCode,if(resultCode==RESULT_OK)data?.data else null);return}
        if(requestCode==841||requestCode==842||requestCode==843){fileActions.result(requestCode,resultCode,data);return}
        if(requestCode==797){
            val (app,reply)=sharing?:return
            sharing=null
            val uri=data?.data
            if(resultCode!=RESULT_OK || uri==null || uri.scheme!="content"){reply.success("Выбор отменён.");return}
            try{
                val send=Intent(Intent.ACTION_SEND).apply{
                    type=contentResolver.getType(uri)?:"application/octet-stream"
                    putExtra(Intent.EXTRA_STREAM,uri)
                    clipData=android.content.ClipData.newUri(contentResolver,"Вложение",uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    chatApps[app]?.let{setPackage(it)}
                }
                startActivity(if(app in chatApps)send else Intent.createChooser(send,"Куда отправить"))
                reply.success("Выберите получателя и подтвердите отправку в приложении.")
            }catch(_:Exception){reply.success("Не удалось открыть приложение для отправки.")}
            return
        }
        if(requestCode==798){searchResult(if(resultCode==RESULT_OK)data else null);return}
        if(requestCode==786){
            val reply=captureReply?:return
            if(resultCode!=RESULT_OK || data==null){captureReply=null; reply.success(null);return}
            window.decorView.alpha=0f
            val finish:(ByteArray?)->Unit={bytes->
                if(captureReply===reply){
                    window.decorView.alpha=1f
                    captureReply=null
                    if(bytes==null)reply.error("frame","Не удалось получить снимок",null) else reply.success(bytes)
                }
            }
            ScreenFrame.deliver=finish
            window.decorView.postDelayed({if(ScreenFrame.deliver===finish){ScreenFrame.deliver=null;finish(null);stopService(Intent(this,ScreenFrame::class.java))}},9000)
            try{
                val service=Intent(this,ScreenFrame::class.java).putExtra("grant",data)
                if(android.os.Build.VERSION.SDK_INT>=26)startForegroundService(service) else startService(service)
            }catch(_:Exception){ScreenFrame.deliver=null;finish(null)}
            return
        }
        if(requestCode!=785){super.onActivityResult(requestCode,resultCode,data);return}
        val reply=picking?:return
        picking=null
        val uri=data?.data
        if(resultCode!=RESULT_OK || uri==null){reply.success(null);return}
        kotlin.concurrent.thread(name="jarvis-document"){
            val result=runCatching {
                val key=android.provider.OpenableColumns.DISPLAY_NAME
                val name=contentResolver.query(uri,arrayOf(key),null,null,null)?.use {
                    if(it.moveToFirst())it.getString(0) else null
                }?:uri.lastPathSegment.orEmpty()
                val ext=name.substringAfterLast('.',"").lowercase()
                if(ext in listOf("pdf","mp3","wav","m4a","ogg","flac","aac","webm")){
                    val bytes=requireNotNull(contentResolver.openInputStream(uri)).use {stream->
                        val output=java.io.ByteArrayOutputStream()
                        val block=ByteArray(16384)
                        while(true){
                            val n=stream.read(block)
                            if(n<0)break
                            require(output.size()+n<=6*1024*1024){"Файл больше 6 МБ"}
                            output.write(block,0,n)
                        }
                        output.toByteArray()
                    }
                    require(bytes.isNotEmpty()){"Файл пуст"}
                    val info=mutableMapOf("name" to name.takeLast(180),"format" to ext)
                    if(ext=="pdf"){
                        val tmp=java.io.File.createTempFile("atlas-",".pdf",cacheDir)
                        try{
                            tmp.writeBytes(bytes)
                            val fd=android.os.ParcelFileDescriptor.open(tmp,android.os.ParcelFileDescriptor.MODE_READ_ONLY)
                            fd.use{
                                android.graphics.pdf.PdfRenderer(fd).use {pdf->
                                    require(pdf.pageCount in 1..6){"Выбери PDF от 1 до 6 страниц"}
                                    for(i in 0 until pdf.pageCount){
                                        pdf.openPage(i).use{page->
                                            val scale=1400.0/maxOf(page.width,page.height)
                                            val bmp=android.graphics.Bitmap.createBitmap(maxOf(1,(page.width*scale).toInt()),maxOf(1,(page.height*scale).toInt()),android.graphics.Bitmap.Config.ARGB_8888)
                                            try{
                                                bmp.eraseColor(android.graphics.Color.WHITE)
                                                page.render(bmp,null,null,android.graphics.pdf.PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                                val out=java.io.ByteArrayOutputStream()
                                                bmp.compress(android.graphics.Bitmap.CompressFormat.JPEG,82,out)
                                                info["page"+i]=android.util.Base64.encodeToString(out.toByteArray(),android.util.Base64.NO_WRAP)
                                            }finally{bmp.recycle()}
                                        }
                                    }
                                }
                            }
                        }finally{tmp.delete()}
                    }else info["audio"]=android.util.Base64.encodeToString(bytes,android.util.Base64.NO_WRAP)
                    return@runCatching info
                }
                val text=requireNotNull(contentResolver.openInputStream(uri)).use {DocumentText.extract(name,it)}
                mapOf("name" to name.takeLast(180),"text" to text)
            }
            runOnUiThread {
                result.fold({reply.success(it)},{
                    reply.error("document",if(it is IllegalArgumentException && it.message?.firstOrNull()?.isLetter()==true && it.message!!.first() >= 'А')it.message else "Не удалось прочитать документ",null)
                })
            }
        }
    }
    private var recognizer: SpeechRecognizer? = null
    private lateinit var bridge: MethodChannel
    private var pending=false
    private var offline=true
    private var voicePause=1
    private var suppressNoise=true
    private val localSpeech by lazy { QuietSpeech(applicationContext) { name,data -> bridge.invokeMethod(name,data) } }
    private var popup:android.app.AlertDialog?=null
    private var tilt:android.hardware.SensorEventListener?=null
    private fun stopTilt(){tilt?.let{getSystemService(android.hardware.SensorManager::class.java).unregisterListener(it)}; tilt=null}
    private val devices=object:android.media.AudioDeviceCallback(){
        private fun changed(){
            val c=applicationContext
            Desk.queue.execute{runCatching{Desk.receive(c,Intent("audioChange"))}}
        }
        override fun onAudioDevicesAdded(addedDevices:Array<out android.media.AudioDeviceInfo>){changed()}
        override fun onAudioDevicesRemoved(removedDevices:Array<out android.media.AudioDeviceInfo>){changed()}
    }
    // Android can restore the old IME window after Flutter has released focus.
    private var hideRestoredIme = true
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus || !hideRestoredIme) return
        hideRestoredIme = false
        if (android.os.Build.VERSION.SDK_INT >= 30) {
            window.insetsController?.hide(android.view.WindowInsets.Type.ime())
        } else {
            getSystemService(android.view.inputmethod.InputMethodManager::class.java)
                .hideSoftInputFromWindow(window.decorView.windowToken, 0)
        }
    }
    override fun onResume(){
        super.onResume()
        Updates.opened(this)
    }
    override fun onDestroy(){
        inboxVoice?.shutdown();inboxVoice=null
        fileActions.close()
        getSystemService(AudioManager::class.java).unregisterAudioDeviceCallback(devices)
        sharing?.second?.success("Отправка отменена");sharing=null
        searching?.second?.success("Поиск закрыт");searching=null
        stopTilt()
        if(captureReply!=null){ScreenFrame.deliver=null;captureReply=null;stopService(Intent(this,ScreenFrame::class.java))}
        popup?.dismiss()
        endSpeech()
        localSpeech.close()
        super.onDestroy()
    }
    private fun backgroundConfirm(text:String, result:MethodChannel.Result){
        if(!Settings.canDrawOverlays(this) || getSystemService(android.app.KeyguardManager::class.java).isKeyguardLocked){
            result.success(null)
            return
        }
        var allowed=false
        val dialog=android.app.AlertDialog.Builder(this)
            .setTitle("Атлас • Подтверждение")
            .setMessage(text)
            .setPositiveButton("Разрешить"){_,_-> allowed=true}
            .setNegativeButton("Отмена",null).create()
        dialog.setCanceledOnTouchOutside(false)
        dialog.setOnDismissListener{popup=null;result.success(allowed)}
        dialog.window?.setType(if(android.os.Build.VERSION.SDK_INT>=26) android.view.WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY else android.view.WindowManager.LayoutParams.TYPE_PHONE)
        dialog.show()
        popup=dialog
    }
    override fun getBackgroundMode()=BackgroundMode.transparent
    override fun onNewIntent(next:Intent){
        super.onNewIntent(next)
        setIntent(next)
        if(::bridge.isInitialized) bridge.invokeMethod("overlay",next.action==Intent.ACTION_ASSIST)
        if(::bridge.isInitialized)entry()?.let{bridge.invokeMethod("atlasEntry",it)}
    }
    private fun endSpeech(){
        localSpeech.cancel()
        val r=recognizer
        recognizer=null
        r?.cancel()
        r?.destroy()
    }
    override fun onStop(){
        hideRestoredIme = true
        inboxVoice?.stop();inboxVoice?.shutdown();inboxVoice=null
        fileActions.halt()
        if(localSpeech.active || recognizer!=null){endSpeech();bridge.invokeMethod("failure","Запись остановлена")}
        super.onStop()
    }
    private var afterGrant: (() -> Unit)? = null

    private fun withGrant(permissions: Array<String>, reply: MethodChannel.Result, action: () -> String) {
        if (afterGrant != null) {
            reply.success("Уже ожидается ответ на запрос Android.")
            return
        }
        val finish = {
            val granted = permissions.all { checkSelfPermission(it) == 0 }
            val message = if (!granted) "Нет разрешения Android. Действие отменено."
                else try { action() } catch (_: Exception) { "Не удалось выполнить действие на телефоне." }
            reply.success(message)
        }
        if (permissions.all { checkSelfPermission(it) == 0 }) finish()
        else {
            afterGrant = finish
            try { requestPermissions(permissions, 754) }
            catch (e: Exception) { afterGrant = null; throw e }
        }
    }

    private fun addEvent(call: io.flutter.plugin.common.MethodCall): String {
        val format = java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm", java.util.Locale.US)
        format.isLenient = false
        val start = format.parse(call.argument<String>("start")!!)!!.time
        val end = start + call.argument<Int>("minutes")!! * 60000L
        val title = call.argument<String>("title")!!
        val writable = mutableListOf<Long>()
        contentResolver.query(CalendarContract.Calendars.CONTENT_URI,
            arrayOf(CalendarContract.Calendars._ID),
            "${CalendarContract.Calendars.VISIBLE}=1 AND ${CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL}>=?", arrayOf(CalendarContract.Calendars.CAL_ACCESS_CONTRIBUTOR.toString()), null)?.use {
            while (it.moveToNext()) writable.add(it.getLong(0))
        }
        if (writable.size != 1) {
            startActivity(Intent(Intent.ACTION_INSERT, CalendarContract.Events.CONTENT_URI)
                .putExtra(CalendarContract.Events.TITLE, title)
                .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, start)
                .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, end))
            return "Выберите календарь и сохраните событие в открытом окне."
        }
        val values = android.content.ContentValues().apply {
            put(CalendarContract.Events.CALENDAR_ID, writable.single())
            put(CalendarContract.Events.TITLE, title)
            put(CalendarContract.Events.DTSTART, start)
            put(CalendarContract.Events.DTEND, end)
            put(CalendarContract.Events.EVENT_TIMEZONE, java.util.TimeZone.getDefault().id)
        }
        return if (contentResolver.insert(CalendarContract.Events.CONTENT_URI, values) != null)
            "Событие добавлено в календарь." else "Не удалось сохранить событие."
    }

    override fun onRequestPermissionsResult(code:Int,permissions:Array<out String>,results:IntArray){
        super.onRequestPermissionsResult(code,permissions,results)
        if (code == 754) {
            val finish = afterGrant
            afterGrant = null
            finish?.invoke()
            return
        }
        if(code==742 && pending){
            pending=false
            if(results.firstOrNull()==0) beginSpeech() else bridge.invokeMethod("failure","Разрешите доступ к микрофону")
        }
    }
    private fun beginSpeech(){
        try{
            endSpeech()
            if(offline){localSpeech.start(voicePause,suppressNoise);return}
            if(!SpeechRecognizer.isRecognitionAvailable(this)) throw IllegalStateException()
            val r=SpeechRecognizer.createSpeechRecognizer(this)
            recognizer=r
            r.setRecognitionListener(object:RecognitionListener{
                fun emit(name:String,value:Any?){if(recognizer===r)bridge.invokeMethod(name,value)}
                fun words(b:Bundle?)=b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull().orEmpty()
                override fun onReadyForSpeech(params:Bundle?){emit("ready",true)}
                override fun onBeginningOfSpeech(){}
                override fun onRmsChanged(rmsdB:Float){emit("level",rmsdB.toDouble())}
                override fun onBufferReceived(buffer:ByteArray?){}
                override fun onEndOfSpeech(){emit("processing",true)}
                override fun onError(error:Int){
                    if(recognizer!==r)return
                    emit("failure",when(error){6,7->"Не расслышал. Попробуйте ещё раз";1,2->"Проверьте интернет";9->"Нет доступа к микрофону";else->"Ошибка распознавания ($error)"})
                    endSpeech()
                }
                override fun onResults(results:Bundle?){if(recognizer===r){emit("final",words(results));endSpeech()}}
                override fun onPartialResults(partialResults:Bundle?){emit("partial",words(partialResults))}
                override fun onEvent(eventType:Int,params:Bundle?){}
            })
            r.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL,RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE,"ru-RU")
                .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS,listOf(650L,1100L,2000L)[voicePause])
                .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS,true))
        }catch(e:Exception){endSpeech();bridge.invokeMethod("failure","Установите службу распознавания речи Android")}
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        getSystemService(AudioManager::class.java).registerAudioDeviceCallback(devices,null)
        super.configureFlutterEngine(engine)
        engine.platformViewsController.registry.registerViewFactory("atlas/qr",LinkCameraFactory(this,engine.dartExecutor.binaryMessenger))
        io.flutter.plugin.common.EventChannel(engine.dartExecutor.binaryMessenger,"atlas/tilt").setStreamHandler(object:io.flutter.plugin.common.EventChannel.StreamHandler{
            override fun onListen(args:Any?,sink:io.flutter.plugin.common.EventChannel.EventSink){
                stopTilt()
                val manager=getSystemService(android.hardware.SensorManager::class.java)
                val sensor=manager.getDefaultSensor(android.hardware.Sensor.TYPE_GRAVITY)?:manager.getDefaultSensor(android.hardware.Sensor.TYPE_ACCELEROMETER)?:return
                var startX:Float?=null;var startY=0f
                val listener=object:android.hardware.SensorEventListener{
                    override fun onAccuracyChanged(sensor:android.hardware.Sensor?,accuracy:Int){}
                    override fun onSensorChanged(e:android.hardware.SensorEvent){
                        if(startX==null){startX=e.values[0];startY=e.values[1]}
                        sink.success(listOf(((startX!!-e.values[0])*2.4).coerceIn(-10.0,10.0),((e.values[1]-startY)*2.4).coerceIn(-10.0,10.0)))
                    }
                }
                tilt=listener
                manager.registerListener(listener,sensor,50000)
            }
            override fun onCancel(args:Any?){stopTilt()}
        })
        bridge=MethodChannel(engine.dartExecutor.binaryMessenger,"jarvis/actions")
        window.decorView.setOnDragListener{_,event->
            when(event.action){
                android.view.DragEvent.ACTION_DRAG_STARTED->event.clipDescription?.hasMimeType("image/*")==true
                android.view.DragEvent.ACTION_DROP->{
                    val permission=requestDragAndDropPermissions(event)
                    val clip=event.clipData
                    kotlin.concurrent.thread{
                        try{
                            val photos=mutableListOf<ByteArray>()
                            var left=12000000
                            for(n in 0 until minOf(5,clip.itemCount)){
                                val uri=clip.getItemAt(n).uri?:continue
                                if(uri.scheme!="content"||uri.authority?.startsWith(packageName)==true)continue
                                runCatching{
                                    if(contentResolver.getType(uri)?.startsWith("image/")!=true)return@runCatching
                                    contentResolver.openInputStream(uri)?.use{input->
                                        val data=java.io.ByteArrayOutputStream()
                                        val buf=ByteArray(32768)
                                        while(true){
                                            val read=input.read(buf)
                                            if(read<0)break
                                            left-=read
                                            require(left>=0)
                                            data.write(buf,0,read)
                                        }
                                        photos.add(data.toByteArray())
                                    }
                                }
                            }
                            if(photos.isNotEmpty())runOnUiThread{if(!isDestroyed)bridge.invokeMethod("dropped",photos)}
                        }finally{permission?.release()}
                    }
                    true
                }
                else->true
            }
        }
        bridge.setMethodCallHandler { call, result ->
            try {
                when(call.method) {
                    "linkPermission"->withGrant(arrayOf(android.Manifest.permission.CAMERA),result){"ok"}
                    "linkName"->{
                        val brand=android.os.Build.BRAND.trim().replaceFirstChar { it.uppercase() }
                        val market=runCatching { android.provider.Settings.Global.getString(contentResolver,"device_name")?.trim() }.getOrNull()
                        val model=market?.takeIf { it.isNotBlank() && it.length<=48 } ?: android.os.Build.MODEL.trim()
                        result.success(if (model.startsWith(brand,true) || (market==model && model!=android.os.Build.MODEL)) model else "$brand $model")
                    }
                    "atlasEntry"->result.success(entry())
                    "linkFile","linkSave"->transfer.choose(call,result)
                    "tilePin"->{
                        if(android.os.Build.VERSION.SDK_INT>=33){
                            getSystemService(android.app.StatusBarManager::class.java).requestAddTileService(android.content.ComponentName(this,AtlasTile::class.java),"Атлас",android.graphics.drawable.Icon.createWithResource(this,R.drawable.tile_atlas),mainExecutor){result.success(it)}
                        }else result.success(-1)
                    }
                    "weekAgenda"->withGrant(arrayOf(android.Manifest.permission.READ_CALENDAR),result){transfer.week()}
                    "eventEditor"->{startActivity(Intent(Intent.ACTION_INSERT, CalendarContract.Events.CONTENT_URI));result.success(null)}
                    "calendarView"->{startActivity(Intent(Intent.ACTION_VIEW,Uri.parse("content://com.android.calendar/time/"+System.currentTimeMillis())));result.success(null)}
                    "stopInbox"->{inboxVoice?.stop();inboxVoice?.shutdown();inboxVoice=null;result.success(null)}
                    "speakInbox"->inbox(result)
                    "appearance"->result.success(Windows.configure(this,call))
                    "chat_txt","chat_pdf","qr_create","collage"->fileActions.pick(call.method,result,call.argument<String>("text").orEmpty())
                    "park","parking","send_position","traffic_today","screen_today","rare_apps","frequent_callers","missed_one","cinema","old_captures","home_note","charge_watch"->Desk.queue.execute{
                        val text=runCatching{PhoneKit.action(this,call)}.getOrElse{"Не удалось выполнить действие. Проверьте разрешения Android."}
                        runOnUiThread{result.success(text)}
                    }
                    "quiet_for","last_contact_call","storage_report","speed_test","ambient","place","agent_job"->(if(call.method=="speed_test")Desk.network else Desk.queue).execute{
                        val answer=runCatching{Ambient.run(this,call)}.getOrElse{"Не удалось выполнить действие. Проверьте разрешения и подключение."}
                        runOnUiThread{result.success(answer)}
                    }
                    "usage_access"->{startActivity(Intent(android.provider.Settings.ACTION_USAGE_ACCESS_SETTINGS));result.success("ok")}
                    "transit"->{
                        startActivity(Intent(Intent.ACTION_VIEW,android.net.Uri.parse("https://www.google.com/maps/dir/?api=1&travelmode=transit&destination="+android.net.Uri.encode(call.argument<String>("destination")))))
                        result.success("Открыт маршрут на общественном транспорте.")
                    }
                    "read_qr"->{
                        val bytes=call.argument<ByteArray>("bytes")
                        if(bytes!=null)fileActions.scan(bytes,result)else fileActions.pick(call.method,result)
                    }
                    "convert_image"->fileActions.pick(if(call.argument<String>("format")=="png")"png" else "jpeg",result)
                    "recorder"->if(call.argument<String>("mode")=="start")withGrant(arrayOf(android.Manifest.permission.RECORD_AUDIO),result){fileActions.start()}else fileActions.pick("recorder",result)
                    "export_vcf"->if(Devices.has(this,"contacts"))fileActions.pick(call.method,result)else result.success("Разрешите контакты в разделе «Доступы».")
                    "duplicate_photos","compress_image","merge_pdf","transcript","subtitles","pack_zip","unpack_zip","make_pdf","extract_audio","apk_info"->fileActions.pick(call.method,result)
                    "sleep_timer"->result.success(fileActions.sleep(call.argument<Int>("minutes")!!))
                    "keep_screen"->result.success(fileActions.screen(call.argument<Int>("minutes")!!))
                    "dismiss_messages"->result.success(Messages.dismissApp(call.argument<String>("app").orEmpty()))
                    "answer_call","reject_call"->{
                        if(android.os.Build.VERSION.SDK_INT<28)result.success("На этой версии Android отклоните звонок вручную.")
                        else withGrant(arrayOf(android.Manifest.permission.READ_PHONE_STATE,android.Manifest.permission.ANSWER_PHONE_CALLS),result){
                            val phone=getSystemService(android.telephony.TelephonyManager::class.java)
                            val telecom=getSystemService(android.telecom.TelecomManager::class.java)
                            if(phone.callState!=android.telephony.TelephonyManager.CALL_STATE_RINGING)"Нет входящего звонка."
                            else if(call.method=="answer_call"){telecom.acceptRingingCall();"Запрос на приём звонка передан Android."}
                        else if(telecom.endCall())"Вызов отклонён." else "Android не разрешил отклонить звонок."
                        }
                    }
                    "grant" -> withGrant(Devices.permissions(call.arguments as String),result){"ok"}
                    "special" -> {
                        val page=when(call.arguments){
                            "write"->Intent(Settings.ACTION_MANAGE_WRITE_SETTINGS,Uri.parse("package:"+packageName))
                            "policy"->Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                            "listener"->Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                            "chatSend"->Intent("android.settings.ACCESSIBILITY_DETAILS_SETTINGS").putExtra(Intent.EXTRA_COMPONENT_NAME,android.content.ComponentName(this,ChatSend::class.java).flattenToString())
                            else->Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+packageName))
                        }
                        if(call.arguments=="chatSend"){
                            try{startActivity(page)}catch(_:Exception){startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))}
                        }else startActivity(page)
                        result.success(null)
                    }
                    "text_match"->{
                        require(searching==null)
                        val page=Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
                            .putExtra(Intent.EXTRA_ALLOW_MULTIPLE,true)
                            .putExtra(Intent.EXTRA_MIME_TYPES,arrayOf("text/*","application/json","application/xml"))
                        searching=call.argument<String>("query")!! to result
                        try{startActivityForResult(page,798)}catch(e:Exception){searching=null;throw e}
                    }
                    "lookup"->withGrant(arrayOf(android.Manifest.permission.READ_CONTACTS),result){
                        Devices.contact(this,call.argument<String>("name").orEmpty())
                    }
                    "sms_draft"->{
                        val target=call.argument<String>("number").orEmpty().trim()
                        val text=call.argument<String>("text").orEmpty()
                        val fromBook=!target.matches(Regex("[+]?[0-9]{3,15}"))
                        val grants=if(fromBook)arrayOf(android.Manifest.permission.READ_CONTACTS,android.Manifest.permission.SEND_SMS) else arrayOf(android.Manifest.permission.SEND_SMS)
                        withGrant(grants,result){
                            val number=if(fromBook)Devices.contact(this,target) else target
                            if(!number.matches(Regex("[+]?[0-9]{3,15}")))return@withGrant number
                            if(text.isBlank()||text.length>1200 || android.telephony.PhoneNumberUtils.isEmergencyNumber(number))return@withGrant "Нельзя отправить SMS на этот номер или с таким текстом."
                            val sms=if(android.os.Build.VERSION.SDK_INT>=31)getSystemService(android.telephony.SmsManager::class.java) else android.telephony.SmsManager.getDefault()
                            val parts=sms.divideMessage(text)
                            if(parts.size==1)sms.sendTextMessage(number,null,text,null,null)
                            else sms.sendMultipartTextMessage(number,null,parts,null,null)
                            "SMS передано телефону для отправки. Доставка не подтверждена."
                        }
                    }
                    "messenger"->{
                        val tg=call.argument<String>("app")=="Telegram"
                        val pkg=chatApps.getValue(call.argument<String>("app").orEmpty())
                        val sender=Devices.recipient(call.argument<String>("sender").orEmpty())
                        val text=call.argument<String>("text").orEmpty()
                        require(sender.isNotBlank()&&text.isNotBlank()&&text.length<=1200)
                        val status=runCatching{Messages.reply(this,sender,text,pkg)}.getOrDefault("")
                        if(status.startsWith("Ответ передан")){
                            result.success(status)
                            return@setMethodCallHandler
                        }
                        if(pkg=="com.vkontakte.android"||pkg=="ru.oneme.app"){
                            result.success("Нет однозначного уведомления от этого собеседника с кнопкой ответа. Сообщение не отправлено.")
                            return@setMethodCallHandler
                        }
                        val username=tg && sender.matches(Regex("@[a-zA-Z0-9_]{5,32}"))
                        val raw=if(username || sender.matches(Regex("[+]?[0-9]{7,15}")))sender else Devices.contact(this,sender)
                        if(!username && !raw.matches(Regex("[+]?[0-9]{7,15}"))){
                            result.success("$raw Укажите номер с кодом страны или разрешите доступ к контактам.")
                            return@setMethodCallHandler
                        }
                        var digits=raw.removePrefix("+")
                        if(digits.length==11&&digits.startsWith("8")&&!raw.startsWith("+"))digits="7"+digits.drop(1)
                        val uri=when{
                            username->Uri.parse("tg://resolve").buildUpon().appendQueryParameter("domain",sender.drop(1))
                            tg->Uri.parse("tg://resolve").buildUpon().appendQueryParameter("phone",digits)
                            else->Uri.parse("https://wa.me/$digits").buildUpon()
                        }.appendQueryParameter("text",text).build()
                        val service=ChatSend.live
                        try{
                            startActivity(Intent(Intent.ACTION_VIEW,uri).setPackage(pkg))
                        }catch(_:android.content.ActivityNotFoundException){
                            result.success("Мессенджер не установлен или не поддерживает открытие такого чата.")
                            return@setMethodCallHandler
                        }
                        if(service==null && ChatSend.enabled(this))result.success("Чат открыт, сообщение не отправлено. Служба включена, но Android её не подключил. Выключите и снова включите «Атлас · Отправка в чат» в специальных возможностях.")
                        else if(service==null)result.success("Запрошено открытие чата. Для автоотправки без уведомления включите «Атлас · Отправка в чат» в специальных возможностях Android.")
                        else service.begin(pkg,sender,text){result.success(it)}
                    }
                    "audio_devices"->{
                        val devices=getSystemService(AudioManager::class.java).getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                        result.success(devices.map{it.productName.toString()}.distinct().joinToString(", ").ifBlank{"Нет подключённых устройств."})
                    }
                    "headphones","song_search","audio_output"->{
                        val page=when(call.method){
                            "song_search"->Intent("com.google.android.googlequicksearchbox.MUSIC_SEARCH").setPackage("com.google.android.googlequicksearchbox")
                            "headphones"->packageManager.getLaunchIntentForPackage("com.google.android.apps.adm")?:Intent(Intent.ACTION_VIEW,Uri.parse("https://www.google.com/android/find/"))
                            else->Intent(Settings.ACTION_BLUETOOTH_SETTINGS)
                        }
                        try{
                            startActivity(page)
                            result.success("Открыто на телефоне. Завершите действие в приложении.")
                        }catch(_:android.content.ActivityNotFoundException){
                            val fallback=if(call.method=="song_search")packageManager.getLaunchIntentForPackage("com.shazam.android") else null
                            if(fallback==null)result.success("Приложение для этого действия недоступно.")
                            else{startActivity(fallback);result.success("Открыт Shazam. Нажмите на распознавание.")}

                        }
                    }
                    "updateSchedule"->result.success(DownloadJob.schedule(this,call))
                    "updateApk"->result.success(Updates.handle(this,call))
                    "edition" -> result.success(mapOf("version" to packageManager.getPackageInfo(packageName,0).versionName,"personal" to (packageName!="dev.orbit.atlas")))
                    "browse" -> {
                        val uri=Uri.parse(call.arguments as String)
                        require(uri.scheme in listOf("https","http") && !uri.host.isNullOrBlank() && uri.userInfo==null)
                        startActivity(Intent(Intent.ACTION_VIEW,uri).addCategory(Intent.CATEGORY_BROWSABLE))
                        result.success(null)
                    }
                    "qr" -> {
                        val content=call.argument<String>("text")!!
                        require(content.length in 1..180)
                        val matrix=com.google.zxing.qrcode.QRCodeWriter().encode(content,com.google.zxing.BarcodeFormat.QR_CODE,650,650,mapOf(com.google.zxing.EncodeHintType.CHARACTER_SET to "UTF-8"))
                        val pixels=IntArray(650*650){if(matrix[it%650,it/650])android.graphics.Color.BLACK else android.graphics.Color.WHITE}
                        val bitmap=android.graphics.Bitmap.createBitmap(pixels,650,650,android.graphics.Bitmap.Config.ARGB_8888)
                        val buf=java.io.ByteArrayOutputStream()
                        bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG,100,buf)
                        bitmap.recycle()
                        result.success(buf.toByteArray())
                    }
                    "relative_volume","set_volume","undo_last","shift_reminder","exchange","track","files","apps","recent_calls","find_phone","new_contact","edit_contact","chat_contact","dismiss_alarm","today_events","desk","save_item","remind","list_items","next_event","city","ip_city","forecast","torch","media","dnd","set_brightness","channel_volume","device_context","notifications","reply_message" -> {
                        val executor=if(call.method in listOf("forecast","city","ip_city","exchange"))Desk.network else Desk.queue
                        executor.execute{
                            val answer=runCatching{Devices.process(applicationContext,call)}
                            runOnUiThread{
                                answer.fold({result.success(it)},{result.error("device","Действие недоступно. Проверьте разрешения и подключение.",null)})
                            }
                        }
                    }
                    "dial" -> {
                        val number = call.argument<String>("number").orEmpty()
                        if (!number.matches(Regex("[+]?[0-9]{3,15}"))) {
                            result.success("Некорректный номер. Вызов отменён.")
                        } else if (android.telephony.PhoneNumberUtils.isEmergencyNumber(number)) {
                            startActivity(Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", number, null)))
                            result.success("Экстренный вызов нужно подтвердить в приложении телефона.")
                        } else withGrant(arrayOf(android.Manifest.permission.CALL_PHONE), result) {
                            startActivity(Intent(Intent.ACTION_CALL, Uri.fromParts("tel", number, null)))
                            "Вызов на номер $number передан телефону."
                        }
                    }
                    "create_event" -> withGrant(arrayOf(android.Manifest.permission.READ_CALENDAR,
                        android.Manifest.permission.WRITE_CALENDAR), result) { addEvent(call) }
                    "source" -> {
                        val url=call.arguments as String
                        require(Regex("https://ru[.]wikipedia[.]org/[?]curid=[0-9]+").matches(url))
                        startActivity(Intent(Intent.ACTION_VIEW,Uri.parse(url)))
                        result.success(null)
                    }
                    "screen" -> {
                        if(captureReply!=null || ScreenFrame.deliver!=null){result.error("busy","Снимок уже запрошен",null);return@setMethodCallHandler}
                        val manager=getSystemService(android.media.projection.MediaProjectionManager::class.java)
                        startActivityForResult(manager.createScreenCaptureIntent(),786)
                        captureReply=result
                    }
                    "document" -> {
                        if(picking!=null){result.error("busy","Выбор файла уже открыт",null);return@setMethodCallHandler}
                        picking=result
                        try{
                            startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type="*/*"
                            },785)
                        }catch(e:Exception){picking=null;throw e}
                    }
                    "jpeg" -> {
                        val bytes = call.arguments as ByteArray
                        kotlin.concurrent.thread(name = "jarvis-photo") {
                            val output = runCatching {
                                val bitmap = requireNotNull(android.graphics.BitmapFactory.decodeByteArray(bytes,0,bytes.size))
                                try {
                                    val stream = java.io.ByteArrayOutputStream()
                                    check(bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 85, stream))
                                    stream.toByteArray()
                                } finally { bitmap.recycle() }
                            }
                            runOnUiThread {
                                output.fold({ result.success(it) }, { result.error("image","Фото не читается",null) })
                            }
                        }
                    }
                    "canDrawOverlays" -> result.success(Settings.canDrawOverlays(this))
                    "overlaySettings" -> {
                        startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,Uri.parse("package:$packageName")))
                        result.success(null)
                    }
                    "backgroundConfirm" -> backgroundConfirm(call.arguments as String,result)
                    "overlay" -> result.success(intent.action==Intent.ACTION_ASSIST)
                    "dismiss" -> { result.success(null); finish() }
                    "assistant" -> {
                        val screens=listOf(
                            Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS,
                            Settings.ACTION_VOICE_INPUT_SETTINGS,
                            Settings.ACTION_MANAGE_APPLICATIONS_SETTINGS,
                            Settings.ACTION_SETTINGS
                        )
                        val opened=screens.firstOrNull { action ->
                            try{startActivity(Intent(action));true}
                            catch(_:android.content.ActivityNotFoundException){false}
                            catch(_:SecurityException){false}
                        }
                        if(opened==null) result.error("settings","Откройте настройки Android вручную",null)
                        else result.success(opened)
                    }
                    "isAssistant" -> {
                        val held=if(android.os.Build.VERSION.SDK_INT>=29)
                            getSystemService(RoleManager::class.java)?.isRoleHeld(RoleManager.ROLE_ASSISTANT)==true
                        else Settings.Secure.getString(contentResolver,"assistant")?.substringBefore('/')==packageName
                        result.success(held)
                    }
                    "wake"->{
                        require(Devices.has(this,"mic"))
                        offline=true
                        beginSpeech()
                        result.success(null)
                    }
                    "dictate" -> {
                        if(call.arguments is Map<*,*>){
                            offline=call.argument<Boolean>("offline")!=false
                            voicePause=(call.argument<Int>("pause")?:1).coerceIn(0,2)
                            suppressNoise=call.argument<Boolean>("noise")!=false
                        }else offline=call.arguments!=false
                        if(checkSelfPermission(android.Manifest.permission.RECORD_AUDIO)!=0){
                            pending=true
                            requestPermissions(arrayOf(android.Manifest.permission.RECORD_AUDIO),742)
                        }else beginSpeech()
                        result.success(null)
                    }
                    "cancel" -> {pending=false;endSpeech();result.success(null)}
                    "stop" -> {localSpeech.stop();recognizer?.stopListening();result.success(null)}
                    "storage" -> {
                        val free = android.os.StatFs(filesDir.path).availableBytes
                        result.success(String.format(java.util.Locale("ru"), "Доступно %.2f ГБ", free / 1e9))
                    }
                    "get_volume" -> {
                        val audio = getSystemService(AudioManager::class.java)
                        val stream = AudioManager.STREAM_MUSIC
                        val max = audio.getStreamMaxVolume(stream)
                        require(max > 0)
                        val actual = (100.0 * audio.getStreamVolume(stream) / max).roundToInt()
                        result.success("Громкость мультимедиа: $actual%")
                    }
                    "chat_control"->{
                        val service=ChatSend.live
                        val pkg=chatApps.getValue(call.argument<String>("app").orEmpty())
                        val launch=packageManager.getLaunchIntentForPackage(pkg)
                        if(service==null)result.success("Откройте «Доступы» → «Отправка в чат» и включите службу.")
                        else if(launch==null)result.success("Приложение не найдено.")
                        else{
                            startActivity(launch)
                            service.navigate(pkg,call.argument<String>("control").orEmpty()){result.success(it)}
                        }
                    }
                    "connect_audio"->{
                        val device=call.argument<String>("device").orEmpty()
                        val routed=android.os.Build.VERSION.SDK_INT>=30 && runCatching{
                            val router=android.media.MediaRouter2.getInstance(this)
                            val route=router.routes.singleOrNull{it.name.toString().equals(device,true)&&it.type in listOf(android.media.MediaRoute2Info.TYPE_BLUETOOTH_A2DP,26,27,30)}?:return@runCatching false
                            router.transferTo(route)
                            true
                        }.getOrDefault(false)
                        if(routed)result.success("Запрос на переключение звука передан Android. Проверьте устройство.")
                        else{
                            startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                            result.success("Android не предоставил этот аудиовыход. Выберите «$device» в списке Bluetooth.")
                        }
                    }
                    "share_document"->{
                        require(sharing==null)
                        sharing=call.argument<String>("app").orEmpty() to result
                        try{startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"),797)}
                        catch(e:Exception){sharing=null;throw e}
                    }
                    "recent_messages"->result.success(Messages.recent(this,call.argument<String>("sender").orEmpty()))
                    "play_track"->{
                        val query=call.argument<String>("query").orEmpty().trim()
                        require(query.isNotEmpty())
                        try{
                            startActivity(Intent(android.provider.MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH)
                                .putExtra(android.app.SearchManager.QUERY,query)
                                .putExtra(android.provider.MediaStore.EXTRA_MEDIA_FOCUS,"vnd.android.cursor.item/audio"))
                            result.success("Запрос передан музыкальному приложению: $query")
                        }catch(_:android.content.ActivityNotFoundException){result.success("На телефоне нет плеера с поддержкой поиска голосом.")}
                    }
                    "open_group"->{
                        val names=call.argument<String>("apps").orEmpty().split(",").map{it.trim()}.distinct()
                        require(names.size in 2..4)
                        val apps=packageManager.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER),0)
                            .filter{it.activityInfo.exported && it.activityInfo.packageName!=packageName}
                        val launches=names.map{n->
                            val info=apps.singleOrNull{it.loadLabel(packageManager).toString().trim().equals(n,true)}?.activityInfo
                            if(info==null){result.success("Нет единственного совпадения для «$n». Уточните названия.");return@setMethodCallHandler}
                            Intent.makeMainActivity(android.content.ComponentName(info.packageName,info.name))
                        }
                        startActivities(launches.toTypedArray())
                        result.success("Запрошен запуск: "+names.joinToString(", "))
                    }
                    "open_app" -> {
                        val query = call.argument<String>("app")!!.trim()
                        require(query.isNotBlank())
                        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                        val apps = packageManager.queryIntentActivities(launcher, 0)
                            .filter { it.activityInfo.exported && it.activityInfo.packageName != packageName }
                            .map { it.loadLabel(packageManager).toString().trim() to it.activityInfo }
                        val matches = apps.filter { it.first.equals(query, true) }.ifEmpty {
                            apps.filter { query.length >= 3 && it.first.contains(query, true) }
                        }
                        when (matches.size) {
                            0 -> result.success("Приложение не найдено. Уточните название под значком.")
                            1 -> {
                                val (label, info) = matches.single()
                                startActivity(Intent.makeMainActivity(android.content.ComponentName(info.packageName, info.name)))
                                result.success("Запрос запуска передан Android: $label")
                            }
                            else -> result.success("Несколько совпадений, уточните точное название. Запуск отменён.")
                        }
                    }
                    "world_time" -> {
                        val zone=call.argument<String>("zone")!!
                        if(!java.util.TimeZone.getAvailableIDs().contains(zone)) result.success("Неизвестный часовой пояс. Уточните город.")
                        else {
                            val format=java.text.SimpleDateFormat("dd.MM.yyyy HH:mm (z)",java.util.Locale.US)
                            format.timeZone=java.util.TimeZone.getTimeZone(zone)
                            result.success(zone+" · "+format.format(java.util.Date()))
                        }
                    }
                    "uptime" -> {
                        val m=android.os.SystemClock.elapsedRealtime()/60000
                        result.success("${m/1440} д. ${m/60%24} ч. ${m%60} мин.")
                    }
                    "power_saver" -> result.success(if(getSystemService(android.os.PowerManager::class.java).isPowerSaveMode)"Включено" else "Выключено")
                    "brightness" -> {
                        val level=Settings.System.getInt(contentResolver,Settings.System.SCREEN_BRIGHTNESS)
                        val auto=Settings.System.getInt(contentResolver,Settings.System.SCREEN_BRIGHTNESS_MODE,0)==1
                        result.success("Системная яркость: $level, автояркость: "+if(auto)"вкл." else "выкл.")
                    }
                    "battery" -> {
                        val b = getSystemService(BatteryManager::class.java)
                        val p = b.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
                        result.success(if(p in 0..100) "Заряд $p%, заряжается: ${b.isCharging}" else "Нет данных")
                    }
                    else -> {
                        val i = when(call.method) {
                            "video_camera" -> Intent(android.provider.MediaStore.INTENT_ACTION_VIDEO_CAMERA)
                            "notification_settings" -> Intent("android.settings.ALL_APPS_NOTIFICATION_SETTINGS")
                            "date_settings" -> Intent(Settings.ACTION_DATE_SETTINGS)
                            "storage_settings" -> Intent(Settings.ACTION_INTERNAL_STORAGE_SETTINGS)
                            "downloads" -> Intent(android.app.DownloadManager.ACTION_VIEW_DOWNLOADS)
                            "display_settings" -> Intent(Settings.ACTION_DISPLAY_SETTINGS)
                            "location_settings" -> Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
                            "battery_settings" -> Intent(Intent.ACTION_POWER_USAGE_SUMMARY)
                            "route" -> Intent(Intent.ACTION_VIEW,Uri.parse("https://www.google.com/maps/dir/").buildUpon()
                                .appendQueryParameter("api","1").appendQueryParameter("destination",call.argument<String>("destination"))
                                .appendQueryParameter("travelmode",call.argument<String>("mode")).build())
                            "youtube_search" -> Intent(Intent.ACTION_VIEW,Uri.parse("https://www.youtube.com/results").buildUpon()
                                .appendQueryParameter("search_query",call.argument<String>("query")).build())
                            "email_draft" -> Intent(Intent.ACTION_SENDTO,Uri.parse("mailto:"+Uri.encode(call.argument<String>("email")!!,"@")+
                                "?subject="+Uri.encode(call.argument<String>("subject")!!)+"&body="+Uri.encode(call.argument<String>("body")!!)))
                                .putExtra(Intent.EXTRA_SUBJECT,call.argument<String>("subject")!!)
                                .putExtra(Intent.EXTRA_TEXT,call.argument<String>("body")!!)
                            "sound_settings" -> Intent(Settings.ACTION_SOUND_SETTINGS)
                            "show_alarms" -> Intent(AlarmClock.ACTION_SHOW_ALARMS)

                            "share_text" -> Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, call.argument<String>("text")!!)
                            }, "Поделиться")
                            "timer" -> Intent(AlarmClock.ACTION_SET_TIMER)
                                .putExtra(AlarmClock.EXTRA_LENGTH,call.argument<Int>("seconds")!!)
                                .putExtra(AlarmClock.EXTRA_SKIP_UI,true)
                            "alarm" -> Intent(AlarmClock.ACTION_SET_ALARM)
                                .putExtra(AlarmClock.EXTRA_HOUR,call.argument<Int>("hour")!!)
                                .putExtra(AlarmClock.EXTRA_MINUTES,call.argument<Int>("minute")!!)
                                .putExtra(AlarmClock.EXTRA_SKIP_UI,true)
                            "maps" -> Intent(Intent.ACTION_VIEW,Uri.parse("geo:0,0?q="+Uri.encode(call.argument<String>("place")!!)))

                            "camera" -> Intent(android.provider.MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA)
                            "bluetooth" -> Intent(Settings.ACTION_BLUETOOTH_SETTINGS)
                            "calendar" -> Intent(Intent.ACTION_VIEW,Uri.parse("content://com.android.calendar/time/"+System.currentTimeMillis()))
                            "search" -> Intent(Intent.ACTION_VIEW,Uri.parse("https://www.google.com/search?q="+Uri.encode(call.argument<String>("query")!!)))
                            "wifi" -> Intent(Settings.ACTION_WIFI_SETTINGS)
                            else -> { result.notImplemented(); return@setMethodCallHandler }
                        }
                        startActivity(i)
                        result.success(when (call.method) {
                            "email_draft", "share_text" -> "Открыто окно Android. Пользователь сам отправляет текст."
                            "alarm" -> "Команда установки будильника передана в Часы."
                            "timer" -> "Команда запуска таймера передана в Часы."
                            else -> "Запрос передан Android. Завершение действия не проверено."
                        })
                    }
                }
            } catch(e: Exception) {
                result.error("unavailable","На телефоне нет доступного приложения для этого действия",null)
            }
        }
    }

}