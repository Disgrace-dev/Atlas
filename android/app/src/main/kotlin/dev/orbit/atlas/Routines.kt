package dev.orbit.atlas

import android.app.*
import android.content.*
import android.media.*
import android.location.*
import android.os.*
import android.view.KeyEvent
import java.util.*
import org.json.*
import io.flutter.plugin.common.MethodCall

object Routines {
    fun fix(c:Context):Location?=runCatching {
        if(!Devices.has(c,"city"))return null
        c.getSystemService(LocationManager::class.java).getLastKnownLocation(LocationManager.NETWORK_PROVIDER)
            ?.takeIf{System.currentTimeMillis()-it.time in 0..900000L}
    }.getOrNull()
    fun change(c:Context,s:JSONObject,call:MethodCall){
        val list=s.optJSONArray("rules")?:JSONArray().also{s.put("rules",it)}
        val id=call.argument<String>("id")
        if(id!=null){
            for(i in 0 until list.length()){
                val r=list.getJSONObject(i)
                if(r.getString("id")!=id)continue
                if(call.hasArgument("enabled")){r.put("enabled",call.argument<Boolean>("enabled")==true).remove("inside");r.remove("pendingAt")}
                else list.remove(i)
                return
            }
            return
        }
        require(list.length()<20)
        val r=JSONObject().put("id",UUID.randomUUID().toString()).put("enabled",true)
        for(k in listOf("trigger","condition","effect","minute","level")){
            val v=call.argument<Int>(k)!!
            require(v in 0..when(k){"minute"->1439;"level"->100;"condition"->7;"trigger"->8;else->12})
            r.put(k,v)
        }
        for(k in listOf("second","except","later","delay")){
            val v=call.argument<Int>(k)?:0
            require(v in 0..when(k){"delay"->180;"later"->13;else->7})
            r.put(k,v)
        }
        r.put("any",call.argument<Boolean>("any")==true)
        r.put("volume",(call.argument<Int>("volume")?:20).coerceIn(0,100))
        r.put("nextText",call.argument<String>("nextText").orEmpty().take(140))
        r.put("text",call.argument<String>("text").orEmpty().take(140))
        if(r.optInt("trigger")==4){
            val pos=fix(c)?:error("location")
            r.put("lat",pos.latitude).put("lng",pos.longitude)
        }
        list.put(r)
    }
    fun next(s:JSONObject):Long?{
        val list=s.optJSONArray("rules")?:return null
        val now=System.currentTimeMillis()
        return (0 until list.length()).mapNotNull{ i->
            val r=list.getJSONObject(i)
            if(!r.optBoolean("enabled"))null else if(r.has("pendingAt"))r.optLong("pendingAt") else if(r.optInt("trigger")!=0)null else Calendar.getInstance().apply{
                set(Calendar.HOUR_OF_DAY,r.optInt("minute")/60)
                set(Calendar.MINUTE,r.optInt("minute")%60)
                set(Calendar.SECOND,0);set(Calendar.MILLISECOND,0)
                if(timeInMillis<=now)add(Calendar.DAY_OF_YEAR,1)
            }.timeInMillis
        }.minOrNull()
    }
    private fun gameActive(c:Context):Boolean=runCatching{
        val now=System.currentTimeMillis()
        val events=c.getSystemService(android.app.usage.UsageStatsManager::class.java).queryEvents(now-3600000,now)
        val e=android.app.usage.UsageEvents.Event()
        var name:String?=null
        while(events.hasNextEvent()){
            events.getNextEvent(e)
            if(e.eventType==1)name=e.packageName
            if(e.eventType==2&&name==e.packageName)name=null
        }
        val app=c.packageManager.getApplicationInfo(name?:return false,0)
        if(Build.VERSION.SDK_INT>=26)app.category==android.content.pm.ApplicationInfo.CATEGORY_GAME else app.flags and 0x02000000!=0
    }.getOrDefault(false)
    fun tick(c:Context,s:JSONObject,day:Int,minute:Int,charge:Int,charging:Boolean){
        val list=s.optJSONArray("rules")?:return
        val audio=c.getSystemService(AudioManager::class.java)
        val outputs=audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        val phones=outputs.any{it.type in listOf(3,4,7,8,22,26)}
        val net=c.getSystemService(android.net.ConnectivityManager::class.java)
        val wifi=net.getNetworkCapabilities(net.activeNetwork)?.hasTransport(1)==true
        val bt=outputs.any{it.type in listOf(7,8,26)}
        for(i in 0 until list.length())runCatching {
            val r=list.getJSONObject(i)
            if(!r.optBoolean("enabled"))return@runCatching
            val trigger=r.optInt("trigger")
            val pending=r.optLong("pendingAt")
            val retry=pending>0
            if(retry&&pending>System.currentTimeMillis())return@runCatching
            val inside=retry||when(trigger){
                6->wifi
                8->gameActive(c)
                7->charging&&charge>=r.optInt("level")
                0->minute-r.optInt("minute") in 0..59 && r.optInt("day")!=day
                1->charge in 1..r.optInt("level") && !charging
                2->charging
                3->phones
                4->{
                    val here=fix(c)?:return@runCatching
                    val distance=FloatArray(1)
                    Location.distanceBetween(here.latitude,here.longitude,r.getDouble("lat"),r.getDouble("lng"),distance)
                    distance[0]<=maxOf(500f,here.accuracy.coerceAtMost(1800f))
                }
                else->bt && outputs.any{it.type in listOf(7,8,26)&&it.productName.toString().contains(r.optString("text"),true)}
            }
            if(!inside){r.put("inside",false);return@runCatching}
            if(!retry&&trigger!=0&&r.optBoolean("inside"))return@runCatching
            if(trigger==4 && !r.has("inside")){r.put("inside",true);return@runCatching}
            fun matches(n:Int):Boolean=when(n){
                4->wifi
                5->phones
                6->minute>=1380||minute<420
                7->charging
                1->minute in 480..1319
                2->!charging
                3->Desk.items(s).any{!it.optBoolean("done")&&it.optString("kind")=="Покупка"}
                else->true
            }
            val first=matches(r.optInt("condition"))
            val second=r.optInt("second")
            val ok=if(second==0)first else if(r.optBoolean("any"))first||matches(second) else first&&matches(second)
            val exclude=r.optInt("except")
            if((exclude!=0&&matches(exclude))||(!retry&&!ok)){
                if(retry)r.remove("pendingAt")
                return@runCatching
            }
            if(retry)r.remove("pendingAt")
            r.put("inside",true).put("day",day).put("last",System.currentTimeMillis())
            Desk.save(c,s)
            val note=if(retry)r.optString("nextText")else r.optString("text")
            val action=if(retry)r.optInt("later")-1 else r.optInt("effect")
            when(val effect=action){
                10->Desk.send(c,s,Ambient.run(c,MethodCall("quiet_for",mapOf("minutes" to 30))))
                11->Desk.send(c,s,"Открыть Spotify?",shortcut=11)
                12->Desk.send(c,s,"Открыть настройки Wi-Fi?",shortcut=12)
                7->Desk.send(c,s,"Заряд — $charge%. "+if(charging)"Телефон на зарядке." else "Зарядка отключена.")
                8->Desk.send(c,s,Devices.nextEvent(c,System.currentTimeMillis())?:"На ближайший час встреч нет.")
                9->{
                    val level=audio.getStreamMaxVolume(3)*r.optInt("volume",20)/100
                    audio.setStreamVolume(3,level,0)
                }
                1,2->{
                    val key=if(effect==1)KeyEvent.KEYCODE_MEDIA_PLAY else KeyEvent.KEYCODE_MEDIA_PAUSE
                    for(a in 0..1)audio.dispatchMediaKeyEvent(KeyEvent(a,key))
                }
                3->audio.ringerMode=AudioManager.RINGER_MODE_NORMAL
                4->Desk.send(c,s,Desk.items(s).filter{!it.optBoolean("done")&&it.optString("kind")=="Покупка"}.take(8).joinToString(", ","Купить: "){it.getString("text")}.takeIf{it.length>8}?:"В списке покупок пока пусто.")
                5->{
                    val tasks=Desk.items(s).filter{!it.optBoolean("done") && it.optString("kind")=="Задача"}.take(3).joinToString(" · "){it.getString("text")}
                    val place=note.takeIf{trigger!=5||retry}.orEmpty()
                    val id=r.getString("id")
                    Desk.network.execute{
                        val report=if(place.isBlank())"" else runCatching{Devices.process(c,MethodCall("forecast",mapOf("city" to place))).lines().take(2).joinToString(" ")}.getOrDefault("Прогноз недоступен.")
                        Desk.queue.execute{
                            val fresh=Desk.load(c)
                            val rules=fresh.optJSONArray("rules")?:JSONArray()
                            if(fresh.optBoolean("active") && (0 until rules.length()).any{val v=rules.getJSONObject(it);v.optString("id")==id && v.optBoolean("enabled")})
                                Desk.send(c,fresh,report+(if((Regex("осадки ([0-9]+)").find(report)?.groupValues?.get(1)?.toIntOrNull()?:0)>=55)" Возможен дождь, захватите зонт." else "")+" "+tasks.ifBlank{"На сегодня задач нет."})
                        }
                    }
                }
                6->Desk.send(c,s,"В дороге? Откройте карты, чтобы выбрать маршрут. https://maps.google.com/")
                else->Desk.send(c,s,if(trigger==5&&!retry)"Подключено устройство: $note" else note.ifBlank{"Пора проверить планы."})
            }
            if(!retry&&r.optInt("later")>0)r.put("pendingAt",System.currentTimeMillis()+maxOf(2000L,r.optLong("delay")*60000))
            if(r.optBoolean("once"))r.put("enabled",false)
            log(s,listOf("Сообщение","Музыка","Пауза","Звонок","Покупки","Сводка","Маршрут","Заряд","Встречи","Громкость","Тишина","Spotify","Wi-Fi")[action]+" · выполнено",r)
            r.remove("problem")
        }.onFailure{val failed=list.getJSONObject(i);failed.remove("pendingAt");failed.put("problem",true);log(s,"Не удалось выполнить",failed)}
        Desk.save(c,s)
        Desk.schedule(c,s)
    }
    private fun log(s:JSONObject,status:String,r:JSONObject){
        val history=s.optJSONArray("historyRules")?:JSONArray()
        history.put(JSONObject().put("time",System.currentTimeMillis()).put("trigger",r.optInt("trigger")).put("status",status))
        while(history.length()>20)history.remove(0)
        s.put("historyRules",history)
    }
}
