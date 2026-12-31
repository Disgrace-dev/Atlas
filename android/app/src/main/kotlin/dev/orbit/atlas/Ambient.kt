package dev.orbit.atlas

import android.app.*
import android.content.*
import android.media.*
import android.net.*
import android.os.*
import android.provider.*
import io.flutter.plugin.common.MethodCall
import org.json.JSONObject

object Ambient {
    fun restore(c:Context){
        val prefs=c.getSharedPreferences("volumeTimer",0)
        val audio=c.getSystemService(AudioManager::class.java)
        if(prefs.contains("before")&&audio.ringerMode==0)runCatching{audio.ringerMode=prefs.getInt("before",2)}
        prefs.edit().clear().apply()
    }
    fun run(c:Context,m:MethodCall):String{
        val now=System.currentTimeMillis()
        val audio=c.getSystemService(AudioManager::class.java)
        val cr=c.contentResolver
        when(m.method){
            "quiet_for"->{
                if(!c.getSystemService(NotificationManager::class.java).isNotificationPolicyAccessGranted)return "Разрешите Атласу управление режимом «Не беспокоить» в Android."
                val duration=requireNotNull(m.argument<Int>("minutes"))
                require(duration in 1..1440)
                val prefs=c.getSharedPreferences("volumeTimer",0)
                if(audio.ringerMode!=0)prefs.edit().putInt("before",audio.ringerMode).commit()
                if(!prefs.contains("before"))return "Звонок уже отключён."
                val wake=PendingIntent.getBroadcast(c,42,Intent(c,SleepReceiver::class.java).setAction("restoreSound"),PendingIntent.FLAG_IMMUTABLE)
                c.getSystemService(AlarmManager::class.java).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,now+60000L*duration,wake)
                audio.ringerMode=0
                return "Звонок отключён на $duration мин. Android может задержать возврат звука."
            }
            "last_contact_call"->{
                if(!Devices.has(c,"history"))return "Разрешите чтение журнала звонков в «Доступах»."
                val number=Devices.contact(c,m.argument<String>("contact")!!)
                if(!number.matches(Regex("[+]?[0-9]{3,15}")))return number
                cr.query(CallLog.Calls.CONTENT_URI,arrayOf("number","date","duration"),null,null,"date DESC")?.use{
                    while(it.moveToNext())if(android.telephony.PhoneNumberUtils.compare(c,number,it.getString(0)))return java.text.SimpleDateFormat("dd.MM.yyyy HH:mm",java.util.Locale.getDefault()).format(java.util.Date(it.getLong(1)))+" · "+it.getLong(2)+" с"
                }
                return "В журнале звонков совпадений нет."
            }
            "storage_report"->{
                val disk=StatFs(c.filesDir.path)
                val types=mutableMapOf<String,Long>()
                cr.query(MediaStore.Files.getContentUri("external"),arrayOf("mime_type","_size"),null,null,null)?.use{
                    while(it.moveToNext()){
                        val kind=it.getString(0)?.substringBefore("/")?:"прочее"
                        types[kind]=(types[kind]?:0L)+it.getLong(1)
                    }
                }
                return "Свободно "+disk.availableBytes/1000000+" из "+disk.totalBytes/1000000+" МБ. Доступные файлы"+types.entries.sortedByDescending{it.value}.joinToString(""){"\n"+it.key+" · "+it.value/1000000+" МБ"}
            }
            "speed_test"->{
                val url=java.net.URL("https://speed.cloudflare.com/__down?bytes=5000000").openConnection()
                url.connectTimeout=5000;url.readTimeout=8000;url.useCaches=false
                val start=SystemClock.elapsedRealtime()
                var size=0
                url.getInputStream().use{input->
                    val b=ByteArray(32768)
                    while(size<5000000){
                        val read=input.read(b)
                        if(read<0)break
                        size+=read
                    }
                }
                require(size==5000000)
                return "Загрузка с Cloudflare ≈ %.1f Мбит/с".format(size*0.008/maxOf(1L,SystemClock.elapsedRealtime()-start))
            }
            "place"->{
                val s=Desk.load(c)
                val label=m.argument<String>("label")!!
                if(label.isEmpty())s.remove("places") else{
                    val loc=Routines.fix(c)?:return "Нет свежего местоположения. Разрешите геопозицию и откройте карты."
                    val places=s.optJSONObject("places")?:JSONObject()
                    s.put("places",places.put(label,JSONObject().put("lat",loc.latitude).put("lon",loc.longitude)))
                }
                Desk.save(c,s)
                return if(label.isEmpty())"Места удалены" else "Место сохранено · $label"
            }
            "ambient"->{
                val flags=m.argument<List<String>>("flags")!!
                val out=JSONObject()
                if("sound" in flags){
                    val devices=audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                    out.put("Наушники",devices.any{it.type in listOf(3,4,7,8,22,26)})
                    out.put("Bluetooth-аудио",devices.any{it.type in listOf(7,8,26,27)})
                    out.put("Музыка",audio.isMusicActive)
                }
                if("power" in flags){
                    out.put("Зарядка",c.getSystemService(BatteryManager::class.java).isCharging)
                    val net=c.getSystemService(ConnectivityManager::class.java)
                    val caps=net.getNetworkCapabilities(net.activeNetwork)
                    out.put("Сеть",when{caps==null->"нет";caps.hasTransport(1)->"Wi-Fi";caps.hasTransport(0)->"мобильная";else->"другая"})
                }
                if("place" in flags)Routines.fix(c)?.let{loc->
                    if(loc.hasSpeed())out.put("Движение примерно",when{loc.speed>5->"транспорт";loc.speed>0.6->"пешком";else->"покой"})
                    val places=Desk.load(c).optJSONObject("places")
                    places?.keys()?.forEach{k->
                        val p=places.getJSONObject(k)
                        val distance=FloatArray(1)
                        android.location.Location.distanceBetween(loc.latitude,loc.longitude,p.getDouble("lat"),p.getDouble("lon"),distance)
                        if(distance[0]<500)out.put("Рядом",k)
                    }
                }
                if("meeting" in flags&&Devices.has(c,"agenda")){
                    val uri=CalendarContract.Instances.CONTENT_URI.buildUpon()
                    ContentUris.appendId(uri,now);ContentUris.appendId(uri,now+1)
                    cr.query(uri.build(),arrayOf("begin"),"allDay=0 AND visible=1 AND availability=0",null,null)?.use{out.put("Встреча",it.moveToFirst())}
                }
                if("usage" in flags){
                    val events=c.getSystemService(android.app.usage.UsageStatsManager::class.java).queryEvents(now-3600000,now)
                    val event=android.app.usage.UsageEvents.Event()
                    while(events!=null&&events.hasNextEvent()){
                        events.getNextEvent(event)
                        if(event.eventType==1&&event.packageName!=c.packageName){
                            out.put("Последнее приложение",event.packageName)
                            out.put("Минут назад",(now-event.timeStamp)/60000)
                        }
                    }
                }
                return out.toString()
            }
            "agent_job"->{
                val s=Desk.load(c)
                if(!s.optBoolean("active")||!Desk.enabled(c))return "Включите тихие сообщения в «Планах» и разрешите уведомления."
                val city=m.argument<String>("city").orEmpty().take(80)
                val mode=m.argument<String>("mode")!!
                require(city.isNotBlank()||mode in listOf("battery","summary"))
                require(mode in listOf("weather","rain","battery","summary"))
                val delay=m.argument<Int>("delay")!!
                require(delay in 0..43200)
                val title=when(mode){"battery"->"Проверить заряд";"summary"->"Сводка по телефону";"rain"->"Предупредить об осадках · $city";else->"Проверить прогноз · $city"}
                Desk.create(s,"Задача",title,now+maxOf(2000L,delay*60000L)).put("job",mode).put("city",city)
                Desk.save(c,s);Desk.schedule(c,s)
                return "Задание в «Планах». Результат придёт тихим уведомлением"+if(mode=="rain")" при вероятности осадков от 50%." else "."
            }
        }
        error("unknown")
    }
    fun check(c:Context,s:JSONObject,r:JSONObject):String?{
        val charge=c.getSystemService(BatteryManager::class.java).getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        val mode=r.getString("job")
        if(mode=="battery")return "Заряд батареи — $charge%."
        if(mode=="summary")return "Заряд $charge%. Свободно "+StatFs(c.filesDir.path).availableBytes/1000000+" МБ. "+(Devices.nextEvent(c,System.currentTimeMillis())?:"")
        val forecast=Devices.process(c,MethodCall("forecast",mapOf("city" to r.getString("city")))).lines().take(2).joinToString(" · ")
        if(mode=="rain"&&forecast.substringAfterLast(" ").removeSuffix("%").toDouble()<50)return null
        return forecast
    }
}