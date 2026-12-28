package dev.orbit.jarvis

import android.content.Intent
import android.net.Uri
import android.os.BatteryManager
import android.provider.AlarmClock
import android.provider.Settings
import android.speech.RecognizerIntent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var listening: MethodChannel.Result? = null

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger,"jarvis/actions").setMethodCallHandler { call, result ->
            try {
                when(call.method) {
                    "dictate" -> {
                        if(listening != null) { result.error("busy","Микрофон занят",null); return@setMethodCallHandler }
                        val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL,RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                            .putExtra(RecognizerIntent.EXTRA_LANGUAGE,"ru-RU")
                            .putExtra(RecognizerIntent.EXTRA_PROMPT,"Говорите…")
                        startActivityForResult(i,731)
                        listening = result
                    }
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

    override fun onActivityResult(requestCode:Int,resultCode:Int,data:Intent?) {
        super.onActivityResult(requestCode,resultCode,data)
        if(requestCode==731) {
            listening?.success(data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull())
            listening=null
        }
    }
}
