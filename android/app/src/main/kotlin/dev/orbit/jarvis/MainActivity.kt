package dev.orbit.jarvis

import android.content.Intent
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
    private var recognizer: SpeechRecognizer? = null
    private lateinit var bridge: MethodChannel
    private var pending=false
    private var popup:android.app.AlertDialog?=null
    override fun onDestroy(){
        popup?.dismiss()
        endSpeech()
        super.onDestroy()
    }
    private fun backgroundConfirm(text:String, result:MethodChannel.Result){
        if(!Settings.canDrawOverlays(this) || getSystemService(android.app.KeyguardManager::class.java).isKeyguardLocked){
            result.success(null)
            return
        }
        var allowed=false
        val dialog=android.app.AlertDialog.Builder(this)
            .setTitle("Jarvis • Подтверждение")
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
    }
    private fun endSpeech(){
        val r=recognizer
        recognizer=null
        r?.cancel()
        r?.destroy()
    }
    override fun onStop(){
        if(recognizer!=null){endSpeech();bridge.invokeMethod("failure","Запись остановлена")}
        super.onStop()
    }
    override fun onRequestPermissionsResult(code:Int,permissions:Array<out String>,results:IntArray){
        super.onRequestPermissionsResult(code,permissions,results)
        if(code==742 && pending){
            pending=false
            if(results.firstOrNull()==0) beginSpeech() else bridge.invokeMethod("failure","Разрешите доступ к микрофону")
        }
    }
    private fun beginSpeech(){
        try{
            endSpeech()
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
                .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS,true))
        }catch(e:Exception){endSpeech();bridge.invokeMethod("failure","Установите службу распознавания речи Android")}
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        bridge=MethodChannel(engine.dartExecutor.binaryMessenger,"jarvis/actions")
        bridge.setMethodCallHandler { call, result ->
            try {
                when(call.method) {
                    "overlaySettings" -> {
                        startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,Uri.parse("package:$packageName")))
                        result.success(null)
                    }
                    "backgroundConfirm" -> backgroundConfirm(call.arguments as String,result)
                    "overlay" -> result.success(intent.action==Intent.ACTION_ASSIST)
                    "dismiss" -> { result.success(null); finish() }
                    "assistant" -> {
                        val role=if(android.os.Build.VERSION.SDK_INT>=29)getSystemService(RoleManager::class.java) else null
                        if(role!=null && role.isRoleAvailable(RoleManager.ROLE_ASSISTANT) && !role.isRoleHeld(RoleManager.ROLE_ASSISTANT))
                            startActivityForResult(role.createRequestRoleIntent(RoleManager.ROLE_ASSISTANT),744)
                        else startActivity(Intent("android.settings.VOICE_INPUT_SETTINGS"))
                        result.success(null)
                    }
                    "dictate" -> {
                        if(checkSelfPermission(android.Manifest.permission.RECORD_AUDIO)!=0){
                            pending=true
                            requestPermissions(arrayOf(android.Manifest.permission.RECORD_AUDIO),742)
                        }else beginSpeech()
                        result.success(null)
                    }
                    "cancel" -> {pending=false;endSpeech();result.success(null)}
                    "stop" -> {recognizer?.stopListening();result.success(null)}
                    "battery" -> {
                        val b = getSystemService(BatteryManager::class.java)
                        val p = b.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
                        result.success(if(p in 0..100) "Заряд $p%, заряжается: ${b.isCharging}" else "Нет данных")
                    }
                    else -> {
                        val i = when(call.method) {
                            "timer" -> Intent(AlarmClock.ACTION_SET_TIMER)
                                .putExtra(AlarmClock.EXTRA_LENGTH,call.argument<Int>("seconds")!!)
                                .putExtra(AlarmClock.EXTRA_SKIP_UI,false)
                            "alarm" -> Intent(AlarmClock.ACTION_SET_ALARM)
                                .putExtra(AlarmClock.EXTRA_HOUR,call.argument<Int>("hour")!!)
                                .putExtra(AlarmClock.EXTRA_MINUTES,call.argument<Int>("minute")!!)
                                .putExtra(AlarmClock.EXTRA_SKIP_UI,false)
                            "maps" -> Intent(Intent.ACTION_VIEW,Uri.parse("geo:0,0?q="+Uri.encode(call.argument<String>("place")!!)))
                            "dial" -> Intent(Intent.ACTION_DIAL, Uri.fromParts("tel",call.argument<String>("number")!!,null))
                            "camera" -> Intent(android.provider.MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA)
                            "bluetooth" -> Intent(Settings.ACTION_BLUETOOTH_SETTINGS)
                            "calendar" -> Intent(Intent.ACTION_VIEW,Uri.parse("content://com.android.calendar/time/"+System.currentTimeMillis()))
                            "search" -> Intent(Intent.ACTION_VIEW,Uri.parse("https://www.google.com/search?q="+Uri.encode(call.argument<String>("query")!!)))
                            "wifi" -> Intent(Settings.ACTION_WIFI_SETTINGS)
                            else -> { result.notImplemented(); return@setMethodCallHandler }
                        }
                        startActivity(i)
                        result.success("Запрос передан Android. Завершение действия не проверено.")
                    }
                }
            } catch(e: Exception) {
                result.error("unavailable","На телефоне нет доступного приложения для этого действия",null)
            }
        }
    }

}

