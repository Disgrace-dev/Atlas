package dev.orbit.jarvis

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
    private fun fix(c:Context):Location?=runCatching {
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
                if(call.hasArgument("enabled"))r.put("enabled",call.argument<Boolean>("enabled")==true).remove("inside")
                else list.remove(i)
                return
            }
            return
        }
        require(list.length()<20)
        val r=JSONObject().put("id",UUID.randomUUID().toString()).put("enabled",true)
        for(k in listOf("trigger","condition","effect","minute","level")){
            val v=call.argument<Int>(k)!!
            require(v in 0..when(k){"minute"->1439;"level"->100;"condition"->3;"trigger"->5;else->6})
            r.put(k,v)
        }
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
            if(r.optInt("trigger")!=0||!r.optBoolean("enabled"))null else Calendar.getInstance().apply{
                set(Calendar.HOUR_OF_DAY,r.optInt("minute")/60)
                set(Calendar.MINUTE,r.optInt("minute")%60)
                set(Calendar.SECOND,0);set(Calendar.MILLISECOND,0)
                if(timeInMillis<=now)add(Calendar.DAY_OF_YEAR,1)
            }.timeInMillis
        }.minOrNull()
    }
    fun tick(c:Context,s:JSONObject,day:Int,minute:Int,charge:Int,charging:Boolean){
        val list=s.optJSONArray("rules")?:return
        val audio=c.getSystemService(AudioManager::class.java)
        val outputs=audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        val phones=outputs.any{it.type in listOf(3,4,7,8,22,26)}
        val bt=outputs.any{it.type in listOf(7,8,26)}
        for(i in 0 until list.length())runCatching {
            val r=list.getJSONObject(i)
            if(!r.optBoolean("enabled"))return@runCatching
            val trigger=r.optInt("trigger")
            val inside=when(trigger){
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
            if(trigger!=0&&r.optBoolean("inside"))return@runCatching
            if(trigger==4 && !r.has("inside")){r.put("inside",true);return@runCatching}
            val ok=when(r.optInt("condition")){
                1->minute in 480..1319
                2->!charging
                3->Desk.items(s).any{!it.optBoolean("done")&&it.optString("kind")=="Покупка"}
                else->true
            }
            if(!ok)return@runCatching
            r.put("inside",true).put("day",day).put("last",System.currentTimeMillis())
            Desk.save(c,s)
            val note=r.optString("text")
            when(val effect=r.optInt("effect")){
                1,2->{
                    val key=if(effect==1)KeyEvent.KEYCODE_MEDIA_PLAY else KeyEvent.KEYCODE_MEDIA_PAUSE
                    for(a in 0..1)audio.dispatchMediaKeyEvent(KeyEvent(a,key))
                }
                3->audio.ringerMode=AudioManager.RINGER_MODE_NORMAL
                4->Desk.send(c,s,Desk.items(s).filter{!it.optBoolean("done")&&it.optString("kind")=="Покупка"}.take(8).joinToString(", ","Купить: "){it.getString("text")}.takeIf{it.length>8}?:"В списке покупок пока пусто.")
                5->{
                    val tasks=Desk.items(s).filter{!it.optBoolean("done") && it.optString("kind")=="Задача"}.take(3).joinToString(" · "){it.getString("text")}
                    val place=note.takeIf{trigger!=5}.orEmpty()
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
                else->Desk.send(c,s,if(trigger==5)"Подключено устройство: $note" else note.ifBlank{"Пора проверить планы."})
            }
            r.remove("problem")
        }.onFailure{list.getJSONObject(i).put("problem",true)}
        Desk.save(c,s)
    }
}
